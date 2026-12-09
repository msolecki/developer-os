"""Prints the expired inbox notes of an Obsidian vault, one `<path>: expired ...` line each.

Usage: python3 -I expired.py <vault> [<folder>] [<today YYYY-MM-DD>]
A note with `status: inbox` is expired when today is after its `expires:` date, or more than 30 days after `created`
when it has no such key or the value is no real date. Scans every `.md` under <folder> (default: the whole vault) outside hidden folders,
`_archive/` and `templates/`. Read-only. Exit 0, or 2 for a usage error.
"""
import datetime
import os
import re
import sys

USAGE = "usage: expired.py <vault> [<folder>] [<today YYYY-MM-DD>]"
DATE = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}\Z")


def valid_date(s):
    """True for a real YYYY-MM-DD date: the regex alone passes 2026-13-45."""
    if not DATE.match(s):
        return False
    try:
        datetime.date.fromisoformat(s)
    except ValueError:
        return False
    return True


def frontmatter(path):
    """The first value of each key in the note's leading `---` block, quotes removed."""
    keys = {}
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            if fh.readline().rstrip("\r\n") != "---":
                return keys
            for line in fh:
                line = line.rstrip("\r\n")
                if line.startswith("---"):
                    break
                m = re.match(r"([A-Za-z_]+):[ \t]*(\S*)", line.replace('"', "").replace("'", ""))
                if m and m.group(1) not in keys:
                    keys[m.group(1)] = m.group(2)
    except OSError:  # unreadable note: report the keys read so far, here none, so it counts as having no frontmatter
        pass
    return keys


def expired(vault, folder, today):
    cut = (datetime.date.fromisoformat(today) - datetime.timedelta(days=30)).isoformat()
    out = []
    for root, dirs, files in os.walk(os.path.join(vault, folder)):
        dirs[:] = sorted(d for d in dirs if not d.startswith(".") and d not in ("_archive", "templates"))
        for name in sorted(files):
            path = os.path.join(root, name)
            if name.startswith(".") or not name.lower().endswith(".md") or os.path.islink(path):
                continue
            fm = frontmatter(path)
            if fm.get("status") != "inbox":
                continue
            ex, cr = fm.get("expires", ""), fm.get("created", "")
            if not valid_date(ex):
                ex = ""     # an invalid expires (never, 2026-13-45) falls back to created + 30, as garden.py does
            if (ex < today) if ex else (cr != "" and cr < cut):
                out.append(path + ": expired " + (ex if ex else "30 days after " + cr))
    return out


def main(argv):
    args = argv[1:]
    today = args.pop() if len(args) > 1 and DATE.match(args[-1]) else datetime.date.today().isoformat()
    if len(args) not in (1, 2) or not os.path.isdir(os.path.join(*args)) or not valid_date(today):
        print(USAGE, file=sys.stderr)
        return 2
    for line in expired(args[0], args[1] if len(args) == 2 else "", today):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
