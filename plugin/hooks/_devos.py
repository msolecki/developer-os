"""Helpers shared by the developer-os hooks: hook input, the per-user data directory, session ids, bounded reads, the
vault path, git and the crash trace. Standard library only, no network. uid() is the one place a hook reads the user
id (scripts/check-hooks.py fails on os.getuid anywhere else).

A hook loads it with `sys.path.insert(0, <its own directory>)` before `import _devos`, because `python3 -I`
leaves the script's directory off sys.path, and exits 0 when the import fails, so the hooks still fail open.
guard and patterns import it only on the path that needs it (an ask, a log line, a note), since they run on nearly
every tool call and this module imports subprocess.
"""
import json
import os
import re
import stat
import subprocess
import sys

SID = re.compile(r"[A-Za-z0-9_-]{1,128}")


def read_input():
    """The hook input as a dict, read with json.loads so escaped values come back unescaped and only
    top-level keys count. Anything that is not a JSON object gives {}."""
    try:
        data = json.loads(sys.stdin.buffer.read().decode("utf-8", "replace"))
    except ValueError:
        return {}
    return data if isinstance(data, dict) else {}


def field(data, key):
    """A top-level string value of the hook input, or "" when it is missing or not a string."""
    v = data.get(key)
    return v if isinstance(v, str) else ""


def valid_sid(sid):
    """A session id that is safe as a file name: a plain token, never a path."""
    return isinstance(sid, str) and SID.fullmatch(sid) is not None


def uid():
    """This user's id; None on a platform without one (native Windows, which is unsupported), where no
    directory passes owned_dir, so the hook state is off and the hooks still run."""
    getuid = getattr(os, "getuid", None)
    return getuid() if getuid else None


def owned_dir(path):
    st = os.lstat(path)
    u = uid()
    return u is not None and stat.S_ISDIR(st.st_mode) and st.st_uid == u


def data_base():
    """The plugin data directory, else a per-user directory under TMPDIR, so a shared, root-owned /tmp is
    never the parent of the hook state."""
    u = uid()
    return os.environ.get("CLAUDE_PLUGIN_DATA") or "%s/developer-os-%s" % (os.environ.get("TMPDIR") or "/tmp",
                                                                            "nouid" if u is None else u)


def data_dir(name):
    """<data_base>/<name>, created private (umask 077); None unless it and its parent are directories owned by
    this user and not symlinks, so another local user cannot steer the writes or the cleanup."""
    d = os.path.join(data_base(), name)
    old = os.umask(0o077)
    try:
        os.makedirs(d, exist_ok=True)
        return d if owned_dir(d) and owned_dir(os.path.dirname(d)) else None
    except OSError:
        return None
    finally:
        os.umask(old)


def read_regular(path, size, links=True):
    """The first size bytes of a regular file as text. A FIFO or device would block open() until the hook
    timeout, so anything else raises OSError. links=False also refuses a symlink: a user-level config file may
    be one, a vault note or a marker may not."""
    if not stat.S_ISREG((os.stat if links else os.lstat)(path).st_mode):
        raise OSError("not a regular file")
    with open(path, "rb") as f:
        return f.read(size).decode("utf-8", "replace")


def _config_dir():
    return os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")


def _option(config, name="brain_vault"):
    # A developer-os option from the user-level settings.json only; CLAUDE_PLUGIN_OPTION_* is not read, because a
    # project's settings `env` block could set that variable. CLAUDE_CONFIG_DIR is read from the environment too,
    # so that route is not closed: a vault chosen that way lists only the project's own files.
    try:
        configs = json.loads(read_regular(os.path.join(config, "settings.json"), 1 << 20)).get("pluginConfigs") or {}
        for key, entry in configs.items():
            if key.split("@")[0] == "developer-os":
                return (entry.get("options") or {}).get(name)
    except (OSError, ValueError, AttributeError):
        pass  # a missing or malformed settings.json means the option is unset
    return None


def off(env, name=None):
    """True when the hook's environment switch is `off` or its boolean option in the user-level settings.json is
    false (JSON false or the string "false"); a missing, unreadable or other value leaves the hook on. Without a
    name only the environment counts and settings.json is not read."""
    if os.environ.get(env) == "off":
        return True
    if name is None:
        return False
    v = _option(_config_dir(), name)
    return v is False or (isinstance(v, str) and v.strip().lower() == "false")


