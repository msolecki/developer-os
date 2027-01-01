"""Starts, watches, stops, resumes and cleans up parallel-lanes lanes from <run-dir>/lanes.json (keys checked in validate())."""
import json
import os
import re
import shlex
import subprocess
import sys
import time

# `python3 -I` leaves the script's own directory off the path; the modules beside this file are imported from it, searched
# last so no file there stands in for a standard module.
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True  # no __pycache__ in the installed plugin
sys.path.append(os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "hooks"))

import _devos  # noqa: E402
from lanes_rules import DENY, LANE, number, validate  # noqa: E402

USAGE = ("usage: lanes.py launch <run-dir> [--missing] | status|conflicts <run-dir> | integrate <run-dir> [<lane> ...]"
         " | resume <run-dir> <lane> [--unblocked] | stop <run-dir> <lane> | clean <run-dir> [--apply]"
         " | programs <repository>")
# A headless lane cannot answer: an output style with approval gates (tdd-enforcer) would stop it with no report.
LANE_SETTINGS = '{"outputStyle":"default"}'
# POSIX signal numbers, the same on macOS and Linux (the `signal` module is outside the D2 import allowlist).
SIGTERM, SIGKILL = 15, 9
# No `git diff`: its `--output=<file>` writes anywhere, such as the main checkout's .git/config or a shell rc file.
# No bare Read, Edit or Write: such a rule approves any path, the run directory included; acceptEdits covers the worktree.
TOOLS = ["Glob", "Grep", "Bash(git status:*)", "Bash(git add:*)", "Bash(git commit:*)"]
# Never dropped: a lane-written .git, nested too, names a config whose core.fsmonitor or filters git would run.
GIT_DENY = [".git", ".git/**", "**/.git", "**/.git/**"]
# No lane-chosen config may run a command when this script itself calls git; nor may a bare repository a project carries.
# A clean filter the config names still runs on `git status` (SECURITY.md).
GIT_SAFE = ("-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-c", "safe.bareRepository=explicit",
            "-c", "log.showSignature=false")
# The run directory's name becomes a path segment and a branch segment: no dot, so no `..` and no `.lock`.
RUN = r"[A-Za-z0-9][A-Za-z0-9_-]*"
# Not a lane name (those start with [a-z0-9]), so it never collides with a lane's worktree.
INTEGRATE = "_integrate"
# The scratch worktree the base's pre-commit hook runs in at Integrate; like INTEGRATE, never a lane's name.
HOOK_TREE = "_hook"
# Files a pre-commit hook reads from the tree it runs in (one path component each): a lane that changed one would
# run its own rules, so its diff is refused when the project has a hook.
# Case-insensitive: APFS reads `.GITLEAKSIGNORE` as `.gitleaksignore`. `.gitattributes` decides what `git diff` shows.
HOOK_CONFIG = re.compile(r"\.pre-commit-config\.ya?ml|\.?lefthook(-local)?\.(ya?ml|json|toml)|\.lintstagedrc.*"
                         r"|lint-staged\.config\..*|\.gitleaks\.toml|\.gitleaksignore|\.secrets\.baseline|\.husky|\.githooks"
                         r"|\.gitattributes|\.talismanrc|\.gitguardian\.ya?ml|\.secretlintrc.*|husky\.config\..*|\.huskyrc.*"
                         r"|\.overcommit\.ya?ml|\.lefthook|node_modules"
                         # package-manager settings that decide what `npm run` / `yarn` / `bun` execute (script-shell, node-options)
                         r"|\.npmrc|\.yarnrc.*|\.yarn|\.pnpmfile\.(c|m)?js|bunfig\.toml|\.secretlintignore"
                         # scanner allowlists read from the tree: git-secrets, semgrep, bandit
                         r"|\.gitallowed|\.semgrepignore|\.bandit", re.I)
# The hook managers' own files, whose text names the commands the hook runs (a subset of HOOK_CONFIG: package-manager
# settings and scanner data name no command, and a committed `.yarn/plugins` bundle would name every file).
HOOK_MANAGER = re.compile(r"\.pre-commit-config\.ya?ml|\.?lefthook(-local)?\.(ya?ml|json|toml)|\.lintstagedrc.*"
                          r"|lint-staged\.config\..*|\.husky|\.githooks|husky\.config\..*|\.huskyrc.*|\.overcommit\.ya?ml"
                          r"|\.lefthook", re.I)
HOOK_TIMEOUT = 3600
CHECK_TIMEOUT = 3600
# In the run directory: the process group of the check or hook integrate is running now.
CHILD_RECORD = "child.txt"
# In the run directory: the integration branch this run created and its tip.
BRANCH_RECORD = "integration.txt"
PS_TIMEOUT = 10
# Variables that would point the hook's git at another repository or index than its scratch worktree.
HOOK_ENV_DROP = {"GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_PREFIX", "GIT_OBJECT_DIRECTORY",
                 "GIT_NAMESPACE"}
SESSION = r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
FINAL = ("DONE", "REVIEW", "BLOCKED")
START = 'p=${1}; shift; claude -p "$@" < "$p"; echo "EXIT=$?"'
CONTINUE = 'm=${1}; shift; echo "$m" | claude -p "$@"; echo "EXIT=$?"'
CONTINUE_TEXT = "Continue the task; your final report is not written yet."
UNBLOCKED_TEXT = ("The user has dealt with what you reported: the block was lifted. Your old report is now %s and no longer "
                  "counts. Continue the task and write a new report to %s.")
WARN = "⚠"
# Seconds a git call may take: a read answers fast, but `worktree add` or `merge` on a large repository does not, and a
# kill half-way leaves a half-made worktree or merge.
READ_TIMEOUT = 60
WRITE_TIMEOUT = 900
WRITING_GIT = {"worktree", "merge", "checkout", "clean", "reset", "read-tree", "branch", "update-ref"}


def fail(*lines):
    for line in lines:
        print(line, file=sys.stderr)
    sys.exit(1)


def no_fetch_env():
    """In a partial clone git fetches a missing object through a remote or ssh command the repository's config names; an
    empty GIT_ALLOW_PROTOCOL also covers a git without GIT_NO_LAZY_FETCH."""
    return dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="")


def git(cwd, *args, stdin_text=None):
    """Returns (exit code, stdout); (-1, "") when git cannot run there or timed out (then stderr names the operation).
    stdout is git's bytes as text: a carriage return stays one, and a byte outside UTF-8 is a surrogate escape."""
    limit = WRITE_TIMEOUT if args[:1] and args[0] in WRITING_GIT else READ_TIMEOUT
    try:
        p = subprocess.run(("git",) + GIT_SAFE + ("-C", cwd) + args, stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL, timeout=limit, env=no_fetch_env(),
                           input=None if stdin_text is None else stdin_text.encode("utf-8", "surrogateescape"))
    except subprocess.TimeoutExpired:
        print("git %s timed out after %d s in %s and was killed; inspect that path before running this again"
              % (" ".join(args[:2]), limit, cwd), file=sys.stderr)
        return -1, ""
    except (OSError, subprocess.SubprocessError):
        return -1, ""
    return p.returncode, p.stdout.decode("utf-8", "surrogateescape")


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


def load(run, screen=True):
    """Returns the validated lanes.json, its real root and the run directory's path relative to that root. screen=False:
    for a run already launched, whose lanes.json resume and integrate refuse to use once it has changed."""
    try:
        with open(os.path.join(run, "lanes.json"), encoding="utf-8") as f:
            cfg = json.load(f)
    except (OSError, ValueError) as e:
        fail("lanes.json: cannot read: %s" % e)
    errors = validate(cfg, screen)
    if errors:
        fail(*errors)
    root = checkout_root(run, cfg["root"])
    return cfg, root, os.path.relpath(run, root)


def checkout_root(run, named=None):
    """The checkout that holds the run directory: the nearest directory at or above it with a .git entry, read from the
    filesystem, so no git runs before the root is known. `named`, the root lanes.json gives, must be that directory (same
    device and inode): lanes.json is repository text, and git run elsewhere could read a config that names a program."""
    top = os.path.realpath(run)
    while not os.path.lexists(os.path.join(top, ".git")):
        parent = os.path.dirname(top)
        if parent == top:
            fail("%s: not inside a git repository" % run)
        top = parent
    if named is not None and not (os.path.isabs(named) and os.path.isdir(named) and os.path.samefile(named, top)):
        fail("lanes.json: root %s is not %s, the checkout that holds the run directory" % (one_line(named, 200), top))
    return top


def require_own_run(named, run):
    """Stops at a run directory that may have come with the repository: tracked, reached through a symlink or holding one,
    as _devos.foreign() reads it. named: the path as the user gave it, so the links on it are still there to see."""
    root = checkout_root(run)
    at = os.path.abspath(named)
    rel = os.path.relpath(run, root)
    typed = at   # the checkout the typed path names, links not followed
    while typed != os.path.dirname(typed) and not os.path.lexists(os.path.join(typed, ".git")):
        typed = os.path.dirname(typed)
    if os.path.lexists(os.path.join(typed, ".git")) and not os.path.samefile(typed, root):
        fail("%s is refused: it is reached through a symlink into another checkout, so the link may have come with the"
             " repository; nothing was done with it; if you made the link, name the run by its real path: %s"
             % (one_line(at, 200), one_line(run, 200)))
    if os.path.realpath(at) == run:
        parent = os.path.dirname(at)
        while parent != os.path.dirname(parent):
            # The outermost match: a link inside the checkout that points back to it stays part of the path below.
            if os.path.isdir(parent) and os.path.samefile(parent, root):
                rel = os.path.relpath(at, parent)
            parent = os.path.dirname(parent)
    why = _devos.foreign(root, rel, git=lambda _flag, top, *args: git(top, *args))
    if not why:
        why = next(("%s in it is a symlink" % one_line(name, 200) for name in sorted(os.listdir(run))
                    if os.path.islink(os.path.join(run, name))), "")
    if why:
        fail("%s is refused: %s, so the run may have come with the repository; nothing was done with it" % (rel, why))


def locate(run):
    """For the read-only subcommands: (root, run dir relative to it, base commit or None), also without lanes.json."""
    named = base = None
    try:
        with open(os.path.join(run, "lanes.json"), encoding="utf-8") as f:
            cfg = json.load(f)
        if isinstance(cfg.get("root"), str):
            named = cfg["root"]
        if isinstance(cfg.get("base"), str) and re.fullmatch(r"[0-9a-f]{7,64}", cfg["base"]):
            base = cfg["base"]
    except (OSError, ValueError, AttributeError):
        pass  # no lanes.json or a malformed one: the root is the checkout above the run directory
    root = checkout_root(run, named)
    return root, os.path.relpath(run, root), base


def lane_args(cfg, lane):
    tools = TOOLS + ["Bash(%s:*)" % lane["fast_check"].strip()] + lane.get("allow", [])
    drop = lane.get("drop_deny", [])
    paths = [p for p in cfg["manifests"] + DENY if p not in drop] + GIT_DENY
    deny = [rule % p for p in paths for rule in ("Edit(%s)", "Write(%s)")]
    # `claude -p` shows no trust dialog: a third-party repository's settings hooks and .mcp.json servers would just start.
    foreign = [] if cfg.get("trusted") is True else ["--setting-sources", "user", "--strict-mcp-config"]
    args = (["--model", lane["model"]] if "model" in lane else []) + foreign + [
        "--max-turns", str(int(cfg["max_turns"])), "--max-budget-usd", str(lane["budget_usd"]),
        # stream-json writes one event per line as the lane works, so status can show its last action.
        "--output-format", "stream-json", "--verbose", "--settings", LANE_SETTINGS,
        "--permission-mode", "acceptEdits", "--allowedTools"] + tools
    return args + (["--disallowedTools"] + deny if deny else [])


