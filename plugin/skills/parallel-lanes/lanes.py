"""Starts, watches, stops, resumes and cleans up the lanes of the parallel-lanes skill, driven by <run-dir>/lanes.json.

Usage: python3 -I lanes.py launch <run-dir> [--missing]
       python3 -I lanes.py status|conflicts <run-dir>
       python3 -I lanes.py integrate <run-dir> [<lane> ...]
       python3 -I lanes.py resume|stop <run-dir> <lane>
       python3 -I lanes.py clean <run-dir> [--apply]

lanes.json: {"root": "/abs/repo", "base": "<commit>", "max_turns": 200, "manifests": ["package.json"],
             "lanes": [{"name": "api-retry", "budget_usd": 5, "model": "sonnet", "fast_check": "pnpm lint",
                        "check": "pnpm test retry", "allow": ["Bash(pnpm test:*)"], "drop_deny": [".claude/**"]}]}
A lane runs `claude -p` in <root>/.worktrees/<run>/<name> on branch lanes/<run>/<name>, where <run> is the run
directory's name, in its own session, so it outlives the caller; two runs never share a worktree or a branch.
`integrate` merges the lanes whose `check` passes into <root>/.worktrees/<run>/_integrate on branch integrate/<run>,
added at the base commit, where the full suite then runs, away from the main checkout. Logs and reports are data:
status prints them cut to one line and never acts on them.
"""
import json
import os
import re
import shlex
import subprocess
import sys
import time

USAGE = ("usage: lanes.py launch <run-dir> [--missing] | status|conflicts <run-dir> | integrate <run-dir> [<lane> ...]"
         " | resume|stop <run-dir> <lane> | clean <run-dir> [--apply]")
# A headless lane cannot answer a question: a user-level output style that adds approval gates (tdd-enforcer,
# architect) would stop it at "waiting for approval" with no report.
LANE_SETTINGS = '{"outputStyle":"default"}'
# POSIX signal numbers, the same on macOS and Linux (the `signal` module is outside the D2 import allowlist).
SIGTERM, SIGKILL = 15, 9
# No `git diff`: its `--output=<file>` writes anywhere, such as the main checkout's .git/config or a shell rc file.
TOOLS = ["Read", "Edit", "Write", "Glob", "Grep",
         "Bash(git status:*)", "Bash(git add:*)", "Bash(git commit:*)"]
# The lane's own git commands are the ones above; any other, through fast_check or allow, could take an output path.
# `git` as a word of its own, also after a path or a quote (`/usr/bin/git`, `sh -c 'git ...'`); not `gitleaks`.
GIT_RULE = re.compile(r"(^|[^A-Za-z0-9_.-])git([^A-Za-z0-9_.-]|$)")
# What the allowed fast check and `git commit` run; a lane must not rewrite it and then run it unprompted.
DENY = ["Makefile", ".husky/**", ".githooks/**", ".claude/**"]
# Never dropped: a lane that rewrites its worktree's .git file points git at a config of its own, and git runs
# commands that config names (core.fsmonitor, filters) for the lane's `git status` and for the orchestrator's.
# The `**/` forms cover a nested repository a lane could plant in a subdirectory and run `git status` in.
GIT_DENY = [".git", ".git/**", "**/.git", "**/.git/**"]
# A first word that runs a command or a program text it is given: through it a rule allows any command, git
# included. `find` runs one with -exec, `awk` takes its program on the command line.
WRAPPERS = re.compile(r"env|xargs|exec|eval|command|builtin|nohup|sudo|doas|time|timeout|nice|watch|script|busybox"
                      r"|find|[gmn]?awk|nix-shell|parallel|setsid|strace")
# A shell, interpreter or package runner is allowed only with a script, module or package after it (`sh check.sh`,
# `node check.mjs`, `python3 -m pytest`, `node --test`, `npx eslint`), never alone or with an option such as -c or -e,
# which take the program text from the command line. The check is best-effort: a script the rule names can still
# run anything, so the launch question names that risk.
INTERPRETERS = re.compile(r"(ba|z|da|k|mk|a|c|tc)?sh|fish|python[0-9.]*|pypy[0-9.]*|node(js)?|deno|bun|bunx|perl"
                          r"|ruby|php|lua(jit)?|osascript|pwsh|powershell|tclsh|wish|R|Rscript|npx|pnpx|uvx|pipx")
# Package managers that run an arbitrary package or binary through one of these subcommands.
RUNNER_SUBS = {"npm": {"exec", "x"}, "pnpm": {"exec", "dlx"}, "yarn": {"exec", "dlx"}, "bun": {"x", "run"},
               "uv": {"run"}, "pipx": {"run"}}
# Options that name a module or a test runner, so the program is not on the command line.
SAFE_OPTIONS = {"-m", "--test"}
REMEDY = "; put the command in a script and allow it as `sh <script>` or `node <script>`"
FILE_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit", "Read"}
# No lane-chosen config may run a command when this script itself calls git.
GIT_SAFE = ("-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null")
LANE = r"[a-z0-9][a-z0-9-]*"
# The run directory's name becomes a path segment and a branch segment: no dot, so no `..` and no `.lock`.
RUN = r"[A-Za-z0-9][A-Za-z0-9_-]*"
# Not a lane name (those start with [a-z0-9]), so it never collides with a lane's worktree.
INTEGRATE = "_integrate"
# A model alias (sonnet, opus) or a full model id; never a word that reads as an option.
MODEL = r"[a-z0-9][a-z0-9.\[\]-]*"
SESSION = r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
FINAL = ("DONE", "REVIEW", "BLOCKED")
START = 'p=${1}; shift; claude -p "$@" < "$p"; echo "EXIT=$?"'
CONTINUE = 'echo "Continue the task; your final report is not written yet." | claude -p "$@"; echo "EXIT=$?"'
WARN = "⚠"


def fail(*lines):
    for line in lines:
        print(line, file=sys.stderr)
    sys.exit(1)


