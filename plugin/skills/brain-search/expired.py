"""Prints the expired inbox notes; without a real `expires:` date a note expires 30 days after `created`. Read-only."""
import datetime
import os
import sys

sys.dont_write_bytecode = True
# The hooks' shared note module (frontmatter, expiry), found from this script's own path.
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "hooks"))
import _notes as notes  # noqa: E402

USAGE = "usage: expired.py <vault> [<folder>] [<today YYYY-MM-DD>]"
HEAD = 65536


def frontmatter(path):
    """The note's leading `---` block as {key: value}; empty when it has none or cannot be read."""
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return notes.frontmatter(fh.read(HEAD)) or {}
    except OSError:
        return {}  # an unreadable note has no frontmatter, so it never reads as expired


def expired(vault, folder, today):
    out = []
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
            if end and today > end:
                if notes.valid_date(fm.get("expires")):
                    out.append(path + ": expired " + end.isoformat())
                else:
                    out.append("%s: expired %d days after %s" % (
                        path, notes.RETENTION_DAYS, notes.parse_day(fm.get("created")).isoformat()))
    return out


def main(argv):
    args = argv[1:]
    today = args.pop() if len(args) > 1 and notes.valid_date(args[-1]) else datetime.date.today().isoformat()
    if len(args) not in (1, 2) or not os.path.isdir(os.path.join(*args)) or not notes.valid_date(today):
        print(USAGE, file=sys.stderr)
        return 2
    for line in expired(args[0], args[1] if len(args) == 2 else "", notes.parse_day(today)):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
