"""Prints the git state session-retro checks, read-only; without a base the branch sections are skipped (a bare `--merged` compares HEAD).

The merged section is what session-retro may propose for removal, so it leaves out the default, integration and protected branches."""
import os
import re
import subprocess
import sys

USAGE = "usage: state.py [<repo dir>]"
PROTECTED = ("main", "master", "development", "develop", "dev")


def git(repo, *args):
    try:
        p = subprocess.run(["git", "-C", repo, "-c", "core.quotepath=off", *args],
                           capture_output=True, encoding="utf-8", errors="replace", timeout=10)
    except (OSError, subprocess.SubprocessError) as e:
        return 1, str(e)
    return p.returncode, p.stdout.rstrip("\n")


def integration_branch(repo):
    """The branch an `Integration branch: `<name>`` line of AGENTS.md or _Context.md names, else ''."""
    for name in ("AGENTS.md", "_Context.md"):
        try:
            with open(os.path.join(repo, name), encoding="utf-8", errors="replace") as f:
                text = f.read()
        except OSError:
            continue
        m = re.search(r"[Ii]ntegration branch:?\s*`([A-Za-z0-9._/-]+)`", text)
        if m:
            return m.group(1)
    return ""


def state(repo):
    code, inside = git(repo, "rev-parse", "--is-inside-work-tree")
    if code or inside != "true":
        return ["not a git repository"]
    out = []

    def section(title, code_text, empty="none"):
        code, text = code_text
        out.append("# " + title)
        if code:
            first = text.splitlines()[0] if text else ""
            out.append("unknown: " + first if first else "unknown")
        else:
            out.append(text or empty)

    top_code, top = git(repo, "rev-parse", "--show-toplevel")
    root = top if top_code == 0 and top else repo
    section("status", git(repo, "status", "--porcelain"), "clean")
    has_upstream = git(repo, "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}")[0] == 0
    section("unpushed", git(repo, "log", "--oneline", "@{u}..") if has_upstream else (0, ""),
            "none" if has_upstream else "no upstream")
    code, base = git(repo, "symbolic-ref", "--short", "refs/remotes/origin/HEAD")
    base = base if code == 0 and base else ""
    default = base.partition("/")[2]
    integration = integration_branch(root)
    if integration and git(repo, "rev-parse", "--verify", "-q", "refs/remotes/origin/" + integration)[0] == 0:
        base = "origin/" + integration
    out.append("# base: " + (base or "unset"))
    if base:
        section("not merged into " + base, git(repo, "branch", "--no-merged", base))
    section("worktrees", git(repo, "worktree", "list"))
    section("stashes", git(repo, "stash", "list"))
    if base:
        keep = set(PROTECTED) | {default, integration}
        code, text = git(repo, "branch", "--no-color", "--no-column", "--merged", base)
        if not code:  # a line is a two-character marker and the name
            text = "\n".join(line for line in text.splitlines() if line[2:] not in keep)
        section("merged into " + base, (code, text))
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