def git(cwd, *args):
    """Returns (exit code, stdout); (-1, "") when git cannot run there."""
    try:
        p = subprocess.run(("git",) + GIT_SAFE + ("-C", cwd) + args, stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL, universal_newlines=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return -1, ""
    return p.returncode, p.stdout


def run_name(run):
    name = os.path.basename(run)
    if not re.fullmatch(RUN, name):
        fail("%s: a run directory's name must match %s: it names the run's worktrees and branches" % (name, RUN))
    return name


def tree_of(root, run, lane):
    """The lane's worktree: one directory per run, so a lane name reused by another run is another worktree."""
    return os.path.join(root, ".worktrees", run_name(run), lane)


def branch_of(run, lane):
    return "lanes/%s/%s" % (run_name(run), lane)


def number(value):
    # json.load accepts Infinity and NaN: an infinite budget would lift the cap the user approved.
    return isinstance(value, (int, float)) and not isinstance(value, bool) and value == value and abs(value) < 1e9


def strings(value):
    return isinstance(value, list) and all(isinstance(x, str) and x and not x.startswith("-") for x in value)


def opens_any_command(command):
    """True when a command prefix lets its rule run any command: a shell, a wrapper or an interpreter without a script."""
    words = command.replace("'", " ").replace('"', " ").split()
    if not words or words[0] in ("*", ":*"):
        return True
    first = os.path.basename(words[0])
    if WRAPPERS.fullmatch(first) or "=" in words[0]:
        return True
    if first in RUNNER_SUBS and (len(words) < 2 or words[1] in RUNNER_SUBS[first] and len(words) < 3):
        return True  # `npm:*` alone, or `pnpm exec:*` with no package after it
    if not INTERPRETERS.fullmatch(first):
        return False
    if len(words) < 2 or words[1].startswith((":", "*")):
        return True
    if words[1] in SAFE_OPTIONS:
        return words[1] == "-m" and (len(words) < 3 or words[2].startswith(("-", ":", "*")))
    return words[1].startswith("-")


def rule_problem(rule):
    """Returns why an `allow` rule may not reach a lane, or None. One tool rule, no wildcard Bash, no path outside."""
    m = re.fullmatch(r"([A-Za-z_]+)(?:\(([^(),\n]+)\))?", rule)
    if not m:
        return "is not a single tool rule such as Bash(node check.mjs:*)"
    tool, inner = m.group(1), m.group(2)
    if tool == "Bash":
        if inner is None:
            return "allows every Bash command; name a command prefix such as Bash(node check.mjs:*)"
        if opens_any_command(inner[:-2] if inner.endswith(":*") else inner):
            return "allows a shell, wrapper, interpreter or package runner that can run any command" + REMEDY
    if tool in FILE_TOOLS and inner is not None:
        path = inner.strip()
        if path.startswith(("/", "~", "$")) or ".." in path.split("/"):
            return "names a path outside the lane's worktree"
    return None


def command_problems(name, key, command):
    """The reasons a lane's fast_check or check cannot be used: fast_check becomes a Bash rule, where a bracket or a
    comma would close the rule and open another; check runs without a shell, so only its first word picks the program."""
    if not (isinstance(command, str) and command.strip() and not re.search(r"[\x00-\x1f\x7f(),]", command)):
        return ["%s: %s is not a one-line command without ( ) , or control characters" % (name, key)]
    if GIT_RULE.search(command):
        return ["%s: %s runs git; a lane gets only git status, add and commit" % (name, key)]
    if key == "check":
        try:
            shlex.split(command)
        except ValueError as e:
            return ["%s: check is not a valid command line: %s" % (name, e)]
    if opens_any_command(command):
        return ["%s: %s starts with a shell, wrapper, interpreter or package runner that can run any command%s"
                % (name, key, REMEDY)]
    return []


def validate(cfg):
    """Returns the reasons lanes.json cannot be launched; an empty list when it can."""
    if not isinstance(cfg, dict):
        return ["lanes.json: not an object"]
    errors = ["lanes.json: unknown key %s" % k for k in sorted(set(cfg) - {"root", "base", "max_turns", "manifests", "lanes"})]
    root = cfg.get("root")
    if not (isinstance(root, str) and os.path.isabs(root) and os.path.isdir(root)):
        errors.append("lanes.json: root is not an absolute path to a directory")
    if not (isinstance(cfg.get("base"), str) and re.fullmatch(r"[0-9a-f]{40,64}", cfg["base"])):
        errors.append("lanes.json: base is not a full commit id (git rev-parse <base>)")
    if not (number(cfg.get("max_turns")) and int(cfg["max_turns"]) == cfg["max_turns"] and cfg["max_turns"] > 0):
        errors.append("lanes.json: max_turns is not a positive whole number")
    if not strings(cfg.get("manifests")):
        errors.append("lanes.json: manifests is not a list of paths (the package manifest; [] when there is none)")
    lanes = cfg.get("lanes")
    if not (isinstance(lanes, list) and lanes):
        return errors + ["lanes.json: lanes is not a list with at least one lane"]
    seen = set()
    for lane in lanes:
        name = lane.get("name") if isinstance(lane, dict) else None
        if not (isinstance(name, str) and re.fullmatch(r"[a-z0-9][a-z0-9-]*", name)):
            errors.append("lanes.json: a lane's name is not [a-z0-9-]: %r" % (name,))
            continue
        if name in seen:
            errors.append("%s: named twice" % name)
        seen.add(name)
        errors += ["%s: unknown key %s" % (name, k)
                   for k in sorted(set(lane) - {"name", "budget_usd", "model", "fast_check", "check", "allow",
                                                "drop_deny"})]
        if not (number(lane.get("budget_usd")) and lane["budget_usd"] > 0):
            errors.append("%s: budget_usd is required: a positive number of US dollars, there is no default" % name)
        if "model" in lane and not (isinstance(lane["model"], str) and re.fullmatch(MODEL, lane["model"])):
            errors.append("%s: model is not a model alias or id such as sonnet or claude-sonnet-5-5" % name)
        errors += command_problems(name, "fast_check", lane.get("fast_check"))
        if "check" in lane:
            errors += command_problems(name, "check", lane["check"])
        allow = lane.get("allow", [])
        if not strings(allow) or any(re.search(r"[\x00-\x1f\x7f]", x) for x in allow):
            errors.append("%s: allow is not a list of single tool rules such as Bash(node check.mjs:*)" % name)
        elif any(GIT_RULE.search(x) for x in allow):
            errors.append("%s: allow names a git command; a lane gets only git status, add and commit" % name)
        else:
            errors += ["%s: allow entry %s %s" % (name, x, rule_problem(x)) for x in allow if rule_problem(x)]
        drop = lane.get("drop_deny", [])
        known = DENY + (cfg["manifests"] if strings(cfg.get("manifests")) else [])
        if not (strings(drop) and all(p in known for p in drop)):
            errors.append("%s: drop_deny names a path outside the deny list (%s)" % (name, ", ".join(known)))
    return errors


def load(run):
    """Returns the validated lanes.json, its real root and the run directory's path relative to that root."""
    try:
        with open(os.path.join(run, "lanes.json"), encoding="utf-8") as f:
            cfg = json.load(f)
    except (OSError, ValueError) as e:
        fail("lanes.json: cannot read: %s" % e)
    errors = validate(cfg)
    if errors:
        fail(*errors)
    root = os.path.realpath(cfg["root"])
    rel = os.path.relpath(run, root)
    if rel.startswith(".."):
        fail("lanes.json: the run directory is not inside root %s" % root)
    return cfg, root, rel


def locate(run):
    """For the read-only subcommands: (root, run dir relative to it, base commit or None), also without lanes.json."""
    root = base = None
    try:
        with open(os.path.join(run, "lanes.json"), encoding="utf-8") as f:
            cfg = json.load(f)
        if isinstance(cfg.get("root"), str) and os.path.isdir(cfg["root"]):
            root = os.path.realpath(cfg["root"])
        if isinstance(cfg.get("base"), str) and re.fullmatch(r"[0-9a-f]{7,64}", cfg["base"]):
            base = cfg["base"]
    except (OSError, ValueError, AttributeError):  # no usable lanes.json: root stays unset, git below finds it
        pass
    if not root:
        code, out = git(run, "rev-parse", "--show-toplevel")
        if code != 0 or not out.strip():
            fail("%s: no lanes.json with a root, and not inside a git repository" % run)
        root = os.path.realpath(out.strip())
    return root, os.path.relpath(run, root), base


def lane_args(cfg, lane):
    tools = TOOLS + ["Bash(%s:*)" % lane["fast_check"].strip()] + lane.get("allow", [])
    drop = lane.get("drop_deny", [])
    paths = [p for p in cfg["manifests"] + DENY if p not in drop] + GIT_DENY
    deny = [rule % p for p in paths for rule in ("Edit(%s)", "Write(%s)")]
    args = (["--model", lane["model"]] if "model" in lane else []) + [
        "--max-turns", str(int(cfg["max_turns"])), "--max-budget-usd", str(lane["budget_usd"]),
        # stream-json writes one event per line as the lane works, so status can show its last action.
        "--output-format", "stream-json", "--verbose", "--settings", LANE_SETTINGS,
        "--permission-mode", "acceptEdits", "--allowedTools"] + tools
    return args + (["--disallowedTools"] + deny if deny else [])


def spawn(script, args, cwd, log, mode):
    """Starts the lane as the leader of a new session (setsid), so the end of the caller's turn does not kill it."""
    with open(log, mode) as out:
        p = subprocess.Popen(["sh", "-c", script, "lane"] + args, cwd=cwd, stdin=subprocess.DEVNULL, stdout=out,
                             stderr=subprocess.STDOUT, start_new_session=True)
    keep_awake(p.pid)
    return p.pid


def keep_awake(pid):
    """On macOS, keeps the machine out of idle sleep while the lane's wrapper runs; a detached lane stalls in it.
    Fails open: no caffeinate, no keep-awake."""
    if sys.platform != "darwin":
        return
    try:
        subprocess.Popen(["caffeinate", "-i", "-w", str(pid)], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
    except (OSError, ValueError):  # caffeinate missing or not startable: keep-awake is best-effort, nothing to do
        pass


def session_id():
    b = bytearray(os.urandom(16))
    b[6] = (b[6] & 0x0F) | 0x40
    b[8] = (b[8] & 0x3F) | 0x80
    h = bytes(b).hex()
    return "-".join((h[:8], h[8:12], h[12:16], h[16:20], h[20:]))


def hashed_files(run):
    names = ["LANES.md", "lanes.json"] + sorted(n for n in os.listdir(run) if n.startswith("prompt-") and n.endswith(".md"))
    return [os.path.join(run, n) for n in names]


def changed_files(run, root):
    """Returns the files of hashes.txt whose content differs now, relative to root; None when there is no hashes.txt."""
    try:
        with open(os.path.join(run, "hashes.txt"), encoding="utf-8") as f:
            pairs = [line.rstrip("\n").split(" ", 1) for line in f if " " in line]
    except OSError:
        return None
    return [path for digest, path in pairs if git(root, "hash-object", path)[1].strip() != digest]


def pids(run):
    """Returns {lane: (pid, session id or "")} from the last pids.txt line of each lane, in first-seen order."""
    last = {}
    try:
        with open(os.path.join(run, "pids.txt"), encoding="utf-8") as f:
            for line in f:
                parts = line.split()
                # A lane can write this file through an allowed git output path: only a lane name, a PID and a
                # UUID count, so no word of it can reach `claude` as an option or the file system as a path.
                if len(parts) in (2, 3) and re.fullmatch(LANE, parts[0]) and parts[1].isdigit() and not line[:1].isspace() \
                        and (len(parts) == 2 or re.fullmatch(SESSION, parts[2])):
                    last[parts[0]] = (parts[1], parts[2] if len(parts) > 2 else "")
    except OSError:  # no pids.txt yet (nothing spawned) or unreadable: report no pids
        pass
    return last


def common_dir(root):
    """The repository's shared git directory: <root>/.git for a main checkout, the main checkout's .git when root is
    itself a linked worktree. None when git cannot tell."""
    code, out = git(root, "rev-parse", "--git-common-dir")
    if code != 0 or not out.strip():
        return None
    return os.path.realpath(os.path.join(root, out.strip()))


def own_gitdir(tree, root):
    """The worktree still has the .git file `git worktree add` wrote: a pointer into the repository's own
    <common dir>/worktrees, absolute or relative to the worktree (worktree.useRelativePaths). Anything else is a
    lane-made git directory, and git must not run in it."""
    try:
        with open(os.path.join(tree, ".git"), "rb") as f:
            text = f.read(4096).decode("utf-8", "replace").strip()
    except OSError:
        return False
    if not text.startswith("gitdir: ") or "\n" in text:
        return False
    common = common_dir(root)
    if common is None:
        return False
    target = os.path.realpath(os.path.join(tree, text[len("gitdir: "):]))
    return os.path.dirname(target) == os.path.join(common, "worktrees")


# A sandbox such as srt denies the exec of `ps` (OSError EPERM) but lets a process read the kernel's process table;
# without `ps` the kernel is asked instead (D41). macOS `struct kinfo_proc` (LP64): the start `timeval` at 0,
# `kp_proc.p_pid` at 40, `kp_eproc.e_pgid` at 564; the record size is the kernel's answer for one process, and a
# listing in which this process does not carry its own group is refused.
KP_PID, KP_PGID = 40, 564
CTL_KERN, KERN_ARGMAX, KERN_PROC, KERN_PROC_ALL, KERN_PROC_PID, KERN_PROCARGS2 = 1, 8, 14, 0, 1, 49
PROC_PIDVNODEPATHINFO, VNODE_INFO_SIZE, MAXPATHLEN = 9, 152, 1024


def int32(raw, at):
    return int.from_bytes(raw[at:at + 4], sys.byteorder, signed=True)


def sysctl(mib, size=None):
    """The bytes macOS sysctl answers for mib, in a buffer of size bytes (by default the size it asks for, with room
    for a table that grows); None when it fails or is not macOS."""
    if sys.platform != "darwin":
        return None
    try:
        import ctypes
        libc = ctypes.CDLL(None, use_errno=True)
        libc.sysctl.argtypes = [ctypes.POINTER(ctypes.c_int), ctypes.c_uint, ctypes.c_void_p,
                                ctypes.POINTER(ctypes.c_size_t), ctypes.c_void_p, ctypes.c_size_t]
        libc.sysctl.restype = ctypes.c_int
        name = (ctypes.c_int * len(mib))(*mib)
        if size is None:
            need = ctypes.c_size_t(0)
            if libc.sysctl(name, len(mib), None, ctypes.byref(need), None, 0) != 0:
                return None
            size = need.value + need.value // 8 + 4096
        buf = ctypes.create_string_buffer(size)
        got = ctypes.c_size_t(size)
        if libc.sysctl(name, len(mib), buf, ctypes.byref(got), None, 0) != 0:
            return None
        return buf.raw[:got.value]
    except (ImportError, OSError, AttributeError, ValueError):
        return None


def kernel_processes():
    """[(pid, pgid)] of every process from the kernel, without `ps`: /proc on Linux, sysctl KERN_PROC_ALL on macOS.
    None when the kernel will not list, or lists this process outside its own group (an unknown record layout)."""
    rows = []
    if os.path.isdir("/proc/self"):
        for name in os.listdir("/proc"):
            if not name.isdigit():
                continue
            try:
                with open("/proc/%s/stat" % name, "rb") as f:
                    rows.append((int(name), int(f.read().rsplit(b")", 1)[1].split()[2])))
            except (OSError, IndexError, ValueError):
                continue
    else:
        one = sysctl([CTL_KERN, KERN_PROC, KERN_PROC_PID, os.getpid()], 4096)
        if not one or len(one) < KP_PGID + 4:
            return None
        stride = len(one)
        raw = None
        for _ in range(3):  # the table may outgrow the room between the two calls
            raw = sysctl([CTL_KERN, KERN_PROC, KERN_PROC_ALL])
            if raw is not None:
                break
        if raw is None or len(raw) % stride:
            return None
        rows = [(int32(raw, o + KP_PID), int32(raw, o + KP_PGID)) for o in range(0, len(raw) - stride + 1, stride)]
    return rows if (os.getpid(), os.getpgrp()) in rows else None


def kernel_command(pid):
    """A process's arguments joined by spaces, as `ps -o command` prints them, from /proc/<pid>/cmdline or macOS
    KERN_PROCARGS2 (its arguments only, never the environment that follows them there). None when the kernel will
    not say: the process is gone or belongs to another user."""
    try:
        with open("/proc/%d/cmdline" % pid, "rb") as f:
            raw = f.read()
        return raw.rstrip(b"\0").replace(b"\0", b" ").decode("utf-8", "replace") or None
    except OSError:  # no /proc (macOS) or the process is gone: fall back to the KERN_PROCARGS2 sysctl
        pass
    argmax = sysctl([CTL_KERN, KERN_ARGMAX], 4)
    raw = sysctl([CTL_KERN, KERN_PROCARGS2, pid], int32(argmax, 0)) if argmax and len(argmax) == 4 else None
    return procargs(raw) if raw else None


def procargs(raw):
    """The arguments in a macOS KERN_PROCARGS2 answer, joined by spaces: argc, the executable's path padded with NULs
    to a multiple of 8 bytes, then argc arguments, each ending in a NUL, then the environment. None unless exactly
    argc non-empty arguments end before the environment where that layout puts them: an empty argument (one the
    padding would hide) or padding of another length makes the boundary uncertain, and the environment must never
    be read as an argument."""
    if len(raw) < 4:
        return None
    argc, rest = int32(raw, 0), raw[4:]
    end = rest.find(b"\0")
    start = (end + 8) & ~7
    if argc < 1 or end < 1 or len(rest) < start or rest[end:start].strip(b"\0"):
        return None
    args = rest[start:].split(b"\0", argc)
    if len(args) != argc + 1 or not all(args[:argc]):
        return None
    return b" ".join(args[:argc]).decode("utf-8", "replace")


def processes(target):
    """[(pid, pgid, command)] of every process. `ps` first; the kernel when `ps` cannot be started or lists nothing,
    and then the command line is read only for the processes whose PID or group is target (None where the kernel will
    not say). None when neither can list."""
    try:
        p = subprocess.run(["ps", "-ww", "-A", "-o", "pid=", "-o", "pgid=", "-o", "command="], stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL, universal_newlines=True)
        rows = []
        for line in p.stdout.splitlines():
            parts = line.split(None, 2)
            if len(parts) == 3 and parts[0].isdigit() and parts[1].isdigit():
                rows.append((int(parts[0]), int(parts[1]), parts[2]))
        if rows:
            return rows
    except OSError:  # `ps` cannot be started: fall back to the kernel's process table
        pass
    listed = kernel_processes()
    if listed is None:
        return None
    return [(p, g, kernel_command(p) if target in (p, g) else None) for p, g in listed]


def kernel_start(pid):
    """When a process started, in seconds since the epoch, from /proc or macOS KERN_PROC_PID; None when it is gone."""
    try:
        with open("/proc/%d/stat" % pid, "rb") as f:
            ticks = int(f.read().rsplit(b")", 1)[1].split()[19])
        with open("/proc/uptime", "rb") as f:
            uptime = float(f.read().split()[0])
        return time.time() - uptime + ticks / os.sysconf("SC_CLK_TCK")
    except (OSError, IndexError, ValueError):  # no /proc (macOS) or bad stat: fall back to the KERN_PROC_PID sysctl
        pass
    raw = sysctl([CTL_KERN, KERN_PROC, KERN_PROC_PID, pid], 4096)
    if not raw or len(raw) < KP_PGID + 4 or int32(raw, KP_PID) != pid:
        return None
    return int.from_bytes(raw[:8], sys.byteorder, signed=True) + int32(raw, 8) / 1e6


def age(pid):
    """How long a process has run, as `ps -o etime` prints it ([[dd-]hh:]mm:ss); "" when it is gone."""
    try:
        out = subprocess.run(["ps", "-o", "etime=", "-p", str(pid)], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                             universal_newlines=True).stdout.strip()
        if out:
            return out
    except OSError:  # `ps` cannot be started: compute the age from the kernel's start time instead
        pass
    start = kernel_start(pid)
    if start is None:
        return ""
    minutes, seconds = divmod(max(0, int(time.time() - start)), 60)
    hours, minutes = divmod(minutes, 60)
    days, hours = divmod(hours, 24)
    return ("%d-" % days if days else "") + ("%02d:" % hours if days or hours else "") + "%02d:%02d" % (minutes, seconds)


def kernel_cwd(pid):
    """The working directory of a process from macOS proc_pidinfo (PROC_PIDVNODEPATHINFO), or None."""
    if sys.platform != "darwin":
        return None
    try:
        import ctypes
        libc = ctypes.CDLL(None, use_errno=True)
        libc.proc_pidinfo.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_uint64, ctypes.c_void_p, ctypes.c_int]
        libc.proc_pidinfo.restype = ctypes.c_int
        size = 2 * (VNODE_INFO_SIZE + MAXPATHLEN)
        buf = ctypes.create_string_buffer(size)
        if libc.proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, buf, size) != size:
            return None
    except (ImportError, OSError, AttributeError, ValueError):
        return None
    path = buf.raw[VNODE_INFO_SIZE:VNODE_INFO_SIZE + MAXPATHLEN].split(b"\0")[0]
    return os.path.realpath(os.fsdecode(path)) if path.startswith(b"/") else None


