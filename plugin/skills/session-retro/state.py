"""Prints the git state session-retro checks, as `# <section>` headers each followed by its lines.

Usage: python3 -I state.py [<repo dir>]   (default: the working directory)
Sections: status (`git status --porcelain`), unpushed (commits on HEAD not on its upstream), base (`origin/HEAD`, or
`unset`), not merged into the base, worktrees, stashes, merged into the base. Without a base, the two branch sections
are skipped: a bare `git branch --merged` compares against HEAD. Read-only: changes no git state. Outside a git work
tree it prints `not a git repository`. Exit 0, or 2 for a usage error.
"""
import os
import subprocess
import sys

USAGE = "usage: state.py [<repo dir>]"


def git(repo, *args):
    try:
        p = subprocess.run(["git", "-C", repo, "-c", "core.quotepath=off", *args],
                           capture_output=True, encoding="utf-8", errors="replace", timeout=10)
    except (OSError, subprocess.SubprocessError) as e:
        return 1, str(e)
    return p.returncode, p.stdout.rstrip("\n")


def state(repo):
    code, inside = git(repo, "rev-parse", "--is-inside-work-tree")
    if code or inside != "true":
        return ["not a git repository"]
    out = []

    def section(title, code_text, empty="none"):
        code, text = code_text
        out.append("# " + title)
        out.append(text if text and not code else empty)

    section("status", git(repo, "status", "--porcelain"), "clean")
    has_upstream = git(repo, "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}")[0] == 0
    section("unpushed", git(repo, "log", "--oneline", "@{u}..") if has_upstream else (1, ""),
            "none" if has_upstream else "no upstream")
    code, base = git(repo, "symbolic-ref", "--short", "refs/remotes/origin/HEAD")
    base = base if code == 0 and base else ""
    out.append("# base: " + (base or "unset"))
    if base:
        section("not merged into " + base, git(repo, "branch", "--no-merged", base))
    section("worktrees", git(repo, "worktree", "list"))
    section("stashes", git(repo, "stash", "list"))
    if base:
        section("merged into " + base, git(repo, "branch", "--merged", base))
    return out


def main(argv):
    if len(argv) > 2 or (len(argv) == 2 and not os.path.isdir(argv[1])):
        print(USAGE, file=sys.stderr)
        return 2
    for line in state(argv[1] if len(argv) == 2 else "."):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