def lane_env(trusted):
    """The lane's environment with core.hooksPath forced to /dev/null and core.fsmonitor to false: its allowed `git commit`
    and `git status` run no hook or monitor a config names. The lane still runs the project's fast check itself; only
    git's hooks and monitor are off, and in a repository that is not trusted the fetch of a missing object."""
    env = dict(os.environ) if trusted else no_fetch_env()
    try:
        n = max(int(env.get("GIT_CONFIG_COUNT", "0")), 0)
    except ValueError:
        n = 0  # a malformed count is git's error to report; ours starts a fresh list
    forced = (("core.hooksPath", "/dev/null"), ("core.fsmonitor", "false"))
    env["GIT_CONFIG_COUNT"] = str(n + len(forced))
    for i, (key, value) in enumerate(forced, n):
        env["GIT_CONFIG_KEY_%d" % i] = key
        env["GIT_CONFIG_VALUE_%d" % i] = value
    return env


def open_private(path, mode, **kwargs):
    """open() for a file that holds a lane's, a check's or a hook's output: mode 0600, also when it already exists, and
    never through a symlink. The umask stays as it is: it would change the modes of the files a lane commits."""
    def opener(name, flags):
        fd = os.open(name, flags | os.O_NOFOLLOW, 0o600)
        os.fchmod(fd, 0o600)
        return fd
    return open(path, mode, opener=opener, **kwargs)


def spawn(script, args, cwd, log, mode, trusted):
    """Starts the lane as the leader of a new session (setsid), so the end of the caller's turn does not kill it."""
    with open_private(log, mode) as out:
        p = subprocess.Popen(["sh", "-c", script, "lane"] + args, cwd=cwd, stdin=subprocess.DEVNULL, stdout=out,
                             stderr=subprocess.STDOUT, start_new_session=True, env=lane_env(trusted))
    return p.pid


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
    paths = [path for _, path in pairs]
    # One git for all of them; git stops at the first file it cannot read, so then each file is asked on its own.
    code, out = git(root, "hash-object", "--no-filters", "--stdin-paths",
                    stdin_text="".join(p + "\n" for p in paths)) if paths else (0, "")
    hashes = out.splitlines()
    if code != 0 or len(hashes) != len(paths):
        hashes = [git(root, "hash-object", "--no-filters", path)[1].strip() for path in paths]
    return [path for (digest, path), got in zip(pairs, hashes) if got.strip() != digest]


def lane_changed(changed, name):
    """The files of `changed` that bear on one lane: the run's LANES.md and lanes.json and that lane's own prompt."""
    return [p for p in changed if os.path.basename(p) in ("LANES.md", "lanes.json", "prompt-%s.md" % name)]


def pids(run):
    """Returns {lane: (pid, session id or "")} from the last pids.txt line of each lane, in first-seen order."""
    last = {}
    try:
        with open(os.path.join(run, "pids.txt"), encoding="utf-8") as f:
            for line in f:
                parts = line.split()
                # A lane can write this file, so only a lane name, a PID and a UUID count.
                if len(parts) in (2, 3) and re.fullmatch(LANE, parts[0]) and re.fullmatch(r"[0-9]+", parts[1]) and not line[:1].isspace() \
                        and (len(parts) == 2 or re.fullmatch(SESSION, parts[2])):
                    last[parts[0]] = (parts[1], parts[2] if len(parts) > 2 else "")
    except OSError:
        pass  # no pids.txt yet: no lane has started
    return last


COMMON_DIRS = {}


def common_dir(root):
    """The shared git directory, also when root is a linked worktree; None when git cannot tell. Asked once per root."""
    if root in COMMON_DIRS:
        return COMMON_DIRS[root]
    code, out = git(root, "rev-parse", "--git-common-dir")
    if code != 0 or not out.strip():
        return None
    COMMON_DIRS[root] = os.path.realpath(os.path.join(root, out.strip()))
    return COMMON_DIRS[root]


def own_gitdir(tree, root):
    """The .git file still points into <common dir>/worktrees (absolute or relative); else git must not run there."""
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


# Without `ps` (srt denies its exec) the kernel is asked (D41); macOS LP64 kinfo_proc: start timeval 0, pid 40, pgid 564.
KP_PID, KP_PGID = 40, 564
CTL_KERN, KERN_ARGMAX, KERN_PROC, KERN_PROC_ALL, KERN_PROC_PID, KERN_PROCARGS2 = 1, 8, 14, 0, 1, 49
KERN_BOOTTIME = 21
PROC_PIDVNODEPATHINFO, VNODE_INFO_SIZE, MAXPATHLEN = 9, 152, 1024


def int32(raw, at):
    return int.from_bytes(raw[at:at + 4], sys.byteorder, signed=True)


def sysctl(mib, size=None):
    """macOS sysctl's answer for mib; the default size leaves room for a table that grows. None off macOS or on failure."""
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
    """[(pid, pgid)] from the kernel; None when it lists this process outside its own group (an unknown layout)."""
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
    """A process's arguments as `ps -o command` prints them, never its environment; None when gone or another user's."""
    try:
        with open("/proc/%d/cmdline" % pid, "rb") as f:
            raw = f.read()
        return raw.rstrip(b"\0").replace(b"\0", b" ").decode("utf-8", "replace") or None
    except OSError:
        pass  # no /proc (macOS) or the process is gone: ask sysctl next
    argmax = sysctl([CTL_KERN, KERN_ARGMAX], 4)
    raw = sysctl([CTL_KERN, KERN_PROCARGS2, pid], int32(argmax, 0)) if argmax and len(argmax) == 4 else None
    return procargs(raw) if raw else None


def procargs(raw):
    """The arguments of a KERN_PROCARGS2 answer; None when their end is uncertain, so the environment is never read."""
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


def process_table():
    """([(pid, pgid, command)], from_ps): `ps` lists the commands; else the kernel lists none (command None, read per
    process by lane_processes). None when neither can list. One listing costs ~0.2 s: a command takes it once."""
    try:
        p = subprocess.run(["ps", "-ww", "-A", "-o", "pid=", "-o", "pgid=", "-o", "command="], stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL, universal_newlines=True, timeout=PS_TIMEOUT)
        rows = []
        for line in p.stdout.splitlines():
            parts = line.split(None, 2)
            if len(parts) == 3 and parts[0].isdigit() and parts[1].isdigit():
                rows.append((int(parts[0]), int(parts[1]), parts[2]))
        if rows:
            return rows, True
    except (OSError, subprocess.SubprocessError):
        pass  # `ps` cannot start (a sandbox) or hangs: the kernel lists the processes below
    listed = kernel_processes()
    if listed is None:
        return None
    return [(p, g, None) for p, g in listed], False


def process_table_or_fail():
    table = process_table()
    if table is None:
        fail("cannot list processes: `ps` cannot be started and the kernel's process table cannot be read; "
             "run lanes.py outside the sandbox, or where `ps` may run, to tell whether a lane is running")
    return table


def processes(target):
    """[(pid, pgid, command)]: `ps`, else the kernel (commands for target only); None when neither can list."""
    table = process_table()
    if table is None:
        return None
    rows, from_ps = table
    return rows if from_ps else [(p, g, kernel_command(p) if target in (p, g) else None) for p, g, _ in rows]


def read_proc(path):
    """The bytes of a /proc file, or None."""
    try:
        with open(path, "rb") as f:
            return f.read()
    except OSError:
        return None


def proc_ticks(pid):
    """Field 22 of /proc/<pid>/stat, the start in clock ticks since boot, which no clock step moves; None without it."""
    try:
        return int(read_proc("/proc/%d/stat" % pid).rsplit(b")", 1)[1].split()[19])
    except (AttributeError, IndexError, ValueError):
        return None  # no /proc (macOS) or the process is gone


def sysctl_start(pid):
    """The start time macOS recorded for a process, in seconds since the epoch; None when it is gone."""
    raw = sysctl([CTL_KERN, KERN_PROC, KERN_PROC_PID, pid], 4096)
    if not raw or len(raw) < KP_PGID + 4 or int32(raw, KP_PID) != pid:
        return None
    return int.from_bytes(raw[:8], sys.byteorder, signed=True) + int32(raw, 8) / 1e6


def kernel_start(pid):
    """When a process started, in seconds since the epoch, to show its age; None when it is gone."""
    ticks = proc_ticks(pid)
    if ticks is not None:
        try:
            uptime = float(read_proc("/proc/uptime").split()[0])
            return time.time() - uptime + ticks / os.sysconf("SC_CLK_TCK")
        except (AttributeError, IndexError, ValueError):
            pass  # no uptime to read
    return sysctl_start(pid)


def process_identity(pid):
    """What a lock and child.txt record of a process, the same after a clock step: `<boot id>:<start ticks>` with /proc,
    else macOS's recorded start time. None when it cannot be told."""
    ticks = proc_ticks(pid)
    if ticks is None:
        start = sysctl_start(pid)
        return None if start is None else "%f" % start
    boot = (read_proc("/proc/sys/kernel/random/boot_id") or b"").decode("ascii", "replace").strip()
    return "%s:%d" % (boot, ticks) if boot else None


def same_process(pid, recorded):
    """Whether the live PID is the process `recorded` names; None when there is nothing to compare: no record, no process,
    or a start time an older version wrote on Linux, which it took from the clock."""
    now = process_identity(pid)
    if now is None or recorded in ("", "0"):
        return None
    if ":" in now:
        return recorded == now if ":" in recorded else None
    try:
        started = float(recorded)
    except ValueError:
        return None
    return abs(started - float(now)) < 2 if started > 0 else None


def age(pid):
    """How long a process has run, as `ps -o etime` prints it ([[dd-]hh:]mm:ss); "" when it is gone."""
    try:
        out = subprocess.run(["ps", "-o", "etime=", "-p", str(pid)], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                             universal_newlines=True, timeout=PS_TIMEOUT).stdout.strip()
        if out:
            return out
    except (OSError, subprocess.SubprocessError):
        pass  # `ps` cannot start (a sandbox) or hangs: the kernel gives the start time below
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
    except OSError:
        pass  # no /proc (macOS) or the process is gone: proc_pidinfo, then lsof, next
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


def lane_processes(pid, sid="", tree=None, table=None):
    """The lane's live (pid, pgid): `claude -p` with its session id, else (native `claude`) a group member in the worktree.
    table: a process_table() taken earlier, so one command lists the processes once for all its lanes."""
    try:
        pid = int(pid)
    except ValueError:
        return []
    rows, from_ps = table or process_table_or_fail()
    found, group = [], []
    for p, g, command in rows:
        if not from_ps and pid in (p, g):
            command = kernel_command(p)
        if pid in (p, g) and command and "claude -p" in command and (not sid or sid in command):
            found.append((p, g))
        elif g == pid and p != pid:
            group.append((p, pid))
    if found or not tree or pid <= 1:
        return found
    where = os.path.realpath(tree)
    return next(([member] for member in group if cwd_of(member[0]) == where), [])


