"""Commits only the named vault paths, whatever else is staged, when the vault is a git work tree.

Usage: python3 -I vault_commit.py <vault> <message> <path> [<path> ...]
Each path is relative to the vault. Name both sides of a move: the old path is committed as a deletion when git knows
it, and dropped when it was never tracked. A path that is untracked and ignored is dropped too. Other staged files
stay staged and out of the commit (`git commit --only`). Never pushes, pulls or switches branches.

Prints one line: `committed <sha>` or `skipped: <reason>` (no git work tree, nothing changed, a merge or rebase in
progress, a detached HEAD, a failed git command). Exit 0 for both, so a brain skill never stops on its commit; exit 2
for a usage error, among them a path that is not one file: `.`, a trailing slash, a directory (also one git knows that
is gone from disk) or a path into `.git`.
"""
import os
import subprocess
import sys

USAGE = "usage: vault_commit.py <vault> <message> <path> [<path> ...]"


def git(vault, *args, literal=True):
    magic = ["--literal-pathspecs"] if literal else []   # check-ignore takes plain paths and refuses the flag
    return subprocess.run(["git", "-C", vault, *magic, "-c", "core.quotepath=off", *args],
                          capture_output=True, encoding="utf-8", errors="replace")


def skip(reason):
    print("skipped: " + reason)
    return 0


def first_line(p):
    text = (p.stderr or p.stdout).strip()
    return text.splitlines()[0] if text else "exit %d" % p.returncode


def known(vault, path):
    if os.path.lexists(os.path.join(vault, path)):
        return True
    if git(vault, "ls-files", "--", path).stdout.strip():
        return True
    head = git(vault, "ls-tree", "-r", "--name-only", "HEAD", "--", path)
    return head.returncode == 0 and bool(head.stdout.strip())


def directory(vault, path):
    """git lists something under path other than path itself: a directory, also one already deleted on disk."""
    for args in (("ls-files", "--", path), ("ls-tree", "-r", "--name-only", "HEAD", "--", path)):
        if any(line != path for line in git(vault, *args).stdout.splitlines()):
            return True
    return False


def main(argv):
    if len(argv) < 3:
        print(USAGE, file=sys.stderr)
        return 2
    vault, message, paths = argv[0], argv[1], argv[2:]
    if not os.path.isabs(vault) or not os.path.isdir(vault) or not message.strip():
        print(USAGE, file=sys.stderr)
        return 2
    for p in paths:
        # One file each: `.`, a directory or a trailing slash would commit every pending change under it, and a path
        # into `.git` is git's own state.
        norm = os.path.normpath(p) if p else ""
        if (not p or os.path.isabs(p) or ".." in p.split("/") or "\n" in p or p.endswith("/") or norm == "."
                or ".git" in norm.split(os.sep) or os.path.isdir(os.path.join(vault, p))):
            print("not a vault-relative file path: %r" % p, file=sys.stderr)
            return 2
    if git(vault, "rev-parse", "--is-inside-work-tree").stdout.strip() != "true":
        return skip("not a git work tree")
    for marker in ("MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "rebase-merge", "rebase-apply"):
        where = git(vault, "rev-parse", "--path-format=absolute", "--git-path", marker).stdout.strip()
        if where and os.path.lexists(where):
            return skip("a merge, rebase, cherry-pick or revert is in progress")
    if git(vault, "symbolic-ref", "-q", "HEAD").returncode != 0:
        return skip("detached HEAD")
    for p in paths:
        if directory(vault, p):
            print("not a vault-relative file path: %r" % p, file=sys.stderr)
            return 2
    keep, stage = [], []
    for p in dict.fromkeys(paths):
        if not known(vault, p):
            continue
        tracked = bool(git(vault, "ls-files", "--", p).stdout.strip())
        if not tracked and git(vault, "check-ignore", "-q", "--", p, literal=False).returncode == 0:
            continue
        keep.append(p)
        if tracked or os.path.lexists(os.path.join(vault, p)):   # a deletion already staged is known to HEAD alone
            stage.append(p)
    if not keep:
        return skip("nothing to commit")
    added = git(vault, "add", "-A", "--", *stage) if stage else None
    if added is not None and added.returncode != 0:
        return skip("git add: " + first_line(added))
    if git(vault, "diff", "--cached", "--quiet", "--", *keep).returncode == 0:
        return skip("nothing to commit")
    done = git(vault, "commit", "--only", "-q", "-m", message, "--", *keep)
    if done.returncode != 0:
        return skip("git commit: " + first_line(done))
    print("committed " + git(vault, "rev-parse", "--short", "HEAD").stdout.strip())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
