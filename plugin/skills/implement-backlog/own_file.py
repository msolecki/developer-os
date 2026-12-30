#!/usr/bin/env python3
"""Tells whether a state, report or approval file under docs/plans can stand for the user's own decision, or came with the
repository. pr-cycle, audit-to-backlog and implement-backlog ask it before they act on such a file.

own_file.py [--in <checkout>] <path> ...: paths relative to the checkout's root. Prints `own: <path>`, `absent: <path>` or
`not own: <path>: <why>` for each. Exit 0: every one is the user's own, or absent, so the user's to write; 1: at least one
is not, and it counts for nothing; 2: usage. Reads only."""
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "hooks"))
import _devos  # noqa: E402

USAGE = "usage: own_file.py [--in <checkout>] <path relative to its root> ..."


def main(argv):
    where = "."
    if len(argv) > 1 and argv[0] == "--in":
        where, argv = argv[1], argv[2:]
    if not argv or any(p.startswith(("-", "/")) or {"", ".", ".."} & set(p.split("/")) for p in argv):
        print(USAGE, file=sys.stderr)
        return 2
    # A caller's repository variables (a git hook sets them) would answer for another repository.
    for name in ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE", "GIT_PREFIX"):
        os.environ.pop(name, None)
    dirs = _devos.git_dirs(where)
    foreign = False
    for path in argv:
        why = _devos.foreign(dirs[0], path) if dirs else "git finds no repository here"
        if why == _devos.ABSENT and not os.path.lexists(os.path.join(dirs[0], path)):
            print("absent: %s" % path)
            continue
        print("not own: %s: %s" % (path, why) if why else "own: %s" % path)
        foreign = foreign or bool(why)
    return 1 if foreign else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
