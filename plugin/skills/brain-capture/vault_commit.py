"""Commits only the named vault paths (`git commit --only`); exit 0 even when skipped, so a brain skill never stops."""
import os
import subprocess
import sys

USAGE = "usage: vault_commit.py <vault> <message> <path> [<path> ...]"
# POSIX signal numbers, the same on macOS and Linux (the `signal` module is outside the D2 import allowlist).
SIGTERM, SIGKILL = 15, 9
COMMIT_TIMEOUT = 60   # seconds: the commit runs the vault's hooks and may wait for a signing prompt
GIT_TIMEOUT = 10      # seconds: every other git call is a local read or an index write
TERM_GRACE = 2        # seconds git gets after SIGTERM to remove its lock files before SIGKILL


class GitFailed(Exception):
    """git is missing, cannot start or did not finish in time; the message says which."""


def signal_group(proc, sig):
    try:
        if os.name == "posix":
            os.killpg(proc.pid, sig)
        elif sig == SIGKILL:
            proc.kill()
        else:
            proc.terminate()
    except OSError:
        pass  # already gone


def stop(proc):
    """SIGTERM first, so git removes its own index.lock; SIGKILL for what is still alive after the grace period."""
    signal_group(proc, SIGTERM)
    try:
        proc.communicate(timeout=TERM_GRACE)
    except subprocess.TimeoutExpired:
        pass  # still alive: killed below
    signal_group(proc, SIGKILL)   # also the hook's children, which outlive git
    proc.communicate()


def git(vault, *args, literal=True, timeout=None):
    magic = ["--literal-pathspecs"] if literal else []   # check-ignore takes plain paths and refuses the flag
    seconds = GIT_TIMEOUT if timeout is None else timeout
    cmd = ["git", "-C", vault, *magic, "-c", "core.quotepath=off", *args]
    try:
        # No stdin, so a prompt cannot wait for a reader; a new session, so a timeout also ends the hooks git started.
        proc = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                encoding="utf-8", errors="replace", start_new_session=(os.name == "posix"))
    except OSError as e:
        raise GitFailed("cannot run git: %s" % e)
    try:
        out, err = proc.communicate(timeout=seconds)
    except subprocess.TimeoutExpired:
        stop(proc)
        left = ""
        try:
            lock = subprocess.run(["git", "-C", vault, "rev-parse", "--path-format=absolute", "--git-path", "index.lock"],
                                  stdin=subprocess.DEVNULL, capture_output=True, encoding="utf-8", errors="replace",
                                  timeout=GIT_TIMEOUT).stdout.strip()
            if lock and os.path.lexists(lock):
                left = "; index.lock remains: " + lock   # never deleted here: another git may own it
        except (OSError, subprocess.SubprocessError):
            pass  # the lock path is a hint for the user; the timeout is the finding
        raise GitFailed("git %s timed out after %ds%s" % (args[0], seconds, left))
    return subprocess.CompletedProcess(cmd, proc.returncode, out, err)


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
    for args in (("ls-files", "-z", "--", path), ("ls-tree", "-r", "-z", "--name-only", "HEAD", "--", path)):
        # -z: without it git quotes a name holding `"` or `\`, which would read as another path
        if any(name not in ("", path) for name in git(vault, *args).stdout.split("\0")):
            return True
    return False


def main(argv):
    try:
        return run(argv)
    except GitFailed as e:
        return skip(str(e))


def run(argv):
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
    paths = [os.path.normpath(p) for p in paths]   # git lists `DEV/x.md`, never `./DEV/x.md`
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
    done = git(vault, "commit", "--only", "-q", "-m", message, "--", *keep, timeout=COMMIT_TIMEOUT)
    if done.returncode != 0:
        return skip("git commit: " + first_line(done))
    print("committed " + git(vault, "rev-parse", "--short", "HEAD").stdout.strip())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