def running(pid, sid="", tree=None, table=None):
    return bool(lane_processes(pid, sid, tree, table))


def report_line(root, run, rel, lane):
    try:
        with open(os.path.join(tree_of(root, run, lane), rel, "REPORT-%s.md" % lane), encoding="utf-8",
                  errors="replace") as f:
            return f.readline().strip()
    except OSError:
        return ""


def report_status(line):
    """The one reading of a report's first line: DONE, REVIEW or BLOCKED when the line is exactly one of them, else None."""
    return line if line in FINAL else None


def report_hint(line):
    """A warning for a first line that nearly is a final status (`DONE (with notes)`, `done`), which counts as none."""
    words = re.findall(r"[A-Za-z]+", line)
    if line and report_status(line) is None and words and words[0].upper() in FINAL:
        return "the report's first line is not exactly %s: %s" % (words[0].upper(), one_line(line, 60))
    return None


def near_final(line):
    """BLOCKED or REVIEW when the line starts with that word (`BLOCKED: need a decision` is no "no report"), else None."""
    words = re.findall(r"[A-Za-z]+", line)[:1]
    return words[0] if words in (["BLOCKED"], ["REVIEW"]) else None


def resume_state(line, sid, changed, name):
    """The one answer of status, resume and clean to "can this lane be resumed", from its report's first line, session id
    and changed_files(): "done" (never), "no" (resume refuses), "unblock" (only with --unblocked) or "resumable"."""
    if report_status(line) == "DONE":
        return "done"
    if not sid or changed is None or lane_changed(changed, name):
        return "no"
    return "unblock" if report_status(line) or near_final(line) else "resumable"


def one_line(text, limit):
    # Lane output is data: a terminal escape sequence in it must not reach the user's terminal.
    text = re.sub(r"\x1b\[[0-9;?]*[ -/]*[@-~]|[\x00-\x1f\x7f-\x9f]", " ", str(text))
    text = " ".join(text.split())
    return text if len(text) <= limit else text[:limit - 1] + "…"


# Config keys that start nothing and allow nothing, as git prints them (section and last part in lower case), matched
# whole; every other key is named, so one a later git adds is named too.
QUIET_KEYS = re.compile(r"core\.(repositoryformatversion|filemode|logallrefupdates|ignorecase|precomposeunicode|symlinks"
                        r"|autocrlf|eol)|extensions\.(objectformat|refstorage|worktreeconfig)"
                        r"|branch\..*\.(merge|rebase|description)"
                        r"|submodule\..*\.active|user\.(name|email)|lfs\.repositoryformatversion", re.S)
QUIET_REMOTE_KEYS = ("fetch", "tagopt", "prune", "promisor", "partialclonefilter")
# git hands a remote's name to `git fetch` as an argument, so one that starts with `-` is an option there.
REMOTE_NAME = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_./-]*")
# A network url by git's own reading: not a transport helper (`ext::`), a local path or anything ssh could take as an option.
NETWORK_URL = re.compile(r"(https|ssh|git)://([A-Za-z0-9_][^/@\s]*@)?[A-Za-z0-9\[][^\x00-\x1f\x7f]*"
                         r"|([A-Za-z0-9_][A-Za-z0-9_.+-]*@)?([A-Za-z0-9][A-Za-z0-9_.-]*|\[[^\]/\s]+\]):(?![:-]|//)[^\x00-\x1f\x7f]+")
SWITCH_OFF = ("false", "no", "off", "0", "")
SWITCH = SWITCH_OFF + ("true", "yes", "on", "1", None)


def known_remote(name, keys):
    """Whether name is a plain remote name with a url of its own. git takes a name with no url as a url or a path itself,
    and a push to a path runs the hooks of the repository there."""
    return REMOTE_NAME.fullmatch(name) is not None and "remote.%s.url" % name in keys


def quiet(key, value, keys):
    """Whether a config entry starts nothing and allows nothing. value: None for a key written without one, which git
    reads as true; keys: every key of the config."""
    if QUIET_KEYS.fullmatch(key):
        return True
    remote = re.fullmatch(r"remote\.(.*)\.([^.]*)", key, re.S)
    if remote and not known_remote(remote.group(1), keys):
        return False
    if remote and remote.group(2) in QUIET_REMOTE_KEYS:
        return True
    low = value and value.lower()
    if key == "core.bare":
        return low in SWITCH_OFF
    if key in ("core.fsmonitor", "core.untrackedcache"):
        return low in SWITCH
    if value is None:
        return False
    if key == "extensions.partialclone":
        return known_remote(value, keys)
    if re.fullmatch(r"branch\..*\.remote", key, re.S):
        return value == "." or known_remote(value, keys) or NETWORK_URL.fullmatch(value) is not None
    holds_url = remote.group(2) in ("url", "pushurl") if remote else re.fullmatch(r"submodule\..*\.url", key, re.S)
    return bool(holds_url) and NETWORK_URL.fullmatch(value) is not None


def shown_entry(key, value):
    """`key = value` on one line, without the login of an http url or the value of an http header, which hold tokens."""
    login = re.compile(r"^(url\.)?(https?://)[^/@\s]*@")
    if re.fullmatch(r"http\.(.*\.)?extraheader", key, re.S):
        value = "***"
    return "%s = %s" % (one_line(login.sub(r"\1\2***@", key), 200), one_line(login.sub(r"\1\2***@", value or ""), 2000))


def is_git_dir(path):
    """Whether path has what git asks of a git directory: a HEAD, and its objects and refs or the way to them."""
    def has(name):
        return os.path.lexists(os.path.join(path, name))
    return has("HEAD") and (has("commondir") or has("objects") and has("refs"))


def own_config(root, at):
    """[(key, value or None)] of the repository's local and worktree config."""
    code, out = git(root, *at, "config", "--list", "--show-scope", "-z")
    parts = out.split("\0")
    entries = [entry for scope, entry in zip(parts[::2], parts[1::2]) if scope in ("local", "worktree")]
    if code != 0:  # git before 2.26 has no --show-scope
        code, out = git(root, *at, "config", "--local", "--list", "-z")
        if code == 0 and "extensions.worktreeconfig" in out.lower():
            code, more = git(root, *at, "config", "--worktree", "--list", "-z")
            out += more
        entries = [entry for entry in out.split("\0") if entry]
    if code != 0:
        fail("cannot read the git config of %s" % one_line(root, 1000))
    return [(key, value if sep else None) for key, sep, value in (entry.partition("\n") for entry in entries)]


def hook_files(common):
    """The files of the hooks directory that git would run: executable, and no `.sample`."""
    top = os.path.join(common, "hooks")
    try:
        names = sorted(os.listdir(top))
    except (FileNotFoundError, NotADirectoryError):
        return []
    except OSError as e:
        fail("cannot read %s: %s" % (one_line(top, 1000), e.strerror))
    paths = [os.path.join(top, name) for name in names if not name.endswith(".sample")]
    return [p for p in paths if os.path.isfile(p) and os.access(p, os.X_OK)]


def module_dirs(common):
    """The git directories below modules/, where submodules keep theirs, and each link there, which is not followed."""
    def stop(e):
        fail("cannot read %s: %s" % (one_line(e.filename, 1000), e.strerror))
    top = os.path.join(common, "modules")
    if not os.path.isdir(top):
        return []
    return sorted(p for where, dirs, _ in os.walk(top, onerror=stop) for p in (os.path.join(where, d) for d in dirs)
                  if os.path.islink(p) or is_git_dir(p))


def programs(path):
    """Names what git could start from the repository itself: every key of its own config (local and worktree scope) that
    is not known to start nothing, every hook file and every nested repository; exit 1 when there is one: in a repository
    that is not trusted the skill stops there for a yes. path may be a git directory below .git/modules, which has a
    config of its own. Reading the config and the index starts nothing."""
    inner = not os.path.lexists(os.path.join(path, ".git")) and is_git_dir(path)
    root = path if inner else checkout_root(path)
    # --work-tree: a core.worktree that names no directory would stop git before it lists the config.
    at = ("--git-dir=.", "--work-tree=.") if inner else ("--work-tree=.",)
    entries = own_config(root, at)
    keys = {key for key, _ in entries}
    found = [shown_entry(key, value) for key, value in entries if not quiet(key, value, keys)]
    if "remote.origin.url" not in keys:  # git falls back to the name `origin`, and then to a path of that name
        found += ["remote without a url: origin, read as the path %s" % name for name in ("origin", "origin.git")
                  if os.path.lexists(os.path.join(root, name))]
    code, out = git(root, *at, "rev-parse", "--git-common-dir")
    if code != 0 or not out.endswith("\n"):
        fail("cannot find the git directory of %s" % one_line(root, 1000))
    common = os.path.realpath(os.path.join(root, out[:-1]))
    found += ["hook file: %s" % one_line(os.path.relpath(p, root), 2000) for p in hook_files(common)]
    # `git status` here runs git in each gitlink directory that has a .git, and that repository's config is not read above.
    code, out = git(root, *at, "ls-files", "-s", "-z")
    if code != 0:
        fail("cannot read the git index of %s" % one_line(root, 1000))
    links = {entry.partition("\t")[2] for entry in out.split("\0") if entry.startswith("160000 ")}
    nested = [p for p in sorted(links) if os.path.lexists(os.path.join(root, p, ".git"))]
    nested += [os.path.relpath(p, root) for p in module_dirs(common)]
    found += ["nested repository: %s" % one_line(p, 2000) for p in nested]
    print("\n".join(found) or "none")
    if found:
        sys.exit(1)


def launch(run, flag=""):
    """Starts every lane; with --missing, after a launch that stopped part-way, only the lanes pids.txt does not name."""
    missing = flag == "--missing"
    started_before = pids(run)
    if not missing and os.path.exists(os.path.join(run, "pids.txt")) and not started_before:
        fail("pids.txt in %s names no lane: inspect it, then remove it and launch again" % run)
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
            fail(*["changed since launch: %s" % one_line(path, 200) for path in changed])
    todo = [lane for lane in cfg["lanes"] if lane["name"] not in started_before]
    if not todo:
        fail("every lane of %s has started; check them with status" % run)
    problems = []
    for lane in todo:
        name = lane["name"]
        if not os.path.isfile(os.path.join(run, "prompt-%s.md" % name)):
            problems.append("%s: no prompt-%s.md in the run directory" % (name, name))
        problems += ["%s: check names %s, which the lane owns: integrate would refuse its work there; name a script or "
                     "test of the base that the lane does not own" % (name, one_line(p, 200)) for p in owned_by_lane(lane)]
        tree = tree_of(root, run, name)
        # A plain directory answers rev-parse with the checkout's HEAD, so the lane would commit on the user's branch.
        if not own_tree(tree, root):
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
        code, out = git(root, "hash-object", "--no-filters", path)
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
        # An earlier run's integration branch in this directory is not this run's.
        unlink_if_there(os.path.join(run, BRANCH_RECORD))
    started = sorted(started_before)
    for (name, sid, _), argv in zip(plans, argvs):
        try:
            pid = spawn(START, argv, tree_of(root, run, name), os.path.join(run, "log-%s.txt" % name), "wb",
                        cfg.get("trusted") is True)
        except (OSError, ValueError) as e:
            fail("%s: cannot start: %s" % (name, e),
                 "started before it: %s; check them with status, and once the cause is fixed start the rest with "
                 "launch --missing" % (", ".join(started) or "none"))
        started.append(name)
        with open(os.path.join(run, "pids.txt"), "a", encoding="utf-8") as f:
            f.write("%s %d %s\n" % (name, pid, sid))
        print("%s %d %s" % (name, pid, sid))


