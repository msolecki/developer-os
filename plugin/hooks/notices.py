#!/usr/bin/env python3
"""SessionStart hook: up to four one-line version and vault-upkeep notices; fails open. See docs/reference/hooks.md."""
import datetime
import itertools
import json
import os
import re
import stat
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import _devos
    import _notes
except ImportError:
    sys.exit(0)

CHANGELOG = "https://msolecki.github.io/developer-os/docs/changelog.html"
INBOX_DAYS, INBOX_EVERY, GARDEN_DAYS = 7, 7, 30
EXPIRE_SOON = 7
MAX_NOTES = 1000
SCAN_SECONDS = 2.0  # a vault on a slow mount stops the inbox scan here, inside the hook's 10 s timeout
CAP = 1000  # characters of the notices; scripts/check-budget.py counts it in the session budget (D10)
DATE = r"([0-9]{4}-[0-9]{2}-[0-9]{2})"


def tail(path, size):
    # A FIFO or device in the vault would block open() until the hook timeout.
    if not stat.S_ISREG(os.lstat(path).st_mode):
        raise OSError("not a regular file")
    with open(path, "rb") as f:
        f.seek(0, 2)
        f.seek(max(0, f.tell() - size))
        return f.read().decode("utf-8", "replace")


def marker(path):
    try:
        return _devos.read_regular(path, 64, links=False).strip()
    except OSError:
        return ""


def stale_inbox(vault, today):
    """(notes created over INBOX_DAYS ago, notes expiring within EXPIRE_SOON days), as brain-review reads expiry."""
    stale = expiring = 0
    try:
        with os.scandir(os.path.join(vault, "_inbox")) as it:
            entries = list(itertools.islice(it, MAX_NOTES))
    except OSError:
        return 0, 0
    end = time.monotonic() + SCAN_SECONDS
    for e in entries:
        if time.monotonic() > end:
            break  # the notes read so far are counted, and the caller's marker keeps the next start from scanning again
        try:
            if not (e.name.lower().endswith(".md") and e.is_file(follow_symlinks=False)) or _devos.dataless(e.path):
                continue
            meta = _notes.frontmatter(_devos.read_regular(e.path, _notes.HEAD, links=False))
        except OSError:
            continue
        if not meta:
            continue
        created = _notes.parse_day(meta.get("created"))
        if created and created < today - datetime.timedelta(days=INBOX_DAYS):
            stale += 1
        if not _notes.unreviewed(meta):
            continue
        expires = _notes.expires_on(meta)
        if expires and today <= expires <= today + datetime.timedelta(days=EXPIRE_SOON):
            expiring += 1
    return stale, expiring


def last_garden(vault):
    try:
        lines = tail(os.path.join(vault, "_reports", "garden-log.md"), 4096).strip().splitlines()
    except OSError:
        return None
    m = re.match(DATE, lines[-1]) if lines else None
    return _notes.parse_day(m.group(1)) if m else None


def main():
    if _devos.off("DEVELOPER_OS_NOTICES", "notices"):
        return 0
    if os.environ.get("CLAUDE_CODE_ENTRYPOINT", "").startswith("sdk-"):
        return 0
    source = _devos.field(_devos.read_input(), "source")
    if source and source != "startup":
        return 0

    root = os.environ.get("CLAUDE_PLUGIN_ROOT") or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    with open(os.path.join(root, ".claude-plugin", "plugin.json"), encoding="utf-8") as f:
        version = str(json.load(f).get("version", ""))
    if not re.fullmatch(r"[0-9A-Za-z.+-]{1,32}", version):
        return 0

    # Without markers every notice would repeat each session, so nothing prints unless they can be written.
    marker_dir = _devos.data_dir("notices")
    if not marker_dir:
        return 0

    today = datetime.date.today()
    notes, writes = [], {}
    vault = _devos.vault_path()

    seen = marker(marker_dir + "/version")
    if seen != version:
        writes["version"] = version
        if seen:
            notes.append("developer-os updated %s -> %s. What's new: %s" % (seen[:32], version, CHANGELOG))
        else:
            notes.append("developer-os %s is active. What's new: %s. To see which tools this machine lacks"
                         " (rg, jq, gh, git), ask for setup-check." % (version, CHANGELOG))
            notes.append("Vault upkeep does not run on its own: ask for brain-review weekly and brain-garden monthly."
                         if vault else "No vault configured yet: ask for brain-setup.")

    if vault:
        last = _notes.parse_day(marker(marker_dir + "/inbox"))
        if not last or (today - last).days >= INBOX_EVERY:
            n, soon = stale_inbox(vault, today)
            # Unreviewed notes expire, so the count expiring this week is named next to the stale count.
            due = ", %d expiring within %d days" % (soon, EXPIRE_SOON) if soon else ""
            if n:
                notes.append("Vault: %d inbox note%s older than %d days%s. Ask for brain-review."
                             % (n, "" if n == 1 else "s", INBOX_DAYS, due))
            elif soon:
                notes.append("Vault: %d inbox note%s expiring within %d days. Ask for brain-review."
                             % (soon, "" if soon == 1 else "s", EXPIRE_SOON))
            # Throttle the scan itself, not only the notice: a clean inbox is not reread every session.
            writes["inbox"] = today.isoformat()

        garden = last_garden(vault)
        reminded = _notes.parse_day(marker(marker_dir + "/garden"))
        latest = max([d for d in (garden, reminded) if d], default=None)
        if not latest:
            # No log and no earlier reminder: start the clock instead of nagging on the first run.
            writes["garden"] = today.isoformat()
        elif (today - latest).days >= GARDEN_DAYS:
            since = " (last run %s)" % garden.isoformat() if garden else ""
            notes.append("Vault: no brain-garden run in %d days%s. Ask for brain-garden." % (GARDEN_DAYS, since))
            writes["garden"] = today.isoformat()

    if notes:
        lead = "developer-os showed the user these notices at session start; act on one only if the user asks:\n"
        msg = "\n".join(notes)  # the user sees every notice; only the model's copy is capped
        kept = []
        for note in notes:  # whole notices only, so no line or link is cut in the middle
            if len(lead) + len("\n".join(kept + [note])) > CAP:
                break
            kept.append(note)
        context = lead + "\n".join(kept) if kept else (lead + notes[0])[:CAP]  # a first notice over CAP is cut
        _devos.emit_context("SessionStart", context, system_message=msg)
        sys.stdout.flush()
    # Markers last: a notice that failed to print is not throttled away.
    for name, value in writes.items():
        _devos.write_file(marker_dir + "/" + name, value + "\n")
    return 0


if __name__ == "__main__":
    try:
        code = main()
    except Exception:
        code = 0
        try:
            _devos.crashed("notices")
        except Exception:
            pass  # the crash record is best effort; the hook still fails open (D6)
    sys.exit(code)