def cwd_of(pid):
    """The working directory of a process, or None when neither /proc, proc_pidinfo nor lsof can tell."""
    try:
        return os.path.realpath(os.readlink("/proc/%d/cwd" % pid))
    except OSError:  # no /proc (macOS) or the process is gone: fall back to proc_pidinfo, then lsof
        pass
    where = kernel_cwd(pid)
    if where:
        return where
    try:
        p = subprocess.run(["lsof", "-a", "-p", str(pid), "-d", "cwd", "-Fn"], stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL, universal_newlines=True, timeout=10)
    except (OSError, subprocess.SubprocessError):
        return None
    names = [line[1:] for line in p.stdout.splitlines() if line.startswith("n")]
    return os.path.realpath(names[0]) if names else None


def lane_processes(pid, sid="", tree=None):
    """Returns [(pid, pgid)] of the lane's live processes. The recorded PID is the `sh -c` wrapper; it leads its own
    session, so `claude` and what it starts stay in its group after the wrapper alone is killed. First the recorded
    PID and the group's processes whose command line holds `claude -p` and the session id (a reused PID holds
    neither; a pids.txt line from before session ids is matched on the script text alone). When none does (the native
    `claude` shows a bare `claude` there), a process of the group whose working directory is the lane's worktree: a
    PID is never reused while a group of that id lives, and another group's process would have to sit in the worktree.
    Without `ps` the kernel gives the same three facts (D41); a process whose command line it will not give matches
    only the working-directory rule. When nothing can list the processes, the script stops rather than guess."""
    try:
        pid = int(pid)
    except ValueError:
        return []
    rows = processes(pid)
    if rows is None:
        fail("cannot list processes: `ps` cannot be started and the kernel's process table cannot be read; "
             "run lanes.py outside the sandbox, or where `ps` may run, to tell whether a lane is running")
    found, group = [], []
    for p, g, command in rows:
        if pid in (p, g) and command and "claude -p" in command and (not sid or sid in command):
            found.append((p, g))
        elif g == pid and p != pid:
            group.append((p, pid))
    if found or not tree or pid <= 1:
        return found
    where = os.path.realpath(tree)
    return next(([member] for member in group if cwd_of(member[0]) == where), [])