def resume(run, name, flag=""):
    """Continues a cut-off lane. A BLOCKED or REVIEW lane goes on only with --unblocked, which the skill passes after the
    user's yes; a DONE lane is final."""
    cfg, root, rel = load(run, screen=False)
    changed = changed_files(run, root)
    if changed is None:
        fail("no hashes.txt in %s: the lanes were not launched from it" % run)
    lane = next((x for x in cfg["lanes"] if x["name"] == name), None)
    if lane is None:
        fail("%s: no such lane in lanes.json" % name)
    if lane_changed(changed, name):
        fail(*["changed since launch: %s" % one_line(path, 200) for path in lane_changed(changed, name)])
    pid, sid = pids(run).get(name, ("", ""))
    if not sid:
        fail("%s: no session id in pids.txt" % name)
    tree = tree_of(root, run, name)
    if running(pid, sid, tree):
        fail("%s is still running" % name)
    line = report_line(root, run, rel, name)
    state = resume_state(line, sid, changed, name)
    if state == "done":
        fail("%s has a final report" % name)
    if state == "unblock" and flag != "--unblocked":
        fail("%s has a %s report: resume it with --unblocked once the user has unblocked it"
             % (name, report_status(line) or near_final(line)))
    if not os.path.isdir(tree):
        fail("%s: no worktree at %s" % (name, tree))
    if not own_gitdir(tree, root):
        fail("%s: worktree .git file changed; do not resume it, inspect the worktree" % name)
    text = CONTINUE_TEXT
    if state == "unblock":
        # Set aside, not deleted: it holds what the lane asked for. Left in place, status would show the old block again.
        reports = os.path.join(tree, rel)
        report, n = "REPORT-%s.md" % name, 1
        while os.path.lexists(os.path.join(reports, "REPORT-%s.unblocked-%d.md" % (name, n))):
            n += 1
        old = "REPORT-%s.unblocked-%d.md" % (name, n)
        try:
            os.rename(os.path.join(reports, report), os.path.join(reports, old))
        except OSError as e:
            fail("%s: cannot set its old report aside: %s" % (name, e))
        text = UNBLOCKED_TEXT % (old, report)
    log = os.path.join(run, "log-%s.txt" % name)
    with open_private(log, "a", encoding="utf-8") as f:
        f.write("--- resumed %s\n" % time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()))
    pid = spawn(CONTINUE, [text, "--resume", sid] + lane_args(cfg, lane), tree, log, "ab",
                cfg.get("trusted") is True)
    with open(os.path.join(run, "pids.txt"), "a", encoding="utf-8") as f:
        f.write("%s %d %s\n" % (name, pid, sid))
    print("%s %d %s" % (name, pid, sid))


def signal_lane(pid, procs, sig):
    """Signals the group the recorded PID leads when one of the lane's processes is in it, else each lane process."""
    if any(pgid == pid for _, pgid in procs):
        try:
            os.killpg(pid, sig)
        except OSError:
            pass  # the group already ended between the listing and the signal
    for p, pgid in procs:
        if pgid != pid:
            try:
                os.kill(p, sig)
            except OSError:
                pass  # the process already ended between the listing and the signal


def alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except OSError:
        pass  # EPERM: the process exists, it is another user's
    return True


def unlink_if_there(path):
    try:
        os.unlink(path)
    except FileNotFoundError:
        pass  # already removed: a lock the winner cleared, or no earlier record


def lock_files(run):
    """[(path, number, owner PID or 0, owner's identity or "")] of the run directory's lock.<N> files."""
    found = []
    for name in os.listdir(run):
        m = re.fullmatch(r"lock\.([0-9]+)", name)
        if m:
            try:
                with open(os.path.join(run, name), encoding="utf-8") as f:
                    words = f.read(128).split()
                owner, recorded = int(words[0]), words[1] if len(words) > 1 else ""
            except (OSError, ValueError, IndexError):
                owner, recorded = 0, ""
            found.append((os.path.join(run, name), int(m.group(1)), owner, recorded))
    return found


def holds_lock(path, owner, recorded):
    """Whether the lock's owner still runs: a live PID with the recorded identity, not a later process that reuses the
    PID. With no identity to compare, a live PID counts, unless the lock is from before this boot."""
    if owner <= 0 or owner == os.getpid() or not alive(owner):
        return False
    same = same_process(owner, recorded)
    return not before_boot(path) if same is None else same


def lock_owner(run, mine=None):
    """(PID, lock file) of another live lanes.py that holds the run, or None."""
    return next(((owner, path) for path, _, owner, recorded in lock_files(run)
                 if path != mine and holds_lock(path, owner, recorded)), None)


def lock_run(run):
    """Takes the run for this process, so two of launch, resume, integrate and clean --apply cannot both check and then
    act; returns the lock file, which the caller removes. A lock whose owner is gone is stale, and the next number takes
    over: of two processes that see it stale, one creates that number and the other is refused."""
    def busy(owner, lock):
        fail("another lanes.py (PID %s) is working on this run: wait for it to end, then run this again (lock file %s)"
             % (owner, lock))

    held = lock_owner(run)
    if held:
        busy(*held)
    mine = os.path.join(run, "lock.%d" % (max([x[1] for x in lock_files(run)], default=0) + 1))
    temp = "%s.%d" % (mine, os.getpid())
    with open_private(temp, "w", encoding="utf-8") as f:
        f.write("%d %s" % (os.getpid(), process_identity(os.getpid()) or 0))
    try:
        os.link(temp, mine)  # the lock appears with its owner already in it, and only when no one else made it
    except FileExistsError:
        busy("unknown", mine)
    except OSError as e:
        fail("cannot make the lock file %s: %s; the run directory needs a file system with hard links"
             % (mine, e.strerror))
    finally:
        os.unlink(temp)
    held = lock_owner(run, mine)
    if held:
        unlink_if_there(mine)
        busy(*held)
    for path in [x[0] for x in lock_files(run)]:
        if path != mine:
            try:
                os.unlink(path)
            except OSError:
                pass  # already removed by the run that left it
    return mine


def run_group(argv, cwd, out, timeout, env=None, record=None):
    """The exit code of a check or a hook, run without a shell as the leader of its own process group, which is killed at
    the end: one that ran over its time, or left a background child, takes it along. record: the file that names the group
    while it runs, so a later run can end it when this process was killed (kill_orphan)."""
    proc = subprocess.Popen(argv, cwd=cwd, env=env, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT,
                            start_new_session=True)
    try:
        if record:
            with open_private(record, "w", encoding="utf-8") as f:
                f.write("%d %s" % (proc.pid, process_identity(proc.pid) or 0))
        return proc.wait(timeout=timeout)
    finally:
        try:
            os.killpg(proc.pid, SIGKILL)
        except OSError:
            pass  # the group is gone
        proc.wait()
        if record:
            try:
                os.unlink(record)
            except OSError:
                pass  # never written


def boot_time():
    """When this boot began, in seconds since the epoch, from /proc/stat or macOS kern.boottime; None when unknown."""
    try:
        with open("/proc/stat", "rb") as f:
            for line in f:
                if line.startswith(b"btime "):
                    return int(line.split()[1])
    except (OSError, IndexError, ValueError):
        pass  # no /proc (macOS): ask sysctl next
    raw = sysctl([CTL_KERN, KERN_BOOTTIME], 16)
    return int.from_bytes(raw[:8], sys.byteorder, signed=True) if raw and len(raw) >= 8 else None


def before_boot(path):
    """A file last written before this boot names processes that are gone: their PIDs now belong to others."""
    boot = boot_time()
    try:
        return boot is not None and os.stat(path).st_mtime < boot
    except OSError:
        return False


def kill_orphan(record, trees):
    """Kills the check's or hook's group that a killed lanes.py left running, only when it is proven to be the run's own:
    its leader has the recorded identity or, with no leader or no identity to compare, a member works under trees
    (.worktrees/<run>/) and the record is from this boot. Any other group is left and named."""
    try:
        with open(record, encoding="utf-8") as f:
            pid, recorded = f.read(128).split()
        pid = int(pid)
    except (OSError, ValueError):
        return
    same = same_process(pid, recorded) if pid > 1 and pid != os.getpgrp() else False
    if pid > 1 and pid != os.getpgrp() and not (same is None and before_boot(record)):
        own, named = same, True
        if same is None:
            table = process_table()
            members = [p for p, g, _ in table[0] if g == pid] if table else []
            own = any(inside(where, trees) for where in map(cwd_of, members) if where)
            named = table is None or bool(members) or process_identity(pid) is not None
        if own:
            try:
                os.killpg(pid, SIGKILL)
            except OSError:
                pass  # the group ended on its own
        elif named:
            print("note: left process group %d, which %s names: it is not proven to be this run's check or hook"
                  % (pid, record), file=sys.stderr)
    os.unlink(record)


def inside(path, directory):
    """Whether path is directory or below it, comparing (dev, ino) along path's ancestors: another spelling of a directory
    (a symlink, a macOS firmlink, another letter case) is still that directory."""
    try:
        want = os.stat(directory)
    except OSError:
        return False
    while True:
        try:
            got = os.stat(path)
        except OSError:
            got = None  # gone: an ancestor may still be inside
        if got and (got.st_dev, got.st_ino) == (want.st_dev, want.st_ino):
            return True
        parent = os.path.dirname(path)
        if parent == path:
            return False
        path = parent


def holds_worktree(root, tree):
    """Why removing tree would take another registered worktree with it, or None. Its uncommitted files do not show in
    tree's status where its directory is ignored, so `git worktree remove` does not refuse."""
    code, out = git(root, "worktree", "list", "--porcelain")
    if code != 0:
        return "git worktree list failed"
    for line in out.splitlines():
        if line.startswith("worktree "):
            other = line[len("worktree "):]
            if os.path.lexists(other) and inside(os.path.dirname(other), tree):
                return "it holds another worktree, %s" % one_line(other, 200)
    return None


def recover(run, root):
    """`note:` lines on what it removed of a killed integrate: the check or hook still running and the _hook worktree.
    Call it only with the run's lock held, so no live integrate owns either."""
    kill_orphan(os.path.join(run, CHILD_RECORD), os.path.join(root, ".worktrees", run_name(run)))
    tree =os.path.join(root, ".worktrees", run_name(run), HOOK_TREE)
    if not (os.path.lexists(tree) and own_tree(tree, root)):
        return []
    where = os.path.relpath(tree, root)
    held = holds_worktree(root, tree)
    if held:
        return ["note: kept %s: %s" % (where, held)]
    if git(root, "worktree", "remove", "--force", tree)[0] != 0:
        return ["note: cannot remove %s, left by a stopped integrate" % where]
    return ["note: removed %s, left by a stopped integrate" % where]


