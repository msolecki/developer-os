#!/usr/bin/env python3
"""Names the git hooks the main checkout runs and a linked worktree silently lacks (a relative core.hooksPath whose
directory is generated and git-ignored, as husky v9 sets it: git skips a missing hook without a message).

worktree_hooks.py <worktree> [<hook> ...]: every hook, or only the named ones. Exit 0: the worktree has each of them,
or the main checkout runs none either; 1: at least one is missing; 2: cannot tell, which is never a pass. Reads only."""
import os
import subprocess
import sys

HOOKS = ("applypatch-msg", "pre-applypatch", "post-applypatch", "pre-commit", "pre-merge-commit", "prepare-commit-msg",
         "commit-msg", "post-commit", "pre-rebase", "post-checkout", "post-merge", "pre-push", "reference-transaction",
         "pre-auto-gc", "post-rewrite", "post-index-change")
# A caller's repository variables (a git hook sets them) would answer for another repository than the one named.
ENV = {k: v for k, v in os.environ.items() if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE",
                                                        "GIT_PREFIX")}


class CannotTell(Exception):
    pass


def git(cwd, *args):
    try:
        p = subprocess.run(["git", "-C", cwd, *args], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE, env=ENV, encoding="utf-8", errors="surrogateescape", timeout=30)
    except (OSError, subprocess.SubprocessError) as e:
        raise CannotTell(str(e))
    if p.returncode != 0:
        raise CannotTell(p.stderr.strip() or "git %s exited %d" % (args[0], p.returncode))
    return p.stdout.rstrip("\n")


def hooks_dir(top):
    """Where git looks for the hooks it runs in this checkout: core.hooksPath, relative to its root, or the default."""
    return os.path.normpath(os.path.join(top, git(top, "rev-parse", "--git-path", "hooks")))


def runs(directory, name):
    path = os.path.join(directory, name)
    return os.path.isfile(path) and os.access(path, os.X_OK)


def husky_no_op(directory, name, *project_dirs):
    """husky v9 generates a shim for every hook; it does nothing when the project has no .husky/<hook>."""
    return (os.path.basename(directory) == "_" and os.path.isfile(os.path.join(directory, "h"))
            and not any(os.path.isfile(os.path.join(d, name)) for d in project_dirs))


def missing(tree, names):
    """(the hooks the worktree lacks, its hooks directory)"""
    top = git(tree, "rev-parse", "--show-toplevel")
    here = hooks_dir(top)
    if len({os.path.realpath(os.path.join(top, git(top, "rev-parse", d))) for d in ("--git-dir", "--git-common-dir")}) == 1:
        return [], here  # the main checkout itself
    first = git(top, "worktree", "list", "--porcelain").split("\n\n")[0].splitlines()
    main = first[0].partition(" ")[2]
    if os.path.realpath(here) == os.path.realpath(hooks_dir(main)):
        return [], here
    if "bare" in first:
        raise CannotTell("the repository is bare, so no main checkout shows which hooks %s should hold" % here)
    # git lists the git directory, not the checkout, for a submodule (which records its checkout) and for a separate
    # git directory (which does not, so this fails and the answer is "cannot tell"). Known limit: a separate git
    # directory itself named .git reads as the checkout around it, and nothing in git names the real one.
    there = hooks_dir(git(main, "rev-parse", "--show-toplevel"))
    ours, theirs = os.path.dirname(here), os.path.dirname(there)
    return [n for n in names if runs(there, n) and not husky_no_op(there, n, ours, theirs)
            and (not runs(here, n) or husky_no_op(here, n, ours))], here


def main(argv):
    if not argv or any(n not in HOOKS for n in argv[1:]):
        print("usage: worktree_hooks.py <worktree> [<git hook name> ...]", file=sys.stderr)
        return 2
    try:
        names, directory = missing(argv[0], argv[1:] or sorted(HOOKS))
    except CannotTell as e:
        print("worktree_hooks: cannot tell: %s" % e, file=sys.stderr)
        return 2
    if names:
        print("missing: %s (git runs hooks from %s here and skips a missing one silently)" % (", ".join(names), directory))
        return 1
    print("ok: no hook of the main checkout is missing here")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
