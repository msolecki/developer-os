#!/usr/bin/env python3
"""SessionStart hook (startup): shows the user up to four one-line notices.

- The plugin version is new or changed: the version and a link to the changelog page; on a first install
  also a pointer to setup-check. Claude Code has no install or update hook, so a version marker in the
  plugin data directory stands in for one.
- A first install (no version marker yet): a line that vault upkeep does not run on its own, or, without a
  vault, a line that suggests brain-setup.
- Inbox notes in the vault are older than 7 days or expire within 7 days: suggest brain-review with both
  counts, at most once every 7 days.
- No brain-garden run in 30 days: suggest brain-garden, at most once every 30 days.

The vault path comes from the plugin's brain_vault option in the user-level settings.json (pluginConfigs)
or else from the user-level CLAUDE.md, where brain-setup writes it, never from the project: a cloned repository must not point the hook at a directory of its choosing. It prints counts and
dates, never a vault file name, and reads a bounded prefix of each file.

Fails open: every unexpected state exits 0 with no output. Skips headless and SDK runs, like capture-nudge.
"""
import datetime
import itertools
import json
import os
import re
import stat
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import _devos
except ImportError:
    sys.exit(0)

CHANGELOG = "https://msolecki.github.io/developer-os/docs/changelog.html"
INBOX_DAYS, INBOX_EVERY, GARDEN_DAYS = 7, 7, 30
EXPIRE_DAYS, EXPIRE_SOON = 30, 7
MAX_NOTES = 1000
DATE = r"([0-9]{4}-[0-9]{2}-[0-9]{2})"


def tail(path, size):
    # A FIFO or device in the vault would block open() until the hook timeout.
    if not stat.S_ISREG(os.lstat(path).st_mode):
        raise OSError("not a regular file")
    with open(path, "rb") as f:
        f.seek(0, 2)
        f.seek(max(0, f.tell() - size))
        return f.read().decode("utf-8", "replace")


def day(text):
    try:
        return datetime.date.fromisoformat(text)
    except (TypeError, ValueError):
        return None


def marker(path):
    try:
        return _devos.read_regular(path, 64, links=False).strip()
    except OSError:
        return ""


def stale_inbox(vault, today):
    """(notes created over INBOX_DAYS ago, notes that expire within EXPIRE_SOON days). A note expires on its
    `expires:` date, or EXPIRE_DAYS after `created` without one, as brain-review reads it."""
    stale = expiring = 0
    try:
        with os.scandir(os.path.join(vault, "_inbox")) as it:
            entries = list(itertools.islice(it, MAX_NOTES))
    except OSError:
        return 0, 0
    for e in entries:
        try:
            if not (e.name.lower().endswith(".md") and e.is_file(follow_symlinks=False)):
                continue
            front = re.match(r"---\r?\n(.*?)^---", _devos.read_regular(e.path, 2048, links=False), re.M | re.S)
        except OSError:
            continue
        m = re.search(r"^created:[ \t]*[\"']?" + DATE, front.group(1), re.M) if front else None
        x = re.search(r"^expires:[ \t]*[\"']?" + DATE, front.group(1), re.M) if front else None
        created = day(m.group(1)) if m else None
        if created and created < today - datetime.timedelta(days=INBOX_DAYS):
            stale += 1
        expires = day(x.group(1)) if x else None
        if not expires and created:
            expires = created + datetime.timedelta(days=EXPIRE_DAYS)
        if expires and today <= expires <= today + datetime.timedelta(days=EXPIRE_SOON):
            expiring += 1
    return stale, expiring


def last_garden(vault):
    """Date of the last line of _reports/garden-log.md, which brain-garden appends with consent."""
    try:
        lines = tail(os.path.join(vault, "_reports", "garden-log.md"), 4096).strip().splitlines()
    except OSError:
        return None
    m = re.match(DATE, lines[-1]) if lines else None
    return day(m.group(1)) if m else None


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
        last = day(marker(marker_dir + "/inbox"))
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
        reminded = day(marker(marker_dir + "/garden"))
        latest = max([d for d in (garden, reminded) if d], default=None)
        if not latest:
            # No log and no earlier reminder: start the clock instead of nagging on the first run.
            writes["garden"] = today.isoformat()
        elif (today - latest).days >= GARDEN_DAYS:
            since = " (last run %s)" % garden.isoformat() if garden else ""
            notes.append("Vault: no brain-garden run in %d days%s. Ask for brain-garden." % (GARDEN_DAYS, since))
            writes["garden"] = today.isoformat()

    if notes:
        msg = "\n".join(notes)
        context = ("developer-os showed the user these notices at session start; act on one only if the user "
                   "asks:\n" + msg)
        sys.stdout.write(json.dumps({"systemMessage": msg,
                                     "hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": context}}))
        sys.stdout.flush()
    # Markers last: a notice that failed to print is not throttled away.
    for name, value in writes.items():
        with open(marker_dir + "/" + name, "w", encoding="utf-8") as f:
            f.write(value + "\n")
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