def running(pid, sid="", tree=None):
    return bool(lane_processes(pid, sid, tree))


def report_line(root, run, rel, lane):
    try:
        with open(os.path.join(tree_of(root, run, lane), rel, "REPORT-%s.md" % lane), encoding="utf-8",
                  errors="replace") as f:
            return f.readline().strip()
    except OSError:
        return ""


def one_line(text, limit):
    # Lane output is data: a terminal escape sequence in it must not reach the user's terminal.
    text = re.sub(r"\x1b\[[0-9;?]*[ -/]*[@-~]|[\x00-\x1f\x7f-\x9f]", " ", str(text))
    text = " ".join(text.split())
    return text if len(text) <= limit else text[:limit - 1] + "…"


def launch(run, flag=""):
    """Starts every lane; with --missing, after a launch that stopped part-way, only the lanes pids.txt does not name."""
    missing = flag == "--missing"
    started_before = pids(run)
    if not missing and os.path.exists(os.path.join(run, "pids.txt")):
        fail("lanes already launched from %s; start the lanes that did not start with launch --missing" % run)
    if missing and not started_before:
        fail("no lanes launched from %s: launch it without --missing" % run)
    cfg, root, _ = load(run)
    if missing:
        changed = changed_files(run, root)
        if changed is None:
            fail("no hashes.txt in %s: the lanes were not launched from it" % run)
        if changed:
            fail(*["changed since launch: %s" % path for path in changed])
    todo = [lane for lane in cfg["lanes"] if lane["name"] not in started_before]
    if not todo:
        fail("every lane of %s has started; check them with status" % run)
    problems = []
    for lane in todo:
        name = lane["name"]
        if not os.path.isfile(os.path.join(run, "prompt-%s.md" % name)):
            problems.append("%s: no prompt-%s.md in the run directory" % (name, name))
        tree = tree_of(root, run, name)
        # A plain directory inside the checkout answers rev-parse with the main checkout's HEAD: the lane would
        # commit on the user's branch. Only a worktree `git worktree add` made, rooted at its own path, counts.
        code, top = git(tree, "rev-parse", "--show-toplevel")
        if code != 0 or os.path.realpath(top.strip()) != os.path.realpath(tree) or not own_gitdir(tree, root):
            problems.append("%s: %s is not a git worktree of this repository (git worktree add)" % (name, tree))
            continue
        code, head = git(tree, "rev-parse", "HEAD")
        if code != 0 or head.strip() != cfg["base"]:
            problems.append("%s: worktree HEAD is not %s" % (name, cfg["base"]))
    if not os.path.isfile(os.path.join(run, "LANES.md")):
        problems.append("no LANES.md in the run directory")
    if problems:
        fail(*problems)
    lines = []
    for path in [] if missing else hashed_files(run):
        code, out = git(root, "hash-object", path)
        if code != 0:
            fail("cannot hash %s" % path)
        lines.append("%s %s\n" % (out.strip(), os.path.relpath(path, root)))
    # Every argument list is built before the first lane starts, so a lane that cannot start leaves none running.
    plans = [(lane["name"], session_id(), lane) for lane in todo]
    argvs = [[os.path.join(run, "prompt-%s.md" % name), "--session-id", sid] + lane_args(cfg, lane)
             for name, sid, lane in plans]
    if any("\x00" in a for argv in argvs for a in argv):
        fail("a lane argument holds a NUL byte")
    if not missing:
        with open(os.path.join(run, "hashes.txt"), "w", encoding="utf-8") as f:
            f.writelines(lines)
    started = sorted(started_before)
    for (name, sid, _), argv in zip(plans, argvs):
        try:
            pid = spawn(START, argv, tree_of(root, run, name), os.path.join(run, "log-%s.txt" % name), "wb")
        except (OSError, ValueError) as e:
            fail("%s: cannot start: %s" % (name, e),
                 "started before it: %s; check them with status, and once the cause is fixed start the rest with "
                 "launch --missing" % (", ".join(started) or "none"))
        started.append(name)
        with open(os.path.join(run, "pids.txt"), "a", encoding="utf-8") as f:
            f.write("%s %d %s\n" % (name, pid, sid))
        print("%s %d %s" % (name, pid, sid))