def wait_gone(pid, sid, tree, seconds, known):
    """Polls the PIDs `known` (the lane's processes as listed before the signal): a signal-0 check costs nothing, a listing
    ~0.2 s. One listing decides in the end, when the known PIDs are gone and at the deadline: a PID that is a zombie or was
    reused still answers signal 0, and a process that appeared after the first listing is not among the known."""
    deadline = time.time() + seconds
    while time.time() < deadline:
        if not any(alive(p) for p, _ in known):
            break
        time.sleep(0.1)
    return not lane_processes(pid, sid, tree)


def stop(run, name):
    """SIGTERM to the lane's group, SIGKILL after 10 s, then a `--- stopped` log line; the lane stays resumable."""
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
    led = any(pgid == pid for _, pgid in procs)
    signal_lane(pid, procs, SIGTERM)
    if not wait_gone(pid, sid, tree, 10, procs):
        left = lane_processes(pid, sid, tree)
        signal_lane(pid, left, SIGKILL)
        if not wait_gone(pid, sid, tree, 2, left):
            fail("%s: still running after SIGKILL" % name)
    if led:
        # The listing finds a process by its command line or working directory: a member of the group that ignored
        # SIGTERM and works elsewhere is not in it. The group is the target, not the lane's listed processes.
        try:
            os.killpg(pid, SIGKILL)
        except OSError:
            pass  # nothing left in the group (ESRCH)
    with open_private(os.path.join(run, "log-%s.txt" % name), "a", encoding="utf-8") as f:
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
    """Prints which lane worktrees can go and which stay, and why; with --apply, removes them."""
    apply = flag == "--apply"
    root, rel, base = locate(run)
    lanes = pids(run)
    top = os.path.join(root, ".worktrees", run_name(run))
    names = sorted(n for n in os.listdir(top) if re.fullmatch(LANE, n)) if os.path.isdir(top) else []
    table = process_table_or_fail() if any(n in lanes for n in names) else None
    changed = changed_files(run, root) if names else None
    plan = []
    for name in names:
        tree = os.path.join(top, name)
        where = os.path.relpath(tree, root)
        if name in lanes and running(lanes[name][0], lanes[name][1], tree, table):
            print("keep %s: the lane is running; stop it first" % where)
            continue
        if not own_gitdir(tree, root):
            print("keep %s: not a worktree of this repository, or its .git file changed; inspect it by reading files"
                  % where)
            continue
        branch = branch_of(run, name)
        # Commits made off the lane branch are not counted below; on a detached HEAD only the worktree holds them.
        if git(tree, "symbolic-ref", "-q", "HEAD")[1].strip() != "refs/heads/" + branch:
            print("keep %s: HEAD is not on %s; commits made there may be on no branch once the worktree is gone"
                  % (where, branch))
            continue
        code, out = git(tree, "status", "--porcelain")
        if code != 0 or out.strip():
            print("keep %s: %s" % (where, "uncommitted changes" if code == 0 else "git status failed"))
            continue
        held = holds_worktree(root, tree)
        if held:
            print("keep %s: %s" % (where, held))
            continue
        code, out = git(root, "rev-list", branch, "^%s" % base) if base else (-1, "")
        ahead = len(out.splitlines()) if code == 0 else None
        if ahead == 0:
            note = "branch %s has no commit past the base: deleted" % branch
        else:
            note = "branch %s kept: %s" % (branch, "commits past the base: %d" % ahead if ahead else "no base to compare")
        state = resume_state(report_line(root, run, rel, name), lanes.get(name, ("", ""))[1], changed, name)
        resumable = {"resumable": "; the lane could still be resumed, removing it ends it",
                     "unblock": "; the lane could still be resumed with --unblocked, removing it ends it"}.get(state, "")
        print("remove %s (%s%s)" % (where, note, resumable))
        plan.append((name, tree, where, branch, ahead == 0))
    if os.path.lexists(os.path.join(top, INTEGRATE)):
        print("keep %s: the integration worktree; remove it as merge.md says"
              % os.path.relpath(os.path.join(top, INTEGRATE), root))
    scratch = os.path.join(top, HOOK_TREE)
    leftover = os.path.lexists(scratch) and not lock_owner(run) and own_tree(scratch, root)
    if leftover:
        held = holds_worktree(root, scratch)
        leftover = not held
        where = os.path.relpath(scratch, root)
        print("keep %s: %s" % (where, held) if held else "remove %s (a scratch worktree a stopped integrate left)" % where)
    if not apply:
        print("Nothing changed. %d to remove; after the user's yes: lanes.py clean <run-dir> --apply"
              % (len(plan) + bool(leftover)))
        return
    for note in recover(run, root):
        print(note)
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


def empty_log():
    return {"cost": None, "code": None, "result": None, "last": "", "stopped": False, "action": "", "turns": None}


def read_log(path):
    """The session cost and, for the latest run, its EXIT, result, last non-event line, stop, last tool call and turns."""
    log = empty_log()
    totals, messages = {}, set()
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for chunk in f:  # a line at a time: a log of tens of MB is never held whole
                # Only a line that ended with a newline can be a whole event: the last line of a cut log may end at any `}`.
                if (chunk.startswith(SKIPPED_EVENTS) and chunk.endswith("}\n") and len(chunk.splitlines()) == 1):
                    continue
                for line in chunk.splitlines():
                    messages = read_line(line, log, totals, messages)
    except OSError:
        return empty_log()
    log["cost"] = sum(totals.values()) if totals else None
    return log


# A user event (a tool's output, the bulk of a log) or a system event is one whole line and changes nothing read_log keeps.
SKIPPED_EVENTS = ('{"type":"user"', '{"type":"system"')


def read_line(line, log, totals, messages):
    """Folds one log line into log and totals; returns the set of message ids of the latest run."""
    if line.startswith("--- resumed "):
        log.update(code=None, result=None, last="", stopped=False, action="", turns=None)
        return set()
    if line.startswith("--- stopped "):
        log["stopped"] = True
        return messages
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
                # A resumed result holds the earlier spend (Claude Code 2.1.277+); a crash result may carry zero.
                sid = str(obj.get("session_id") or "")
                totals[sid] = max(totals.get(sid, 0), cost)
    m = re.fullmatch(r"EXIT=(\d+)", rest)
    if m:
        log["code"] = int(m.group(1))
    elif rest:
        log["last"] = rest
    return messages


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
    """Minutes since the last log event or commit; tree is None when git must not run in the worktree."""
    newest = 0
    try:
        newest = os.stat(log).st_mtime
    except OSError:
        pass  # no log yet: the last commit alone dates the lane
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
    hashed = changed_files(run, root)
    changed = hashed or []
    rows, notes, live, resumable = [], [], 0, []
    table = process_table_or_fail()
    for name in sorted(lanes):
        pid, sid = lanes[name]
        tree = tree_of(root, run, name)
        log = read_log(os.path.join(run, "log-%s.txt" % name))
        code, result = log["code"], log["result"]
        report = report_line(root, run, rel, name)
        procs = lane_processes(pid, sid, tree, table)
        why = ["%s changed since launch" % os.path.basename(p) for p in lane_changed(changed, name)]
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
            if report_hint(report):
                why.append(report_hint(report))
            if resume_state(report, sid, hashed, name) == "resumable":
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
    if hashed is None:
        notes.append("%s no hashes.txt in %s: changes since launch cannot be checked, and resume refuses" % (WARN, run))
    for line in rows + notes + ["changed since launch: %s" % one_line(path, 200) for path in changed]:
        print(line)
    print("%d running, %d finished. Resumable: %s" % (live, len(lanes) - live, ", ".join(resumable) or "none"))


def conflicts(run):
    code, version = git(run, "--version")
    m = re.search(r"(\d+)\.(\d+)", version)
    if not m or (int(m.group(1)), int(m.group(2))) < (2, 38):
        print("preview skipped: git merge-tree --write-tree needs git 2.38 or newer (%s)" % (version.strip() or "no git"))
        return
    root, rel, _ = locate(run)
    lanes = pids(run)
    finished = [n for n in sorted(lanes) if report_status(report_line(root, run, rel, n)) == "DONE"]
    table = process_table_or_fail() if finished else None
    done = [n for n in finished if not running(lanes[n][0], lanes[n][1], tree_of(root, run, n), table)]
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


def integration_paths(root, run):
    """(the integration worktree, its branch) of a run."""
    return tree_of(root, run, INTEGRATE), "integrate/" + run_name(run)


def branch_tip(root, branch):
    """The commit the branch names, or None when there is no such branch."""
    code, out = git(root, "rev-parse", "--verify", "-q", "refs/heads/%s^{commit}" % branch)
    return out.strip() if code == 0 else None


def checked_out_at(root, branch):
    """The worktree that has the branch checked out, or None."""
    where = None
    for line in git(root, "worktree", "list", "--porcelain")[1].splitlines():
        if line.startswith("worktree "):
            where = line[len("worktree "):]
        elif line == "branch refs/heads/" + branch:
            return where
    return None


def record_branch(run, branch, tip):
    """Notes in the run directory the integration branch this run created and the tip integrate last left on it."""
    with open_private(os.path.join(run, BRANCH_RECORD), "w", encoding="utf-8") as f:
        f.write("%s %s\n" % (branch, tip))


def require_own_branch(run, root, branch, tip):
    """Stops at an integrate/<run> this run did not create, such as one an earlier run of the same name left: the branch
    must descend from the tip the run directory records for it."""
    try:
        with open(os.path.join(run, BRANCH_RECORD), encoding="utf-8") as f:
            name, recorded = f.read(512).split()
    except (OSError, ValueError):
        name = recorded = ""
    if (name == branch and re.fullmatch(r"[0-9a-f]{40,64}", recorded)
            and git(root, "merge-base", "--is-ancestor", recorded, tip)[0] == 0):
        return
    fail("branch %s is not one this run created: rename it (git branch -m %s <new name>) or delete it (git branch -D %s), "
         "removing the worktree that has it first, then integrate again; if it is this run's own, write '%s <its commit>' "
         "to %s. Nothing was merged." % (branch, branch, branch, branch, os.path.join(run, BRANCH_RECORD)))


def integration_tree(cfg, root, run):
    """.worktrees/<run>/_integrate when it exists, is clean, on its branch and descended from the base; None when it is
    still to be added (add_integration_tree), also on a kept integrate/<run> that nothing has checked out. A branch of
    that name that this run did not create stops the run."""
    tree, branch = integration_paths(root, run)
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
        require_own_branch(run, root, branch, branch_tip(root, branch))
        return tree
    tip = branch_tip(root, branch)
    if tip is not None:
        where = checked_out_at(root, branch)
        if where:
            fail("branch %s is checked out at %s: switch that checkout to another branch, then integrate again"
                 % (branch, where))
        if git(root, "merge-base", "--is-ancestor", cfg["base"], tip)[0] != 0:
            fail("branch %s does not descend from the base commit %s: rename or delete it, then integrate again"
                 % (branch, cfg["base"]))
        require_own_branch(run, root, branch, tip)
    return None


