"""Prints the expired inbox notes, or with --expiring <days> those still to expire within that many days, soonest first.
Without a real `expires:` date a note expires 30 days after `created`. Read-only."""
import datetime
import os
import re
import sys

sys.dont_write_bytecode = True
# The hooks' shared note module (frontmatter, expiry), found from this script's own path.
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "hooks"))
import _notes as notes  # noqa: E402

USAGE = "usage: expired.py <vault> [<folder>] [--expiring <days>] [<today YYYY-MM-DD>]"
HEAD = 65536


def frontmatter(path):
    """The note's leading `---` block as {key: value}; empty when it has none or cannot be read."""
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return notes.frontmatter(fh.read(HEAD)) or {}
    except OSError:
        return {}  # an unreadable note has no frontmatter, so it never reads as expired


def inbox_ends(vault, folder):
    """(path, frontmatter, last valid day) of every inbox note that has one."""
    for root, dirs, files in os.walk(os.path.join(vault, folder)):
        dirs[:] = sorted(d for d in dirs if not d.startswith(".") and d not in ("_archive", "templates"))
        for name in sorted(files):
            path = os.path.join(root, name)
            if name.startswith(".") or not name.lower().endswith(".md") or os.path.islink(path):
                continue
            fm = frontmatter(path)
            if notes.unquote(fm.get("status", "")).lower() != "inbox":   # the hooks read the status in lower case
                continue
            end = notes.expires_on(fm)
            if end:
                yield path, fm, end


def expired(vault, folder, today):
    out = []
    for path, fm, end in inbox_ends(vault, folder):
        if today > end:
            if notes.valid_date(fm.get("expires")):
                out.append(path + ": expired " + end.isoformat())
            else:
                out.append("%s: expired %d days after %s" % (
                    path, notes.RETENTION_DAYS, notes.parse_day(fm.get("created")).isoformat()))
    return out


def expiring(vault, folder, today, days):
    """The notes with today <= end <= today + days, the start notice's window (hooks/notices.py)."""
    due = sorted((end, path) for path, _, end in inbox_ends(vault, folder) if 0 <= (end - today).days <= days)
    return ["%s: expires %s" % (path, end.isoformat()) for end, path in due]


def main(argv):
    args = argv[1:]
    days = None
    if "--expiring" in args:
        at = args.index("--expiring")
        value = args[at + 1] if at + 1 < len(args) else ""
        if not re.fullmatch(r"[0-9]{1,5}", value):
            print(USAGE, file=sys.stderr)
            return 2
        days = int(value)
        del args[at:at + 2]
    today = args.pop() if len(args) > 1 and notes.valid_date(args[-1]) else datetime.date.today().isoformat()
    if len(args) not in (1, 2) or not os.path.isdir(os.path.join(*args)) or not notes.valid_date(today):
        print(USAGE, file=sys.stderr)
        return 2
    vault, folder, day = args[0], args[1] if len(args) == 2 else "", notes.parse_day(today)
    for line in expired(vault, folder, day) if days is None else expiring(vault, folder, day, days):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