def resume(run, name):
    cfg, root, rel = load(run)
    changed = changed_files(run, root)
    if changed is None:
        fail("no hashes.txt in %s: the lanes were not launched from it" % run)
    if changed:
        fail(*["changed since launch: %s" % path for path in changed])
    lane = next((x for x in cfg["lanes"] if x["name"] == name), None)
    if lane is None:
        fail("%s: no such lane in lanes.json" % name)
    pid, sid = pids(run).get(name, ("", ""))
    if not sid:
        fail("%s: no session id in pids.txt" % name)
    tree = tree_of(root, run, name)
    if running(pid, sid, tree):
        fail("%s is still running" % name)
    if report_line(root, run, rel, name).startswith(FINAL):
        fail("%s has a final report" % name)
    if not os.path.isdir(tree):
        fail("%s: no worktree at %s" % (name, tree))
    if not own_gitdir(tree, root):
        fail("%s: worktree .git file changed; do not resume it, inspect the worktree" % name)
    log = os.path.join(run, "log-%s.txt" % name)
    with open(log, "a", encoding="utf-8") as f:
        f.write("--- resumed %s\n" % time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()))
    pid = spawn(CONTINUE, ["--resume", sid] + lane_args(cfg, lane), tree, log, "ab")
    with open(os.path.join(run, "pids.txt"), "a", encoding="utf-8") as f:
        f.write("%s %d %s\n" % (name, pid, sid))
    print("%s %d %s" % (name, pid, sid))


def signal_lane(pid, procs, sig):
    """Signals the group the recorded PID leads when one of the lane's processes is in it, else each lane process."""
    if any(pgid == pid for _, pgid in procs):
        try:
            os.killpg(pid, sig)
        except OSError:  # the group is already gone: nothing left to signal
            pass
    for p, pgid in procs:
        if pgid != pid:
            try:
                os.kill(p, sig)
            except OSError:  # the process already exited: nothing left to signal
                pass


def wait_gone(pid, sid, tree, seconds):
    for _ in range(int(seconds * 10)):
        if not lane_processes(pid, sid, tree):
            return True
        time.sleep(0.1)
    return not lane_processes(pid, sid, tree)


def stop(run, name):
    """Ends a running lane: SIGTERM to its process group (the wrapper, claude and what claude started), SIGKILL to
    what is still alive after 10 s, then a `--- stopped` line in its log. The lane stays resumable."""
    if not re.fullmatch(LANE, name):
        fail("%s: not a lane name" % name)
    root, _, _ = locate(run)
    entry = pids(run).get(name)
    if entry is None:
        fail("%s: no such lane in pids.txt" % name)
    pid, sid = int(entry[0]), entry[1]
    # pids.txt is lane-writable: signal only a group that holds this lane's claude, never PID 1 or this script's own.
    if not sid:
        fail("%s: no session id in pids.txt" % name)
    if pid <= 1 or pid in (os.getpid(), os.getpgrp()):
        fail("%s: pids.txt names PID %d, which is not a lane" % (name, pid))
    tree = tree_of(root, run, name)
    procs = lane_processes(pid, sid, tree)
    if not procs:
        fail("%s is not running" % name)
    signal_lane(pid, procs, SIGTERM)
    if not wait_gone(pid, sid, tree, 10):
        signal_lane(pid, lane_processes(pid, sid, tree), SIGKILL)
        if not wait_gone(pid, sid, tree, 2):
            fail("%s: still running after SIGKILL" % name)
    with open(os.path.join(run, "log-%s.txt" % name), "a", encoding="utf-8") as f:
        f.write("--- stopped %s\n" % time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()))
    print("%s stopped" % name)


