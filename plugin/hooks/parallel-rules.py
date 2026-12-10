#!/usr/bin/env python3
"""SessionStart hook (startup, clear, compact, resume): prints rules/parallel.md when the session's repository has
more than one live git worktree, so the parallel-agent rules load where they apply instead of in every session's
core. Prints nothing outside a git repository or with a single live worktree (a prunable entry does not count). Every error exits 0 with no output.
Off with DEVELOPER_OS_PARALLEL_RULES=off or the parallel_rules option set to false.
"""
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import _devos
except ImportError:
    sys.exit(0)

CAP = 1800


def worktrees():
    """The live worktrees: a porcelain record (blank-line separated) counts unless git marks it prunable or its
    directory is gone, so a leftover entry does not load the rules in every later session."""
    code, out = _devos.run_git("worktree", "list", "--porcelain")
    if code != 0:
        return 0
    n = 0
    for record in out.split(b"\n\n"):
        lines = record.splitlines()
        path = next((l[len(b"worktree "):] for l in lines if l.startswith(b"worktree ")), None)
        if path is not None and not any(l == b"prunable" or l.startswith(b"prunable ") for l in lines) \
                and os.path.isdir(path):
            n += 1
    return n


def main():
    if _devos.off("DEVELOPER_OS_PARALLEL_RULES", "parallel_rules"):
        return
    cwd = _devos.field(_devos.read_input(), "cwd")
    if cwd:
        try:
            os.chdir(cwd)
        except OSError:
            return
    if worktrees() < 2:
        return
    root = os.environ.get("CLAUDE_PLUGIN_ROOT") or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    with open(os.path.join(root, "rules", "parallel.md"), "rb") as f:
        body = f.read(CAP + 1)
    if len(body) > CAP:
        return  # check.sh keeps the file under CAP; a larger one is a packaging error, not something to cut
    sys.stdout.buffer.write(body)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        try:
            _devos.crashed("parallel-rules")
        except Exception:
            pass  # the crash record is best effort; the hook still fails open (D6)
    sys.exit(0)