def add_integration_tree(cfg, root, run, tip):
    """(the new integration worktree, None), or (None, why git did not add it). tip: the kept branch's commit, or None
    to create the branch at the base."""
    tree, branch = integration_paths(root, run)
    args = (tree, branch) if tip else (tree, "-b", branch, cfg["base"])
    if git(root, "worktree", "add", "-q", *args)[0] != 0:
        if not tip:
            # git creates the branch before the worktree: without this a rerun stops at "already exists".
            git(root, "update-ref", "-d", "refs/heads/" + branch, cfg["base"])
        return None, "git worktree add %s failed" % " ".join(args)
    if not tip:
        record_branch(run, branch, cfg["base"])
    code, head = git(tree, "rev-parse", "HEAD")
    if code != 0 or head.strip() != (tip or cfg["base"]) or not own_tree(tree, root):
        return None, "%s: HEAD is not the commit %s" % (tree, tip or cfg["base"])
    return tree, None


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
    """Runs the lane's check without a shell in its worktree; why it failed, or None."""
    name = lane["name"]
    log = os.path.join(run, "check-%s.txt" % name)
    try:
        with open_private(log, "wb") as out:
            code = run_group(shlex.split(lane["check"]), tree_of(root, run, name), out, CHECK_TIMEOUT,
                             record=os.path.join(run, CHILD_RECORD))
    except subprocess.TimeoutExpired:
        return "check ran over an hour; output in %s" % os.path.relpath(log, root)
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        return "check cannot run: %s" % one_line(e, 200)
    return None if code == 0 else "check exited %d; output in %s" % (code, os.path.relpath(log, root))


TASK_RUNNERS = frozenset("npm pnpm yarn bun deno npx make just cargo go uv poetry composer mvn gradle".split())


def glob_part(word):
    """A regex for one path component of a shell glob; a `[...]` class counts as any one character."""
    return "".join(".*" if t == "*" else "." if t == "?" or len(t) > 1 and t[0] == "[" else re.escape(t)
                   for t in re.findall(r"\[[^\]]+\]|.", word))


def glob_reaches(pattern, path):
    """Whether a glob with no directory before its first wildcard can reach the path: its components match the path's
    first ones (`check*/a.sh`, and everything in a directory `test*` names); with `**`, the last one matches the name."""
    words, parts = pattern.split("/"), path.split("/")
    if "**" in words:
        words, parts = words[-1:], parts[-1:]
    return len(parts) >= len(words) and all(re.fullmatch(glob_part(w), p) for w, p in zip(words, parts))


def check_paths(check):
    """(paths, globs) a check's words name. A glob names the directory before its first wildcard, or without one it is
    returned as a glob. Raises ValueError on an unbalanced quote."""
    tokens = shlex.split(check)
    named, globs = set(), set()
    skip = 0  # words of a runner's subcommand still to skip (`pnpm test` names a package script, not test/)
    after_runner = False
    for token in tokens:
        if after_runner:
            if token.startswith("-"):
                continue
            after_runner = False
            skip = 1 if token in ("run", "exec", "x") else 0
            continue
        if skip:
            if token.startswith("-"):
                continue
            skip -= 1
            continue
        if os.path.basename(token) in TASK_RUNNERS:
            after_runner = True
            continue
        parts = [token, token.split("=", 1)[1]] if "=" in token else [token]
        if len(token.split()) > 1:  # a quoted shell line (`sh -c 'sh verify'`): the files its words name
            parts += [w for w in re.split(r"[\s;&|<>]+", token) if w]
        for part in parts:
            norm = os.path.normpath(part)
            if part and not os.path.isabs(norm) and norm != "." and not norm.startswith(".."):
                before = norm[:re.search(r"[*?\[]|$", norm).start()]
                if before == norm:
                    named.add(norm)
                elif "/" in before:
                    named.add(before.rpartition("/")[0])
                else:
                    globs.add(norm)
    return named, globs


def owned_by_lane(lane):
    """The owned paths of lanes.json that hold, or lie under, a path the lane's check names: integrate would refuse the
    lane's work there after its budget is spent."""
    if "check" not in lane:
        return []
    named, globs = check_paths(lane["check"])
    hits = []
    for owned in lane.get("owns", []):
        path = os.path.normpath(owned[:-3] if owned.endswith("/**") else owned)
        if (path == "." and named | globs or any(path == n or path.startswith(n + "/") or n.startswith(path + "/") for n in named)
                or any(glob_reaches(g, path) for g in globs)):
            hits.append(owned)
    return hits


def touched_by_check(root, rel, cfg, lane, tip):
    """Why the lane may not merge because its diff changes a file its check runs (or lanes.json), or None.
    --no-renames: a rename lists both names, so moving a file away cannot hide it."""
    code, out = git(root, "diff", "--no-renames", "--name-only", "-z", cfg["base"], tip)
    if code != 0:
        return "cannot read the lane's diff against the base"
    changed = [p for p in out.split("\0") if p]
    try:
        named, globs = check_paths(lane["check"])
    except ValueError as e:
        return "check is not a valid command line: %s" % e
    named.add(os.path.normpath(os.path.join(rel, "lanes.json")))
    hits = [p for p in changed if any(p == n or p.startswith(n + "/") for n in named)
            or any(glob_reaches(g, p) for g in globs)]
    if hits:
        return "its diff changes %s, a file its check runs" % ", ".join(hits[:5])
    return None


def hooks_path(root):
    """The configured core.hooksPath, or "" when it is unset (git's default hooks directory). Stops when git cannot tell:
    reading that as unset would skip the project's hook."""
    try:
        p = subprocess.run(["git", "-C", root, "config", "--type=path", "--get", "core.hooksPath"], stdin=subprocess.DEVNULL,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, universal_newlines=True, timeout=READ_TIMEOUT)
    except (OSError, subprocess.SubprocessError) as e:
        fail("cannot read core.hooksPath: %s" % one_line(e, 200))
    if p.returncode not in (0, 1):
        fail("cannot read core.hooksPath: git config exited %d: %s" % (p.returncode, one_line(p.stderr, 200)))
    return p.stdout.strip() if p.returncode == 0 else ""


def main_checkout(root):
    """The main checkout of root's repository, or None when its git directory is not a `.git` inside one."""
    common = common_dir(root)
    return os.path.dirname(common) if common and os.path.basename(common) == ".git" else None


def base_hook(root):
    """The pre-commit hook the project runs (core.hooksPath, else <git dir>/hooks), or None. A relative core.hooksPath is
    looked up in root, as git does there, then in the main checkout: a linked worktree where install never ran has no
    generated hook files. Both are outside every lane's reach; a file git would not run (not executable) is no hook."""
    configured = hooks_path(root)
    if configured:
        dirs = [os.path.join(top, configured) for top in (root, main_checkout(root)) if top]
    else:
        common = common_dir(root)
        dirs = [os.path.join(common, "hooks")] if common else []
    for path in (os.path.join(d, "pre-commit") for d in dirs):
        if os.path.isfile(path) and os.access(path, os.X_OK):
            return path
    return None


def hook_checkout(root, hook):
    """The checkout the hook file belongs to: its relative path and the untracked files behind it are read there."""
    return root if hook.startswith(root + os.sep) else main_checkout(root) or root


def base_hook_texts(root, base, hook):
    """The hook's text joined by the text of the files behind it (as hook_problem reads them); unreadable parts are left out."""
    try:
        with open(hook, "rb") as f:
            text = f.read(1 << 20).decode("utf-8", "replace")
    except OSError:
        return ""
    top = hook_checkout(root, hook)
    scripts, configs, _ = hook_support_text(root, base, os.path.relpath(hook, top), top)
    return "\n".join((text, scripts, configs))


def hook_problem(run, root, cfg, name, tip, hook):
    """Runs the base's pre-commit hook over each of the lane's commits: why the lane may not merge, or None. The hook runs
    in a scratch worktree whose files are the base's, with HEAD at the commit's parent and the index at the commit's tree, so
    that commit's changes are what is staged and nothing the lane wrote is on disk; the hook file is the main checkout's,
    never the lane's copy, and git runs there with hooks off."""
    code, out = git(root, "rev-list", "--reverse", "%s..%s" % (cfg["base"], tip))
    commits = out.split()
    if code != 0 or not commits:
        return "cannot list the lane's commits past the base"
    try:
        with open(hook, "rb") as f:
            hook_text = f.read(1 << 20).decode("utf-8", "replace")
    except OSError as e:
        return "cannot read the pre-commit hook: %s" % one_line(e, 200)
    top = hook_checkout(root, hook)
    hook_rel = os.path.relpath(hook, top)
    scripts, configs, complete = hook_support_text(root, cfg["base"], hook_rel, top)
    if not complete:
        return "cannot read the files behind the pre-commit hook in full"
    why = hook_screen(root, commits, hook_text + "\n" + scripts, configs, hook_rel)
    if why:
        return why
    tree = os.path.join(root, ".worktrees", run_name(run), HOOK_TREE)
    log = os.path.join(run, "hook-%s.txt" % name)
    if os.path.lexists(tree):
        return "%s exists and is no scratch worktree left by integrate; inspect it, remove it and integrate again" % tree
    if git(root, "worktree", "add", "-q", "--detach", tree, cfg["base"])[0] != 0:  # never a lane's files on disk
        return "git worktree add %s failed" % os.path.relpath(tree, root)
    try:
        env = {k: v for k, v in os.environ.items() if k not in HOOK_ENV_DROP}
        # A lane's .gitattributes must not decide what `git diff --cached` shows (git 2.40+; older git ignores this).
        env["GIT_ATTR_SOURCE"] = cfg["base"]
        with open_private(log, "wb") as out:
            for commit in commits:
                # One scratch worktree, moved from commit to commit: the working tree and untracked state are the base's (forced,
                # and cleaned of what the last run left); HEAD is the commit's parent and the index its tree, neither touching
                # the files, so every file the hook runs is the base's and `git diff --cached` is exactly the commit's changes.
                # `clean -ff` would delete a worktree an earlier commit's hook run added here.
                if (not own_tree(tree, root) or holds_worktree(root, tree)
                        or git(tree, "checkout", "-q", "-f", "--detach", cfg["base"])[0] != 0
                        or git(tree, "clean", "-ffdxq")[0] != 0 or git(tree, "reset", "-q", "--soft", commit + "^")[0] != 0
                        or git(tree, "read-tree", commit)[0] != 0):
                    return "cannot stage commit %s in %s" % (commit[:10], os.path.relpath(tree, root))
                out.write(("== commit %s ==\n" % commit).encode())
                out.flush()
                try:
                    code = run_group([hook], tree, out, HOOK_TIMEOUT, env, os.path.join(run, CHILD_RECORD))
                except subprocess.TimeoutExpired:
                    limit = "an hour" if HOOK_TIMEOUT == 3600 else "%d s" % HOOK_TIMEOUT
                    return "pre-commit hook ran over %s on commit %s; output in %s" % (limit, commit[:10], os.path.relpath(log, root))
                except (OSError, ValueError, subprocess.SubprocessError) as e:
                    return "pre-commit hook cannot run: %s" % one_line(e, 200)
                if code != 0:
                    return "pre-commit hook exited %d on commit %s; output in %s" % (code, commit[:10], os.path.relpath(log, root))
        return None
    finally:
        held = holds_worktree(root, tree)
        if held:
            print("kept %s: %s" % (os.path.relpath(tree, root), held), file=sys.stderr)
        else:
            git(root, "worktree", "remove", "--force", tree)


