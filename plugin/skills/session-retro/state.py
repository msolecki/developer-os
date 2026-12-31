"""Prints the git state session-retro and cleanup check, read-only; without a base the branch sections are skipped (a bare
`--merged` compares HEAD).

The keep section names the worktrees and branches that must not be removed, with the reason. The merged section is what may
be proposed for removal, so it leaves out those and the default, integration and protected branches."""
import os
import re
import subprocess
import sys

USAGE = "usage: state.py [--base <ref>] [<repo dir>]"
PROTECTED = ("main", "master", "development", "develop", "dev")
# `Integration branch: <name>`, with backticks (also mid-line) or without (only at the start of a line or list item).
INTEGRATION = re.compile(r"[Ii]ntegration branch:?\s*`([A-Za-z0-9._/-]+)`"
                         r"|^[ \t]*(?:[-*][ \t]+)?[Ii]ntegration branch:[ \t]*([A-Za-z0-9][A-Za-z0-9._/-]*)", re.M)
# The reflog subjects of work made on a branch; a creation, a reset or a fast-forward is none.
OWN_WORK = re.compile(r"(?:commit|cherry-pick|revert|am)\b|[^:]*: Merge made")
STATE_FILE = os.path.join("docs", "plans", ".devos-state.md")


def git(repo, *args):
    try:
        # The repository's config must not start a signature program or a file-system monitor.
        p = subprocess.run(["git", "-C", repo, "-c", "core.quotepath=off", "-c", "log.showSignature=false",
                            "-c", "core.fsmonitor=false", *args],
                           capture_output=True, encoding="utf-8", errors="replace", timeout=10,
                           # A partial clone's lazy fetch would start the program the config names for its remote.
                           env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL=""))
    except (OSError, subprocess.SubprocessError) as e:
        return 1, str(e)
    return p.returncode, p.stdout.rstrip("\n")


def read(path):
    """The text of a file, or None when there is none; one that cannot be read raises OSError."""
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read(1 << 20)
    except FileNotFoundError:
        return None


def worktrees(repo):
    """(code, entries) of `git worktree list`, the main worktree first."""
    code, text = git(repo, "worktree", "list", "--porcelain")
    if code:
        return code, []
    entries = []
    for line in text.splitlines():
        key, _, value = line.partition(" ")
        if key == "worktree":
            entries.append({"path": value, "branch": "", "locked": False})
        elif key == "branch" and entries:
            entries[-1]["branch"] = value[len("refs/heads/"):]
        elif key == "locked" and entries:
            entries[-1]["locked"] = True
    return code, entries


def integration_branch(root, main=""):
    """The branch the first of AGENTS.md, CLAUDE.md and _Context.md names, else ''. _Context.md is often git-ignored,
    so a checkout without one reads the main checkout's. A file that cannot be read raises OSError: it may name one."""
    for name in ("AGENTS.md", "CLAUDE.md", "_Context.md"):
        text = read(os.path.join(root, name))
        if text is None and name == "_Context.md" and main:
            text = read(os.path.join(main, name))
        m = INTEGRATION.search(text or "")
        if m:
            return m.group(1) or m.group(2).rstrip(".")
    return ""


def active_runs(entries):
    """The parallel-lanes runs and implement-backlog batches a state file of any worktree still has a section for."""
    runs = set()
    for entry in entries:
        for section in re.split(r"(?m)^## ", read(os.path.join(entry["path"], STATE_FILE)) or ""):
            title = section.partition("\n")[0].strip()
            if title not in ("parallel-lanes", "implement-backlog"):
                continue
            runs.update(re.findall(r"\.worktrees/(?:batch-)?([\w.-]+)/", section))
            runs.update(re.findall(r"\(batch\s+([\w.-]+)\)", section))
            if title == "parallel-lanes":
                runs.update(os.path.basename(p.strip("`").rstrip("/"))
                            for p in re.findall(r"(?m)^Plan:[ \t]*(\S+)", section))
    return runs


def run_of(branch):
    """The run name a lane, integration or batch branch carries, else ''."""
    head, _, rest = branch.partition("/")
    if not rest:
        return ""
    if head in ("lanes", "integrate", "batch"):
        return rest.partition("/")[0]
    return head[len("batch-"):] if head.startswith("batch-") else ""


def holds(entry, entries):
    """One reason per registered worktree inside this one: `git worktree remove` would delete it with its changes."""
    top = os.path.realpath(entry["path"]) + os.sep
    reasons = []
    for other in entries:
        inner = other["path"]
        if not (os.path.realpath(inner).startswith(top) and os.path.isdir(inner)):
            continue
        code, text = git(inner, "status", "--porcelain", "--untracked-files=normal")
        count = len(text.splitlines())
        state_of = "unknown" if code else "clean" if not count else "dirty: %d path%s" % (count, "s" * (count > 1))
        reasons.append("holds %s (%s)" % (inner, state_of))
    return reasons


