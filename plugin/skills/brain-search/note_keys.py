"""Prints the notes that pass every filter, judged by their frontmatter as the hooks read it, never by their body.
A vault or folder argument stands for its notes, without `_archive/` and hidden files. -0 ends each path with a NUL.
Read-only."""
import os
import sys

sys.dont_write_bytecode = True
# The hooks' shared note module (frontmatter, expiry), found from this script's own path.
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "hooks"))
import _notes as notes  # noqa: E402

USAGE = "usage: note_keys.py [-0] [--status <status>[,<status>]] [--external | --not-external] <vault or note> ..."


def passes(text, statuses, external):
    meta = notes.frontmatter(text)
    if statuses is not None and notes.unquote((meta or {}).get("status", "")).lower() not in statuses:
        return False
    if external is None:
        return True
    if meta is None:   # an unclosed block: in doubt its `origin` still counts
        meta = notes.frontmatter(text + "\n---\n") or {}
    return (notes.unquote(meta.get("origin", "")).lower() == "external") == external


def listed(arg):
    if not os.path.isdir(arg):
        yield arg
        return
    for root, dirs, files in os.walk(arg):
        dirs[:] = sorted(d for d in dirs if d != "_archive" and not d.startswith("."))
        for name in sorted(files):
            path = os.path.join(root, name)
            if name.lower().endswith(".md") and not name.startswith(".") and not os.path.islink(path):
                yield path


def main(args):
    end, statuses, external = "\n", None, None
    while args and args[0].startswith("-"):
        flag = args.pop(0)
        if flag == "-0":
            end = "\0"
        elif flag == "--status" and args:
            statuses = set(args.pop(0).lower().split(","))
        elif flag in ("--external", "--not-external"):
            external = flag == "--external"
        else:
            args = []
    if not args:
        print(USAGE, file=sys.stderr)
        return 2
    failed = False
    for arg in args:
        for path in listed(arg):
            try:
                with open(path, encoding="utf-8-sig", errors="replace") as fh:
                    text = fh.read()
            except OSError as e:
                print("%s: cannot read (%s)" % (path, e.__class__.__name__), file=sys.stderr)
                failed = True
                continue
            if passes(text, statuses, external):
                sys.stdout.write(path + end)
    return 2 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