def raw_changes(root, old, new):
    """[(old mode, new mode, path)] of what a commit changes against its first parent (no rename detection), or None."""
    code, out = git(root, "diff", "--no-renames", "--raw", "-z", old, new)
    if code != 0:
        return None
    parts = out.split("\0")
    changes = []
    for i in range(0, len(parts) - 1, 2):
        meta = parts[i].split()
        if len(meta) >= 5 and parts[i + 1]:
            changes.append((meta[0].lstrip(":"), meta[1], parts[i + 1]))
    return changes


RUNNABLE = ("100755", "120000")
SUPPORT_BYTES = 1 << 20
SUPPORT_FILES = 200
DIFF_BYTES = 16 << 20
# Inline suppression comments of secret scanners: a lane line carrying one passes the scan with its secret.
# The gitleaks marker is split so this line does not trip CI's gate on added markers.
SUPPRESSIONS = ("gitleaks:" "allow", "pragma: allowlist nextline secret", "pragma: allowlist secret", "ggignore",
                "trufflehog:ignore", "secretlint-disable")
# Short markers match as whole words only: `nosec` is a bandit suppression, `nosecret` is not.
SUPPRESSION_WORDS = re.compile(r"(?<![a-z0-9_])(nosem(?:grep)?|nosec|pragma: ?(?:allow|white)list[ -](?:nextline[ -])?secret)"
                               r"(?![a-z0-9_])")
# Binary files a lane may add: the secret scan reads them as binary, so only formats that are binary by nature pass.
BINARY_EXTENSIONS = (".png", ".jpg", ".jpeg", ".gif", ".webp", ".ico", ".bmp", ".woff", ".woff2", ".ttf", ".otf", ".eot")
# Extensions a path-based scanner skips (gitleaks' default allowlist): a text file under one is scanned by integrate too.
SKIPPED_EXTENSIONS = BINARY_EXTENSIONS + (".jpe", ".svg", ".tif", ".tiff", ".pdf", ".bin", ".gltf")
# Changed files of one commit that integrate reads for the secret scan: a path scanner also skips lockfiles and vendored
# directories by name, so every text file is read, and a commit with more is refused.
SCAN_FILES_MAX = 1000
# The guard's SECRET, read from hooks/guard_core.py as text like secret_scan.py and harvest.py do (D2 allows no dynamic import
# and no import outside the script's own directory): a lane commit is scanned for every shape the guard knows.
SECRET_DEFINITION = re.compile(r'^SECRET = (?:re\.compile|lazy_regex)\(((?:\s*r"(?:[^"\\\n]|\\.)*")+)\s*(?:,\s*(re\.[A-Z]+(?:\s*\|\s*re\.[A-Z]+)*)\s*,?\s*)?\)',
                               re.M)


def secret_pattern():
    """guard_core.py's SECRET compiled, or None when it cannot be read (the caller then refuses what it cannot scan)."""
    here = os.path.dirname(os.path.realpath(__file__))
    try:
        with open(os.path.join(here, "..", "..", "hooks", "guard_core.py"), encoding="utf-8") as f:
            m = SECRET_DEFINITION.search(f.read())
        if not m:
            return None
        source = "".join(re.findall(r'r"((?:[^"\\\n]|\\.)*)"', m.group(1)))
        flags = 0
        for name in re.findall(r"re\.([A-Z]+)", m.group(2) or ""):
            flags |= getattr(re, name)
        return re.compile(source, flags)
    except (OSError, ValueError, re.error, AttributeError):
        return None


SECRET_PATTERN = secret_pattern()
# (kind, pattern over the lowercased hook text) of the commands that copy staged files into the working tree.
MATERIALISING = (("the pre-commit framework", r"pre-commit run|pre_commit|generated by pre-commit|pre-commit-config"),
                 ("lint-staged", r"lint-staged|lint_staged"),
                 ("git stash --keep-index", r"git\s+stash\b[^\n]*(?:--keep-index|\s-k\b)"),
                 ("git checkout-index", r"checkout-index"),
                 ("git checkout -- .", r"git\s+checkout\s+(?:-f\s+)?--\s+\."))
# The words before a path that make the hook run the files of a directory (`for f in hooks.d/*.sh`, `run-parts hooks.d`).
RUNS_DIR = ("sh", "bash", "zsh", "dash", ".", "source", "in", "run-parts")


def git_bytes(root, limit, *args):
    """(exit code, stdout bytes, cut): at most `limit` bytes of git's stdout; cut is true when there was more. A git that
    outlives READ_TIMEOUT is killed: (-1, b"", False), and stderr names the operation, as git() does."""
    try:
        p = subprocess.Popen(("git",) + GIT_SAFE + ("-C", root) + args, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                             env=no_fetch_env())
    except OSError:
        return -1, b"", False
    deadline = time.monotonic() + READ_TIMEOUT
    chunks, size, cut, timed_out, delay = [], 0, False, False, 0.001
    fd = p.stdout.fileno()
    os.set_blocking(fd, False)  # a blocking read could not be given up at the deadline
    try:
        while not cut:
            try:
                data = os.read(fd, min(1 << 16, limit + 1 - size))
            except BlockingIOError:
                if time.monotonic() >= deadline:
                    timed_out = True
                    break
                time.sleep(delay)
                delay = min(delay * 2, 0.02)
                continue
            if not data:
                break
            chunks.append(data)
            size += len(data)
            cut = size > limit
            delay = 0.001
        if not (cut or timed_out):
            try:
                p.wait(timeout=max(deadline - time.monotonic(), 0.1))
            except subprocess.TimeoutExpired:
                timed_out = True
    finally:
        if cut or timed_out or p.poll() is None:
            p.kill()
        p.stdout.close()
        code = p.wait()
    if timed_out:
        print("git %s timed out after %d s in %s and was killed; inspect that path before running this again"
              % (" ".join(args[:2]), READ_TIMEOUT, root), file=sys.stderr)
        return -1, b"", False
    return code, b"".join(chunks)[:limit], cut


def hook_support_text(root, base, hook_rel, files_top=None):
    """(scripts, configs, complete): the text of the files the hook could run through a hook manager, from the base commit and the
    checkout that holds the hook (files_top, else root), never the lane. scripts: the hook's directory and its parent when that is `.husky` (husky v9's shim
    sources `.husky/_/h`, which runs `.husky/pre-commit`); configs: each base file of a hook manager (`.pre-commit-config.yaml`,
    `lefthook.yml`). complete: false when the byte budget or the file cap cut the reading short, or the file list was cut."""
    complete = True
    code, out, cut = git_bytes(root, 16 << 20, "ls-tree", "-r", "--name-only", "-z", base)
    if cut or code < 0:  # cut short, or git did not answer in time: the list of files is not the whole list
        complete = False
    tracked = [p for p in out.decode("utf-8", "replace").split("\0") if p] if code == 0 else []
    hook_dir = os.path.dirname(hook_rel)
    inside = hook_dir and not hook_dir.startswith("..") and not os.path.isabs(hook_dir) and hook_dir.split("/")[0] != ".git"
    dirs = [hook_dir] if inside else []
    if dirs and os.path.basename(os.path.dirname(hook_dir)) == ".husky":
        dirs.append(os.path.dirname(hook_dir))
    wanted = []
    for p in tracked:
        parts = p.split("/")
        if "node_modules" in parts:
            continue
        in_dir = any(p.startswith(d + "/") for d in dirs)
        if in_dir or any(HOOK_MANAGER.fullmatch(part) for part in parts):
            wanted.append((in_dir, p))
    texts, configs, left = [], [], SUPPORT_BYTES
    if len(wanted) > SUPPORT_FILES:
        complete = False
    for in_dir, p in wanted[:SUPPORT_FILES]:
        if left <= 0:
            complete = False
            break
        code, data, cut = git_bytes(root, left, "show", "%s:%s" % (base, p))
        if code == 0:
            (texts if in_dir else configs).append(data.decode("utf-8", "replace"))
            left -= len(data)
            if cut:
                complete = False
        elif code < 0:
            complete = False  # git did not answer in time: this file is unread
    # files the hook manager generates are untracked (husky's `.husky/_`); the main checkout is as out of the lane's reach
    # as the hook file itself
    for d in dirs:
        top = os.path.join(files_top or root, d)
        for dirpath, _, files in os.walk(top):
            for f in files:
                full = os.path.join(dirpath, f)
                if os.path.islink(full) or not os.path.isfile(full):
                    continue
                if left <= 0 or len(texts) >= SUPPORT_FILES * 2:
                    complete = False
                    continue
                try:
                    with open(full, "rb") as fh:
                        data = fh.read(left + 1)
                except OSError:
                    continue
                if len(data) > left:
                    complete = False
                    data = data[:left]
                texts.append(data.decode("utf-8", "replace"))
                left -= len(data)
    return "\n".join(texts), "\n".join(configs), complete


def added_suppression(root, commit):
    """(file, marker) of the first scanner suppression comment on a line the commit adds, ("", "") for none, or None when
    the diff cannot be read in full."""
    code, out, cut = git_bytes(root, DIFF_BYTES, "diff", "--no-renames", "--no-ext-diff", "--text", "-U0", commit + "^", commit)
    if code != 0 or cut:
        return None
    current, in_hunk = "", False
    for line in out.decode("utf-8", "replace").split("\n"):
        if line.startswith("diff --git "):
            in_hunk = False
        elif line.startswith("@@"):
            in_hunk = True
        elif not in_hunk and line.startswith("+++ "):
            current = line[4:]
            current = current[2:] if current.startswith("b/") else current
        elif in_hunk and line.startswith("+"):
            low = line.lower()
            for marker in SUPPRESSIONS:
                if marker in low:
                    return current, marker
            word = SUPPRESSION_WORDS.search(low)
            if word:
                return current, word.group(1)
    return "", ""


def added_binary(root, commit, deleted):
    """(path, why) of the first file the commit adds that a secret scan would not read, ("", "") for none, or None when
    the diff cannot be read in full. git diffs a file with a NUL byte as binary, and `gitleaks git --staged` then scans
    nearly nothing of it; it also skips by path (lockfiles, `*.bin`, `*.gltf`, images). A binary file passes only under an
    extension of BINARY_EXTENSIONS, and every file passes only with no secret pattern in its bytes read as text. A commit
    that changes more than SCAN_FILES_MAX files is refused: reading them all costs a git process each."""
    if SECRET_PATTERN is None:
        return None
    code, out, cut = git_bytes(root, DIFF_BYTES, "diff", "--numstat", "--no-renames", "-z", commit + "^", commit)
    if code != 0 or cut:
        return None
    read = 0
    for entry in out.decode("utf-8", "replace").split("\0"):
        fields = entry.split("\t", 2)
        if len(fields) != 3 or fields[2] in deleted:
            continue
        path = fields[2]
        ext = os.path.splitext(path)[1].lower()
        binary = fields[0] == "-" and fields[1] == "-"
        if binary and ext not in BINARY_EXTENSIONS:
            return path, "a binary file outside the allowed extensions"
        read += 1
        if read > SCAN_FILES_MAX:
            return path, "more than %d changed files to read for the secret scan" % SCAN_FILES_MAX
        code, data, cut = git_bytes(root, DIFF_BYTES, "show", "%s:%s" % (commit, path))
        if code != 0 or cut:
            return None
        # NULs stripped also reads UTF-16 text of either byte order.
        if any(SECRET_PATTERN.search(view.decode("latin-1")) for view in (data, data.replace(b"\0", b""))):
            return path, "a binary file holding a secret pattern" if binary or ext in SKIPPED_EXTENSIONS else \
                "a text file holding a secret pattern"
    return "", ""