def kept(repo, entries, base, never):
    """(code, lines, branches): what must stay and why. `never` holds the names that are never classified."""
    # not %(refname:short): it prints `heads/<name>` for a branch that shares its name with a tag
    code, text = git(repo, "for-each-ref", "--format=%(refname:lstrip=2)", "refs/heads")
    if code:
        return code, [text], set()
    branches = [b for b in text.splitlines() if b not in never]
    lines, held = [], set()
    for entry in entries[1:]:  # the main worktree is never removed
        reasons = (["locked"] if entry["locked"] else []) + holds(entry, entries)
        lines += ["worktree %s: %s" % (entry["path"], r) for r in reasons]
        if reasons:
            held.add(entry["branch"])
    merged, trunk = set(), set()
    if base:
        for args, found in ((("for-each-ref", "--merged", base, "--format=%(refname:lstrip=2)", "refs/heads"), merged),
                            (("rev-list", "--first-parent", base), trunk)):
            code, text = git(repo, *args)
            if code:
                return code, [text], set()
            found.update(text.splitlines())
    try:
        runs = active_runs(entries)
    except OSError as e:  # which runs are active is unknown, so no branch can be offered for removal
        return 1, [str(e)], set()
    for branch in branches:
        if run_of(branch) in runs:
            lines.append("branch %s: active run %s" % (branch, run_of(branch)))
        elif branch in merged and git(repo, "rev-parse", "refs/heads/" + branch)[1] in trunk and not any(
                OWN_WORK.match(s) for s in git(repo, "log", "-g", "--format=%gs", "refs/heads/" + branch, "--")[1]
                .splitlines()):
            lines.append("branch %s: no commits of its own" % branch)
        else:
            continue
        held.add(branch)
    return 0, lines, held


def branch_of(repo, ref):
    """The branch name a ref stands for, without refs/heads/ or refs/remotes/<remote>/, else ''."""
    full = git(repo, "rev-parse", "--symbolic-full-name", ref)[1]
    if full.startswith("refs/heads/"):
        return full[len("refs/heads/"):]
    return full[len("refs/remotes/"):].partition("/")[2] if full.startswith("refs/remotes/") else ""


def full_ref(repo, name):
    """The branch a base name stands for, local then remote-tracking: git itself takes a tag of that name first. Any
    other name (a full ref, a commit) is returned as it is."""
    for ref in ("refs/heads/" + name, "refs/remotes/" + name, "refs/remotes/origin/" + name):
        if git(repo, "rev-parse", "--verify", "-q", ref)[0] == 0:
            return ref
    return name


def state(repo, base=""):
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
    # A branch never pushed has no upstream; what no remote-tracking ref holds is still unpushed.
    compared = has_upstream or (git(repo, "rev-parse", "--verify", "-q", "HEAD")[0] == 0
                                and bool(git(repo, "for-each-ref", "--count=1", "refs/remotes")[1]))
    rev_range = ["@{u}.."] if has_upstream else ["HEAD", "--not", "--remotes"]
    section("unpushed", git(repo, "log", "--oneline", *rev_range) if compared else (0, ""),
            "none" if compared else "no upstream")
    # not --short: with a tag `origin/<name>` it prints `remotes/origin/<name>`
    code, head = git(repo, "symbolic-ref", "refs/remotes/origin/HEAD")
    head = head[len("refs/remotes/"):] if code == 0 and head.startswith("refs/remotes/") else ""
    default = head.partition("/")[2]
    trees_code, entries = worktrees(repo)
    integration, unread = "", ""
    try:
        integration = integration_branch(root, entries[0]["path"] if entries else "")
    except OSError as e:  # the branch it may name is unknown, so no branch can be offered for removal
        unread = str(e)
    if not base:
        named = integration and git(repo, "rev-parse", "--verify", "-q", "refs/remotes/origin/" + integration)[0] == 0
        base = "origin/" + integration if named else head
    out.append("# base: " + (base or "unset"))
    ref = full_ref(repo, base) if base else ""
    if base:
        section("not merged into " + base, git(repo, "branch", "--no-merged", ref))
    section("worktrees", git(repo, "worktree", "list"))
    section("stashes", git(repo, "stash", "list"))
    never = set(PROTECTED) | {default, integration, base, branch_of(repo, ref) if base else ""}
    if unread:
        keep_code, lines, held = 1, [unread], set()
    elif trees_code:
        keep_code, lines, held = trees_code, [], set()
    else:
        keep_code, lines, held = kept(repo, entries, ref, never)
    section("keep", (keep_code, "\n".join(lines)))
    if base:
        code, text = git(repo, "branch", "--no-color", "--no-column", "--merged", ref)
        if keep_code:
            code, text = keep_code, "the keep section could not be read"
        if not code:  # a line is a two-character marker and the name; a detached HEAD is listed as `(HEAD ...)`
            text = "\n".join(line for line in text.splitlines()
                             if line[2:] not in never | held and not line[2:].startswith("("))
        section("merged into " + base, (code, text))
    return out


def main(argv):
    args, base = argv[1:], ""
    if args[:1] == ["--base"]:
        if len(args) < 2 or args[1].startswith("-"):
            args = [""] * 2  # a usage error
        else:
            base, args = args[1], args[2:]
    repo = args[0] if args else "."
    if len(args) > 1 or (args and not os.path.isdir(repo)) or (
            base and git(repo, "rev-parse", "--verify", "-q", base + "^{commit}")[0]):
        print(USAGE, file=sys.stderr)
        return 2
    for line in state(repo, base):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