def vault_path():
    """The vault directory from the brain_vault option in the user-level settings.json, else the `Brain vault:`
    line of the user-level CLAUDE.md, never from the project; None when unset or not an absolute directory."""
    config = _config_dir()
    v = _option(config)
    v = v.strip() if isinstance(v, str) else ""
    if not v:
        try:
            # \r too: a CLAUDE.md saved with CRLF line ends would otherwise keep it at the end of the path.
            m = re.search(r"^Brain vault:[ \t]*(\S.*?)[ \t\r]*$", read_regular(os.path.join(config, "CLAUDE.md"), 65536), re.M)
        except OSError:
            return None
        v = m.group(1) if m else ""
    v = os.path.expanduser(v)
    return v if os.path.isabs(v) and os.path.isdir(v) else None


ERRORS_BYTES = 1 << 16


def crashed(hook):
    """guard.py's crashed() for the other hooks, same line shape and checks: leave a trace of the exception being
    handled without changing the hook's output. DEVELOPER_OS_HOOK_TRACE=1 prints the traceback to stderr, so a test
    can tell a crash from a silent pass. One line goes to `<data_base>/errors.jsonl`: time, hook, exception class and
    the file and line of the innermost frame, never the message. The directory must be the user's own, with no
    symlink; at ERRORS_BYTES the file moves to `errors.jsonl.1`. DEVELOPER_OS_GUARD_LOG=off disables the file."""
    import time
    import traceback
    if os.environ.get("DEVELOPER_OS_HOOK_TRACE") == "1":
        sys.stderr.write(traceback.format_exc())
    if os.environ.get("DEVELOPER_OS_GUARD_LOG") == "off" or uid() is None:
        return
    kind, _, tb = sys.exc_info()
    frames = traceback.extract_tb(tb)
    at = "%s:%s" % (os.path.basename(frames[-1].filename), frames[-1].lineno) if frames else ""
    base = data_base()
    old = os.umask(0o077)
    try:
        if os.path.islink(base):  # before makedirs, which would create the directory behind the link
            return
        os.makedirs(base, exist_ok=True)
        if os.path.islink(base) or os.lstat(base).st_uid != uid():
            return
        path = base + "/errors.jsonl"
        if os.path.lexists(path) and os.lstat(path).st_size >= ERRORS_BYTES:
            os.replace(path, path + ".1")
        line = json.dumps({"ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "hook": hook,
                           "error": kind.__name__ if kind else "", "at": at}, separators=(",", ":")) + "\n"
        # O_NOFOLLOW: no write through a planted link; O_NONBLOCK: a FIFO there fails instead of blocking.
        fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
        try:
            os.write(fd, line.encode("utf-8"))
        finally:
            os.close(fd)
    finally:
        os.umask(old)


def run_git(*args, timeout=3):
    """(exit code, stdout bytes) of a git command; (-1, b"") when git is missing or runs past the timeout,
    so a hung repository cannot use up the hook's own timeout. No stdin (a prompt cannot wait for input) and
    no fsmonitor (a configured daemon or hook program cannot start or stall the call)."""
    try:
        r = subprocess.run(("git", "-c", "core.fsmonitor=false") + args, stdin=subprocess.DEVNULL,
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return -1, b""
    return r.returncode, r.stdout


def git_dirs(cwd, timeout=3):
    """(toplevel, git dir, common dir) of the worktree that holds cwd, all absolute, from one git call; None
    outside a work tree. git prints the two dirs relative to cwd on releases before --path-format (2.31)."""
    code, out = run_git("-C", cwd, "rev-parse", "--show-toplevel", "--git-dir", "--git-common-dir", timeout=timeout)
    lines = out.splitlines() if code == 0 else []
    if len(lines) != 3:
        return None
    return tuple(os.path.abspath(os.path.join(cwd, os.fsdecode(p))) for p in lines)


def main_checkout(top, common):
    """The main checkout's directory when top is a linked worktree (git worktree add), else None. Only a
    common dir named .git counts, so a bare repository or a submodule (common dir under .git/modules) gives None."""
    if os.path.basename(common) != ".git":
        return None
    main = os.path.dirname(common)
    return main if os.path.isdir(main) and os.path.realpath(main) != os.path.realpath(top) else None