def materialising_kinds(hook_text):
    """The kinds of command in the hook's text that write staged files to disk before the hook's checks run: a lane file
    such a hook then runs decides its verdict, and only the name screen stands in the way."""
    low = hook_text.lower()
    kinds = []
    for kind, pattern in MATERIALISING:
        if re.search(pattern, low) and kind not in kinds:
            kinds.append(kind)
    return kinds


def hook_names(hook_text):
    """(names, dirs): the paths the hook's text names, as whole words: `scripts/scan.sh`, `./scripts/scan.sh` and
    `"$ROOT"/scripts/scan.sh` each give `scripts/scan.sh` (and `scan.sh`), `hooks.d/*.sh` gives `hooks.d`; `pnpm test` names
    no path `test/a.ts`. dirs: directories whose files the text runs: a glob or a trailing `/` right after `sh`, `bash`, `.`,
    `source` or `for … in` (`for f in hooks.d/*.sh`), or the operand of `run-parts`; `eslint "src/**/*.ts"` and `docs/` in a
    comment check or mention files, so they name no directory. Lowercased: a case-insensitive filesystem folds a lane's
    `HOOKS.D/x.sh` into `hooks.d/`."""
    names, dirs, before = set(), set(), ""
    for word in re.split(r"[\s'\"`;|&()<>=$:,{}]+", hook_text.lower()):
        if not word:
            continue
        cut = re.split(r"[*?\[]", word, maxsplit=1)[0]
        runs = before in RUNS_DIR and (cut != word or cut.endswith("/") or before == "run-parts")
        before = word
        while cut.startswith("./"):
            cut = cut[2:]
        cut = cut.rstrip("/")
        if runs and cut:
            dirs.add(cut)
        while cut:
            names.add(cut)
            cut = cut.partition("/")[2]
    return names, dirs


def hook_screen(root, commits, hook_text, config_text, hook_rel):
    """Why the lane's commits may not run through the base's hook before it runs, or None: a lane could decide the hook's
    verdict through a file the hook resolves in the lane's tree (its config, a new executable, a script its text names, any
    file in a directory its script text names with a glob or a trailing `/`). config_text: the hook managers' configs, whose
    globs select files to check rather than to run, so they name files but no directories."""
    names, dirs = hook_names(hook_text)
    names |= hook_names(config_text)[0]
    for commit in commits:
        changes = raw_changes(root, commit + "^", commit)
        if changes is None:
            return "cannot read the diff of commit %s" % commit[:10]
        where = " (commit %s)" % commit[:10]
        hits = [p for _, _, p in changes if any(HOOK_CONFIG.fullmatch(part) for part in p.split("/"))]
        if hits:
            return "its diff changes %s, configuration the base's pre-commit hook reads%s" % (", ".join(hits[:5]), where)
        risky = [p for old, new, p in changes if new in RUNNABLE and old != new and p != hook_rel]
        if risky:
            return ("its diff makes %s a new executable file or symlink, which the hook could run or follow%s"
                    % (", ".join(risky[:5]), where))
        named = []
        for old, new, p in changes:
            pieces = p.split("/")
            # an executable is named by its directory too (`run-parts hooks.d`); any file under a directory the script text
            # globs (`sh hooks.d/*.sh` runs a file without the executable bit); any other file only by its own path
            reach = range(1, len(pieces) + 1) if new in RUNNABLE or old in RUNNABLE else (len(pieces),)
            pieces = p.lower().split("/")
            if p != hook_rel and (any("/".join(pieces[:k]) in names for k in reach)
                                  or any("/".join(pieces[:k]) in dirs for k in range(1, len(pieces)))):
                named.append(p)
        if named:
            return "its diff changes %s, a file the base's pre-commit hook names%s" % (", ".join(named[:5]), where)
        # a deleted file has no blob to read, and a submodule gitlink (mode 160000) is a commit id of another repository: `git show`
        # of it exits 128, so neither is read (the gitlink holds no file bytes)
        binary = added_binary(root, commit, {p for _, new, p in changes if new in ("000000", "160000")})
        if binary is None:
            return "cannot read the changed files of commit %s in full" % commit[:10]
        if binary[1]:
            return "its diff adds %s (%s), which the secret scan cannot read%s" % (binary[1], binary[0], where)
        found = added_suppression(root, commit)
        if found is None:
            return "cannot read the added lines of commit %s in full" % commit[:10]
        if found[1]:
            return ("its diff adds a scanner suppression comment (%s) in %s, which would let a secret past the hook%s"
                    % (found[1], found[0] or "a file", where))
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
    moved = [os.path.basename(p) for p in lane_changed(changed, name)]
    if moved:
        return "%s changed since launch" % ", ".join(moved)
    line = report_line(root, run, rel, name)
    if report_status(line) != "DONE":
        return report_hint(line) or "the report's first line is not DONE"
    if "check" not in lane:
        return "no check in lanes.json (Manual): it stays out of the merge"
    return None


def hook_notes(root, cfg, hook):
    """`note:` lines on what the pre-commit gate does not cover, read before any lane code runs."""
    notes = ["note: pre-commit hook file: %s" % one_line(hook, 1000)] if hook else []
    configured = "" if hook else hooks_path(root)
    if configured and configured != os.devnull:
        notes.append("note: core.hooksPath is %s, which holds no pre-commit hook in the main checkout or in root: no hook "
                     "gates these lanes" % one_line(configured, 200))
    # git 2.54+ runs hooks defined in config too; integrate runs only the hook file, so it says what it does not run.
    code, events = git(root, "config", "--get-regexp", r"^hook\..*\.event$")
    if code not in (0, 1):  # 1: no such key
        fail("cannot read the hooks git config defines: git config exited %d" % code)
    for line in events.splitlines():
        key, _, event = line.partition(" ")
        if event.strip() == "pre-commit":
            notes.append("note: %s=pre-commit is a config-defined hook that is not run here; run it by hand over each lane" % key)
    for kind in materialising_kinds(base_hook_texts(root, cfg["base"], hook)) if hook else []:
        notes.append("note: the base's pre-commit hook runs %s, which writes staged files to disk before it runs; a lane file it "
                     "then runs decides its verdict, and only the name screen guards that: read the lane's diff" % kind)
    return notes


def gates(run, root, rel, cfg, lane, started, changed, hook, merged):
    """(the commit to merge, None), or (None, why the lane is refused). A lane already in `merged`, the integration
    branch's commit, skips its check."""
    why = refusal(run, root, rel, lane, started, changed)
    if why is not None:
        return None, why
    tip, why = lane_state(root, run, lane)
    if why is not None:
        return None, why
    if tip == cfg["base"]:
        return None, "no commit past the base"
    if merged is not None and git(root, "merge-base", "--is-ancestor", tip, merged)[0] == 0:
        return tip, None
    why = touched_by_check(root, rel, cfg, lane, tip)
    if why is None and hook:
        why = hook_problem(run, root, cfg, lane["name"], tip, hook)
    if why is None:
        why = run_check(run, root, lane)
    if why is None:
        # The check runs the lane's own scripts: what merges must be the commit it checked, in a clean tree.
        after, why = lane_state(root, run, lane)
        if why is None and after != tip:
            why = "the branch moved while its check ran"
    return (None, why) if why else (tip, None)


def integrate(run, *names):
    """Merges the finished, checked lanes into the integration worktree only; stops at the first conflict, mid-merge."""
    cfg, root, rel = load(run, screen=False)
    run_name(run)  # a name that cannot name a branch stops here, before any lane is looked at
    lanes = {lane["name"]: lane for lane in cfg["lanes"]}
    order = list(names) or [lane["name"] for lane in cfg["lanes"]]
    unknown = [n for n in order if n not in lanes]
    if unknown:
        fail(*["%s: no such lane in lanes.json" % n for n in unknown])
    if len(set(order)) != len(order):
        fail("a lane is named twice")
    recovered = recover(run, root)
    tree = integration_tree(cfg, root, run)
    branch = integration_paths(root, run)[1]
    kept = branch_tip(root, branch)
    started, changed = pids(run), changed_files(run, root)
    hook = base_hook(root)
    notes = recovered + hook_notes(root, cfg, hook)
    # Every lane's gates run before the worktree is added and before the first merge: when git cannot add the worktree (a
    # sandbox that keeps .git/worktrees read-only), the user still learns which lanes are red.
    verdicts = {n: gates(run, root, rel, cfg, lanes[n], started, changed, hook, kept) for n in order}
    # The checks ran lane code: the integration branch and worktree must be as they were before it.
    if kept is None and tree is None and branch_tip(root, branch) is not None:
        fail("branch %s already exists" % branch)
    if integration_tree(cfg, root, run) != tree or branch_tip(root, branch) != kept:
        fail("%s changed while the checks ran; inspect it" % integration_paths(root, run)[0])
    if tree is None:
        tree, problem = add_integration_tree(cfg, root, run, kept)
        if problem:
            for n in order:
                why = verdicts[n][1]
                print("refused %s: %s" % (n, why) if why else "held %s: its gates passed" % n, flush=True)
            fail(problem)
    print("\n".join([tree] + notes))
    merged_all = True
    for i, lane_name in enumerate(order):
        tip, why = verdicts[lane_name]
        if why is not None:
            print("refused %s: %s" % (lane_name, why))
            merged_all = False
            continue
        if git(tree, "merge-base", "--is-ancestor", tip, "HEAD")[0] == 0:
            print("merged %s (already)" % lane_name)
            continue
        code, _ = git(tree, "merge", "--no-ff", "--no-edit", "-m",
                      "Merge lane %s (%s)" % (lane_name, branch_of(run, lane_name)), tip)
        if code != 0:
            _, out = git(tree, "diff", "--name-only", "--diff-filter=U")
            files = ", ".join(out.split())
            print("conflict %s: %s" % (lane_name, files or "git merge failed (exit %d)" % code))
            for rest in order[i + 1:]:
                why = verdicts[rest][1]
                print("refused %s: %s" % (rest, why) if why else "not tried %s" % rest)
            sys.exit(1)
        record_branch(run, branch, git(tree, "rev-parse", "HEAD")[1].strip())
        print("merged %s" % lane_name)
    if not merged_all:
        sys.exit(1)


def main():
    argv = sys.argv[1:]
    commands = {"launch": launch, "status": status, "conflicts": conflicts, "resume": resume, "integrate": integrate,
                "stop": stop, "clean": clean, "programs": programs}
    flags = {"launch": "--missing", "clean": "--apply"}
    if not argv or argv[0] not in commands:
        ok = False
    elif argv[0] == "resume":
        ok = len(argv) == 3 or len(argv) == 4 and argv[3] == "--unblocked"
    elif argv[0] == "stop":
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
    # Before the lock, which writes into the directory. stop only signals a lane's own processes and must always work;
    # programs takes the repository itself, before there is a run directory.
    if argv[0] not in ("stop", "programs"):
        require_own_run(argv[1], run)
    locked = argv[0] in ("launch", "resume", "integrate") or argv[0] == "clean" and len(argv) == 3
    lock = lock_run(run) if locked else None
    try:
        commands[argv[0]](run, *argv[2:])
    finally:
        if lock:
            unlink_if_there(lock)


if __name__ == "__main__":
    main()