def copy_report(src, dst):
    """Copies a lane's report, a regular file of at most 1 MB, never a link a lane planted to another file."""
    try:
        st = os.lstat(src)
        if not (st.st_mode & 0o170000 == 0o100000 and st.st_size <= 1 << 20):
            return False
        with open(src, "rb") as f:
            data = f.read()
        with open(dst, "wb") as f:
            f.write(data)
    except OSError:
        return False
    return True


def clean(run, flag=""):
    """Prints which lane worktrees of the run can go and which stay, and why; with --apply, removes them. A worktree
    with uncommitted changes, a running lane and a lane-made .git file stay; a branch with commits past the base stays."""
    apply = flag == "--apply"
    root, rel, base = locate(run)
    lanes = pids(run)
    top = os.path.join(root, ".worktrees", run_name(run))
    names = sorted(n for n in os.listdir(top) if re.fullmatch(LANE, n)) if os.path.isdir(top) else []
    plan = []
    for name in names:
        tree = os.path.join(top, name)
        where = os.path.relpath(tree, root)
        if name in lanes and running(lanes[name][0], lanes[name][1], tree):
            print("keep %s: the lane is running; stop it first" % where)
            continue
        if not own_gitdir(tree, root):
            print("keep %s: not a worktree of this repository, or its .git file changed; inspect it by reading files"
                  % where)
            continue
        code, out = git(tree, "status", "--porcelain")
        if code != 0 or out.strip():
            print("keep %s: %s" % (where, "uncommitted changes" if code == 0 else "git status failed"))
            continue
        branch = branch_of(run, name)
        code, out = git(root, "rev-list", branch, "^%s" % base) if base else (-1, "")
        ahead = len(out.splitlines()) if code == 0 else None
        if ahead == 0:
            note = "branch %s has no commit past the base: deleted" % branch
        else:
            note = "branch %s kept: %s" % (branch, "commits past the base: %d" % ahead if ahead else "no base to compare")
        final = report_line(root, run, rel, name).startswith(FINAL)
        resumable = "" if final else "; the lane could still be resumed, removing it ends it"
        print("remove %s (%s%s)" % (where, note, resumable))
        plan.append((name, tree, where, branch, ahead == 0))
    if os.path.lexists(os.path.join(top, INTEGRATE)):
        print("keep %s: the integration worktree; remove it as merge.md says"
              % os.path.relpath(os.path.join(top, INTEGRATE), root))
    if not apply:
        print("Nothing changed. %d to remove; after the user's yes: lanes.py clean <run-dir> --apply" % len(plan))
        return
    failed = False
    for name, tree, where, branch, empty in plan:
        report = os.path.join(tree, rel, "REPORT-%s.md" % name)
        if os.path.lexists(report) and not copy_report(report, os.path.join(run, "REPORT-%s.md" % name)):
            print("kept %s: its report could not be copied into the run directory" % where, file=sys.stderr)
            failed = True
            continue
        # Never --force: git refuses a worktree that changed since the plan, and it stays.
        if git(root, "worktree", "remove", tree)[0] != 0:
            print("kept %s: git worktree remove failed" % where, file=sys.stderr)
            failed = True
            continue
        print("removed %s" % where)
        if empty:
            if git(root, "branch", "-D", branch)[0] == 0:
                print("deleted branch %s" % branch)
            else:
                print("kept branch %s: git branch -D failed" % branch, file=sys.stderr)
                failed = True
    if failed:
        sys.exit(1)


def action_of(event):
    """The last tool call of a stream-json assistant event, as `<tool> <file, command or pattern>`, or None."""
    message = event.get("message")
    content = message.get("content") if isinstance(message, dict) else None
    action = None
    for block in content if isinstance(content, list) else []:
        if isinstance(block, dict) and block.get("type") == "tool_use":
            args = block.get("input") if isinstance(block.get("input"), dict) else {}
            what = next((args[k] for k in ("file_path", "command", "pattern", "path", "description")
                         if isinstance(args.get(k), str)), "")
            action = ("%s %s" % (block.get("name", "?"), what)).strip()
    return action


def read_log(path):
    """Reads a lane log: `claude -p --output-format stream-json` events (or one `json` result line, from a lane
    launched before stream-json), `EXIT=` lines and the `--- resumed` and `--- stopped` lines lanes.py writes.
    Returns a dict: the session cost or None, and, for the latest run, its EXIT or None, its result object or None,
    its last line that is not an event, whether it was stopped, its last tool call and its turn count."""
    log = {"cost": None, "code": None, "result": None, "last": "", "stopped": False, "action": "", "turns": None}
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            lines = f.read().splitlines()
    except OSError:
        return log
    totals, messages = {}, set()
    for line in lines:
        if line.startswith("--- resumed "):
            log.update(code=None, result=None, last="", stopped=False, action="", turns=None)
            messages = set()
            continue
        if line.startswith("--- stopped "):
            log["stopped"] = True
            continue
        rest = line.strip()
        brace = rest.find("{")
        if brace >= 0:
            try:
                obj, end = json.JSONDecoder().raw_decode(rest[brace:])
            except ValueError:
                obj = None
            if isinstance(obj, dict) and isinstance(obj.get("type"), str):
                rest = rest[brace + end:].strip()
                if obj["type"] == "assistant":
                    # One assistant message can come as several events with one id; an event without an id counts once.
                    message = obj.get("message")
                    mid = message.get("id") if isinstance(message, dict) else None
                    messages.add(mid if isinstance(mid, str) and mid else "#%d" % len(messages))
                    log["action"] = action_of(obj) or log["action"]
                    log["turns"] = len(messages)
            if isinstance(obj, dict) and obj.get("type") == "result":
                log["result"] = obj
                if number(obj.get("num_turns")):
                    log["turns"] = int(obj["num_turns"])
                cost = obj.get("total_cost_usd")
                if number(cost):
                    # A resumed session's result already holds the session's earlier spend (Claude Code 2.1.277+),
                    # so one session counts once, at its highest total; a crash result may carry zero.
                    sid = str(obj.get("session_id") or "")
                    totals[sid] = max(totals.get(sid, 0), cost)
        m = re.fullmatch(r"EXIT=(\d+)", rest)
        if m:
            log["code"] = int(m.group(1))
        elif rest:
            log["last"] = rest
    log["cost"] = sum(totals.values()) if totals else None
    return log


def quote(result, last, action=""):
    if result is None:
        if last:
            return 'last log line: "%s"' % one_line(last, 200)
        return 'last action: "%s"' % one_line(action, 200) if action else "the log is empty"
    text = result.get("result")
    if not (isinstance(text, str) and text.strip()):
        errors = result.get("errors")
        text = "; ".join(str(e) for e in errors) if isinstance(errors, list) and errors else result.get("subtype", "")
    return 'result: "%s"' % one_line(text, 200)


def idle_minutes(log, tree):
    """Minutes since the lane's last log event or last commit: a stream-json log grows with every event. None when
    there is neither (tree is None when git must not run in the worktree)."""
    newest = 0
    try:
        newest = os.stat(log).st_mtime
    except OSError:  # no log file yet: newest stays 0 and only the last commit's time counts
        pass
    code, out = git(tree, "log", "-1", "--format=%ct") if tree else (-1, "")
    if code == 0 and out.strip().isdigit():
        newest = max(newest, int(out))
    return "%d min" % (int(time.time() - newest) // 60) if newest else "?"


def count(code_out):
    code, out = code_out
    return str(len(out.splitlines())) if code == 0 else "?"


def status(run):
    root, rel, base = locate(run)
    lanes = pids(run)
    if not lanes:
        fail("no lanes launched from %s" % run)
    changed = changed_files(run, root)
    unhashed = changed is None
    changed = changed or []
    names = [os.path.basename(path) for path in changed]
    rows, notes, live, resumable = [], [], 0, []
    for name in sorted(lanes):
        pid, sid = lanes[name]
        tree = tree_of(root, run, name)
        log = read_log(os.path.join(run, "log-%s.txt" % name))
        code, result = log["code"], log["result"]
        report = report_line(root, run, rel, name)
        procs = lane_processes(pid, sid, tree)
        why = ["%s changed since launch" % n for n in names if n in ("LANES.md", "lanes.json", "prompt-%s.md" % name)]
        if procs:
            live += 1
            # The wrapper may be gone while claude still runs in its group: show the age of what is left.
            state = ("running %s" % age(procs[0][0])).strip()
            if not any(p == int(pid) for p, _ in procs):
                why.append("its wrapper PID was killed but claude still runs; end it with lanes.py stop")
        else:
            if log["stopped"] and code is None:
                state = "stopped"
                why.append("stopped with lanes.py stop")
            else:
                state = "finished EXIT=%d" % code if code is not None else "finished, no EXIT"
            if code is None and not log["stopped"]:
                why.append("no EXIT line (killed)")
            elif code:
                why.append("EXIT=%d" % code)
            if result is not None and result.get("subtype") == "error_max_budget_usd":
                why.append("budget exhausted")
            elif result is not None and result.get("subtype") not in (None, "success"):
                why.append(str(result.get("subtype")))
            if not report:
                why.append("finished without a report")
            if not report.startswith(FINAL) and sid and not [w for w in why if w.endswith("changed since launch")]:
                resumable.append(name)
        there = os.path.isdir(tree)
        if not there:
            why.append("no worktree at %s" % os.path.relpath(tree, root))
        elif not own_gitdir(tree, root):
            why.append("worktree .git file changed")
            there = False
        if not there and name in resumable:
            resumable.remove(name)
        cells = [(WARN + " " if why else "") + name, state,
                 idle_minutes(os.path.join(run, "log-%s.txt" % name), tree if there else None),
                 one_line(report, 60) or "none",
                 count(git(tree, "rev-list", branch_of(run, name), "^%s" % base)) if there and base else "?",
                 count(git(tree, "status", "--porcelain")) if there else "?",
                 "-" if log["cost"] is None else "$%.2f" % log["cost"],
                 "-" if log["turns"] is None else str(log["turns"]),
                 one_line(log["action"], 60) or "-"]
        rows.append("| " + " | ".join(c.replace("|", "\\|") for c in cells) + " |")
        if why:
            notes.append("%s %s: %s; %s" % (WARN, name, "; ".join(why), quote(result, log["last"], log["action"])))
    print("| Lane | State | Idle for | Report | Commits | Uncommitted | Cost | Turns | Last action |")
    print("|---|---|---|---|---|---|---|---|---|")
    if unhashed:
        notes.append("%s no hashes.txt in %s: changes since launch cannot be checked, and resume refuses" % (WARN, run))
    for line in rows + notes + ["changed since launch: %s" % path for path in changed]:
        print(line)
    print("%d running, %d finished. Resumable: %s" % (live, len(lanes) - live, ", ".join(resumable) or "none"))


def conflicts(run):
    try:
        version = subprocess.run(["git", "--version"], stdout=subprocess.PIPE, universal_newlines=True).stdout
    except OSError:
        version = ""
    m = re.search(r"(\d+)\.(\d+)", version)
    if not m or (int(m.group(1)), int(m.group(2))) < (2, 38):
        print("preview skipped: git merge-tree --write-tree needs git 2.38 or newer (%s)" % (version.strip() or "no git"))
        return
    root, rel, _ = locate(run)
    lanes = pids(run)
    done = [n for n in sorted(lanes) if report_line(root, run, rel, n).startswith("DONE")
            and not running(lanes[n][0], lanes[n][1], tree_of(root, run, n))]
    broken = False
    for i, a in enumerate(done):
        for b in done[i + 1:]:
            # Writes no ref and no working-tree file; the merged tree goes to the object database as loose objects.
            code, out = git(root, "merge-tree", "--write-tree", "--name-only", "--no-messages", branch_of(run, a),
                            branch_of(run, b))
            if code == 1:
                for path in out.splitlines()[1:]:
                    if path.strip():
                        print("%s %s: %s" % (a, b, path))
            elif code != 0:
                print("%s %s: git merge-tree failed (exit %d)" % (a, b, code), file=sys.stderr)
                broken = True
    if broken:
        sys.exit(1)


def own_tree(tree, root):
    """The directory is a worktree of this repository rooted at itself, with the .git file `git worktree add` wrote."""
    # The .git file first: git must not run in a worktree whose .git a lane rewrote.
    if not own_gitdir(tree, root):
        return False
    code, top = git(tree, "rev-parse", "--show-toplevel")
    return code == 0 and os.path.realpath(top.strip()) == os.path.realpath(tree)


def integration_tree(cfg, root, name):
    """Returns .worktrees/<run>/_integrate on integrate/<run>: added at the base commit, or reused when it is this
    repository's worktree on that branch, clean, with no merge in progress, and descends from the base."""
    tree = os.path.join(root, ".worktrees", name, INTEGRATE)
    branch = "integrate/" + name
    if os.path.lexists(tree):
        if not own_tree(tree, root):
            fail("%s is not a worktree of this repository, or its .git file changed; inspect it" % tree)
        if git(tree, "symbolic-ref", "-q", "HEAD")[1].strip() != "refs/heads/" + branch:
            fail("%s is not on branch %s" % (tree, branch))
        if git(tree, "rev-parse", "-q", "--verify", "MERGE_HEAD")[0] == 0:
            fail("%s: a merge is in progress: resolve it as merge.md says and commit, or abort it" % tree)
        code, out = git(tree, "status", "--porcelain")
        if code != 0 or out.strip():
            fail("%s has uncommitted changes" % tree)
        if git(tree, "merge-base", "--is-ancestor", cfg["base"], "HEAD")[0] != 0:
            fail("%s does not descend from the base commit %s" % (tree, cfg["base"]))
        return tree
    if git(root, "rev-parse", "--verify", "-q", "refs/heads/" + branch)[0] == 0:
        fail("branch %s already exists" % branch)
    if git(root, "worktree", "add", "-q", tree, "-b", branch, cfg["base"])[0] != 0:
        fail("git worktree add %s -b %s %s failed" % (tree, branch, cfg["base"]))
    code, head = git(tree, "rev-parse", "HEAD")
    if code != 0 or head.strip() != cfg["base"] or not own_tree(tree, root):
        fail("%s: HEAD is not the base commit %s" % (tree, cfg["base"]))
    return tree


def lane_state(root, run, lane):
    """(tip commit of the lane's branch, None) when its worktree is clean and at that tip; (None, why) otherwise."""
    name = lane["name"]
    tree = tree_of(root, run, name)
    if not os.path.isdir(tree):
        return None, "no worktree at %s" % os.path.relpath(tree, root)
    if not own_tree(tree, root):
        return None, "worktree .git file changed; inspect the worktree by reading files"
    code, out = git(tree, "status", "--porcelain")
    if code != 0 or out.strip():
        return None, "uncommitted changes" if code == 0 else "git status failed"
    code, tip = git(root, "rev-parse", "--verify", "-q", "refs/heads/%s^{commit}" % branch_of(run, name))
    if code != 0:
        return None, "no branch %s" % branch_of(run, name)
    code, head = git(tree, "rev-parse", "HEAD")
    if code != 0 or head.strip() != tip.strip():
        return None, "worktree HEAD is not the tip of %s" % branch_of(run, name)
    return tip.strip(), None


def run_check(run, root, lane):
    """Runs the lane's check without a shell in its worktree, output to <run>/check-<lane>.txt. Returns why it failed,
    or None when it exited 0."""
    name = lane["name"]
    log = os.path.join(run, "check-%s.txt" % name)
    try:
        with open(log, "wb") as out:
            code = subprocess.run(shlex.split(lane["check"]), cwd=tree_of(root, run, name), stdin=subprocess.DEVNULL,
                                  stdout=out, stderr=subprocess.STDOUT, timeout=3600).returncode
    except subprocess.TimeoutExpired:
        return "check ran over an hour; output in %s" % os.path.relpath(log, root)
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        return "check cannot run: %s" % one_line(e, 200)
    return None if code == 0 else "check exited %d; output in %s" % (code, os.path.relpath(log, root))


def touched_by_check(root, rel, cfg, lane, tip):
    """Why the lane may not merge because its diff against the base changes a file its check runs, or None: a token of
    `check` that names a path (or a directory holding changed files), and the run manifest lanes.json."""
    code, out = git(root, "diff", "--name-only", "-z", cfg["base"], tip)
    if code != 0:
        return "cannot read the lane's diff against the base"
    changed = [p for p in out.split("\0") if p]
    try:
        tokens = shlex.split(lane["check"])
    except ValueError as e:
        return "check is not a valid command line: %s" % e
    named = set()
    for token in tokens:
        for part in ([token, token.split("=", 1)[1]] if "=" in token else [token]):
            norm = os.path.normpath(part)
            if part and not os.path.isabs(norm) and norm != "." and not norm.startswith(".."):
                named.add(norm)
    named.add(os.path.normpath(os.path.join(rel, "lanes.json")))
    hits = [p for p in changed if any(p == n or p.startswith(n + "/") for n in named)]
    if hits:
        return "its diff changes %s, a file its check runs" % ", ".join(hits[:5])
    return None


def refusal(run, root, rel, lane, started, changed):
    """Why the lane may not be merged before its check runs, or None."""
    name = lane["name"]
    if name not in started:
        return "never launched: no pids.txt line"
    if running(started[name][0], started[name][1], tree_of(root, run, name)):
        return "still running"
    if changed is None:
        return "no hashes.txt in the run directory: the lanes were not launched from it"
    moved = [os.path.basename(p) for p in changed
             if os.path.basename(p) in ("LANES.md", "lanes.json", "prompt-%s.md" % name)]
    if moved:
        return "%s changed since launch" % ", ".join(moved)
    if report_line(root, run, rel, name) != "DONE":
        return "the report's first line is not DONE"
    if "check" not in lane:
        return "no check in lanes.json (Manual): it stays out of the merge"
    return None


def integrate(run, *names):
    """Merges the named lanes (all of lanes.json when none is named), in that order, into the integration worktree
    .worktrees/<run>/_integrate on branch integrate/<run>. A lane merges only when its process has finished, its
    report's first line is DONE, its worktree is clean at its branch tip, nothing of the run changed since launch and
    its lanes.json `check` exits 0 in its worktree; then `git merge --no-ff` of that tip, in the integration worktree
    only, so the main checkout's branch and index are never touched. Stops at the first conflict, leaving the
    integration worktree mid-merge. Prints the worktree's path and one line per lane; exits 1 unless every lane
    merged."""
    cfg, root, rel = load(run)
    name = run_name(run)
    lanes = {lane["name"]: lane for lane in cfg["lanes"]}
    order = list(names) or [lane["name"] for lane in cfg["lanes"]]
    unknown = [n for n in order if n not in lanes]
    if unknown:
        fail(*["%s: no such lane in lanes.json" % n for n in unknown])
    if len(set(order)) != len(order):
        fail("a lane is named twice")
    tree = integration_tree(cfg, root, name)
    print(tree)
    started, changed = pids(run), changed_files(run, root)
    merged_all = True
    for i, lane_name in enumerate(order):
        lane = lanes[lane_name]
        why = refusal(run, root, rel, lane, started, changed)
        tip = None
        if why is None:
            tip, why = lane_state(root, run, lane)
        if why is None and tip == cfg["base"]:
            why = "no commit past the base"
        if why is None and git(tree, "merge-base", "--is-ancestor", tip, "HEAD")[0] == 0:
            print("merged %s (already)" % lane_name)
            continue
        if why is None:
            why = touched_by_check(root, rel, cfg, lane, tip)
        if why is None:
            why = run_check(run, root, lane)
        if why is None:
            # The check runs the lane's own scripts: what merges must be the commit it checked, in a clean tree.
            after, why = lane_state(root, run, lane)
            if why is None and after != tip:
                why = "the branch moved while its check ran"
        if why is not None:
            print("refused %s: %s" % (lane_name, why))
            merged_all = False
            continue
        code, _ = git(tree, "merge", "--no-ff", "--no-edit", "-m",
                      "Merge lane %s (%s)" % (lane_name, branch_of(run, lane_name)), tip)
        if code != 0:
            _, out = git(tree, "diff", "--name-only", "--diff-filter=U")
            files = ", ".join(out.split())
            print("conflict %s: %s" % (lane_name, files or "git merge failed (exit %d)" % code))
            for rest in order[i + 1:]:
                print("not tried %s" % rest)
            sys.exit(1)
        print("merged %s" % lane_name)
    if not merged_all:
        sys.exit(1)


def main():
    argv = sys.argv[1:]
    commands = {"launch": launch, "status": status, "conflicts": conflicts, "resume": resume, "integrate": integrate,
                "stop": stop, "clean": clean}
    flags = {"launch": "--missing", "clean": "--apply"}
    if not argv or argv[0] not in commands:
        ok = False
    elif argv[0] in ("resume", "stop"):
        ok = len(argv) == 3
    elif argv[0] == "integrate":
        ok = len(argv) >= 2 and all(re.fullmatch(LANE, a) for a in argv[2:])
    else:
        ok = len(argv) == 2 or len(argv) == 3 and argv[2] == flags.get(argv[0])
    if not ok:
        print(USAGE, file=sys.stderr)
        sys.exit(2)
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    run = os.path.realpath(argv[1])
    if not os.path.isdir(run):
        fail("%s: not a directory" % argv[1])
    commands[argv[0]](run, *argv[2:])


if __name__ == "__main__":
    main()
