"""Helpers shared by the developer-os hooks; `python3 -I` leaves a hook's own directory off sys.path. See docs/reference/hooks.md."""
import json
import os
import re
import stat
import sys
import time

SID = re.compile(r"[A-Za-z0-9_-]{1,128}")


def read_input():
    """The hook input as a dict; anything that is not a JSON object gives {}."""
    try:
        data = json.loads(sys.stdin.buffer.read().decode("utf-8", "replace"))
    except ValueError:
        return {}
    return data if isinstance(data, dict) else {}


def field(data, key):
    v = data.get(key)
    return v if isinstance(v, str) else ""


def valid_sid(sid):
    return isinstance(sid, str) and SID.fullmatch(sid) is not None


def uid():
    """None on native Windows, where no directory passes owned_dir, so the hook state is off and the hooks still run."""
    getuid = getattr(os, "getuid", None)
    return getuid() if getuid else None


def owned_dir(path):
    st = os.lstat(path)
    u = uid()
    return u is not None and stat.S_ISDIR(st.st_mode) and st.st_uid == u


def data_base():
    """Per-user under TMPDIR, so a shared, root-owned /tmp is never the parent of the hook state."""
    u = uid()
    return os.environ.get("CLAUDE_PLUGIN_DATA") or "%s/developer-os-%s" % (os.environ.get("TMPDIR") or "/tmp",
                                                                            "nouid" if u is None else u)


def data_dir(name):
    """None unless it and its parent are this user's own directories, so another local user cannot steer the writes."""
    d = os.path.join(data_base(), name)
    old = os.umask(0o077)
    try:
        os.makedirs(d, exist_ok=True)
        return d if owned_dir(d) and owned_dir(os.path.dirname(d)) else None
    except OSError:
        return None
    finally:
        os.umask(old)


def prune(d, days=8):
    """Remove the regular files in d (links and directories stay) not modified for DAYS days; never raises."""
    now = time.time()
    try:
        for entry in os.scandir(d):
            try:
                if entry.is_file(follow_symlinks=False) and now - entry.stat(follow_symlinks=False).st_mtime >= days * 86400:
                    os.remove(entry.path)
            except OSError:
                pass  # a file another session removed or holds; the next run prunes it
    except OSError:
        pass  # no directory to prune: the caller's work is already done


def write_file(path, text):
    """Replace path with text, mode 0600, through a temporary file in the same directory: a reader never sees half a file,
    and a link planted at path is replaced, not written through (O_NOFOLLOW also refuses a planted temporary). May raise OSError."""
    tmp = "%s.%d.tmp" % (path, os.getpid())
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.remove(tmp)
        except OSError:
            pass  # already gone, or never created: nothing left to clean up
        raise


def emit_context(event, text, system_message=None):
    """Print the hook output that adds text to the model's context for the event (and, with system_message, shows the
    user a line); json.dumps defaults, so the bytes are the same for every hook."""
    out = {} if system_message is None else {"systemMessage": system_message}
    out["hookSpecificOutput"] = {"hookEventName": event, "additionalContext": text}
    sys.stdout.write(json.dumps(out))


def skill_started(entry, skill):
    """entry, one parsed transcript line, shows a run of SKILL: an assistant Skill call of it (also as `<plugin>:SKILL`) or a
    typed `/SKILL` command, whose user text starts with one of the two command tags; a tool result, a meta line, a
    compaction summary or prose that quotes either form is neither."""
    try:
        content = entry["message"]["content"]
        kind = entry.get("type")
    except (TypeError, KeyError, AttributeError):
        return False
    if kind == "user":
        if entry.get("isMeta") is True or entry.get("isCompactSummary") is True:
            return False
        if isinstance(content, list):
            content = "\n".join(c["text"] for c in content if isinstance(c, dict) and c.get("type") == "text"
                                and isinstance(c.get("text"), str))
        if not isinstance(content, str) or not content.lstrip().startswith(("<command-name>", "<command-message>")):
            return False
        return re.search(r"<command-name>/(?:[A-Za-z0-9_-]+:)?%s</command-name>" % re.escape(skill), content) is not None

    def named(n):
        return isinstance(n, str) and (n == skill or n.endswith(":" + skill))
    return kind == "assistant" and isinstance(content, list) and any(
        isinstance(c, dict) and c.get("type") == "tool_use" and c.get("name") == "Skill"
        and isinstance(c.get("input"), dict) and named(c["input"].get("skill")) for c in content)


def read_regular(path, size, links=True):
    """A FIFO or device would block open() until the hook timeout; links=False also refuses a symlink."""
    if not stat.S_ISREG((os.stat if links else os.lstat)(path).st_mode):
        raise OSError("not a regular file")
    with open(path, "rb") as f:
        return f.read(size).decode("utf-8", "replace")


SF_DATALESS = 0x40000000  # macOS st_flags bit of a file whose content is still in the cloud


def dataless(path):
    """PATH is a cloud placeholder (iCloud, Dropbox, OneDrive on macOS): opening it starts a download. May raise OSError."""
    return bool(getattr(os.lstat(path), "st_flags", 0) & SF_DATALESS)


def in_session_repo(d, cwd=None):
    """d lies inside the repository of the session's cwd (the hook's working directory unless given): a project `env`
    block can point CLAUDE_CONFIG_DIR there. Read from the `.git` entries, no git process."""
    try:
        here = cwd if isinstance(cwd, str) and os.path.isabs(cwd) and os.path.isdir(cwd) else os.getcwd()
        top = os.path.realpath(here)
        for _ in range(64):
            if os.path.lexists(os.path.join(top, ".git")):
                # Without case: a macOS volume ignores it, so `REPO/cfg` is `repo/cfg`.
                return (os.path.realpath(d) + os.sep).lower().startswith((top + os.sep).lower())
            up = os.path.dirname(top)
            if up == top:
                break
            top = up
    except (OSError, ValueError):
        pass  # a cwd that cannot be resolved names no repository: the directory counts as outside it (fail open)
    return False


BACKLOG_DEFAULT = ("docs/plans/backlog.md", "docs/plans/backlog-done.md")


def backlog_paths(root):
    """The backlog files of the project at root, lower case and relative to it: the two default names and the entries of
    the `Backlog:` lines of its AGENTS.md and CLAUDE.md (backticks and a leading `./` dropped; an absolute path or one
    with `..` is refused). The one reader of that rule: the guard, the state card and the plan reminder compare against it."""
    out = set(BACKLOG_DEFAULT)
    for name in ("AGENTS.md", "CLAUDE.md"):
        try:
            text = read_regular(os.path.join(root, name), 65536)
        except (OSError, ValueError):
            continue
        for line in re.findall(r"^Backlog:[ \t]*(.*)$", text, re.M):
            for q in line.split(","):
                p = q.strip().strip("`").strip().lower()
                p = p[2:] if p.startswith("./") else p
                if p and not p.startswith("/") and ".." not in p.split("/"):
                    out.add(p)
    return out


def _config_dir(cwd=None):
    """CLAUDE_CONFIG_DIR unless it lies inside the session's repository, else ~/.claude."""
    config = os.environ.get("CLAUDE_CONFIG_DIR")
    if config and not in_session_repo(config, cwd):
        return config
    return os.path.expanduser("~/.claude")


def _option(config, name="brain_vault"):
    # Not CLAUDE_PLUGIN_OPTION_*, which a project `env` block could set; it can still set CLAUDE_CONFIG_DIR.
    try:
        configs = json.loads(read_regular(os.path.join(config, "settings.json"), 1 << 20)).get("pluginConfigs") or {}
        for key, entry in configs.items():
            # An entry of a marketplace no longer used stays in the file, so one without the option is passed over.
            options = entry.get("options")
            if key.split("@")[0] == "developer-os" and isinstance(options, dict) and name in options:
                return options[name]
    except (OSError, ValueError, AttributeError):
        pass  # a missing or malformed settings.json means the option is unset
    return None


def off(env, name):
    """The env switch is `off` or the option is false (or "false")."""
    if os.environ.get(env) == "off":
        return True
    v = _option(_config_dir(), name)
    return v is False or (isinstance(v, str) and v.strip().lower() == "false")


def vault_path(cwd=None):
    """From the user-level settings.json, else the user-level CLAUDE.md, never from the project; cwd is the session's
    working directory when the hook input names one (in_session_repo), else the hook's own."""
    config = _config_dir(cwd)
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
    """Trace the exception being handled without changing the hook's output, never its message."""
    import traceback
    if os.environ.get("DEVELOPER_OS_HOOK_TRACE") == "1":
        sys.stderr.write(traceback.format_exc())
    if os.environ.get("DEVELOPER_OS_GUARD_LOG") == "off" or uid() is None:
        return
    kind, _, tb = sys.exc_info()
    frames = traceback.extract_tb(tb)
    at = "%s:%s" % (os.path.basename(frames[-1].filename), frames[-1].lineno) if frames else ""
    append_line("", "errors.jsonl", json.dumps({"ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "hook": hook,
                "error": kind.__name__ if kind else "", "at": at}, separators=(",", ":")) + "\n", ERRORS_BYTES)


def append_line(sub, name, line, limit):
    """Append line to <data base>/<sub>/<name> (sub "" is the base itself), rotated to <name>.1 at limit bytes. Nothing is
    written unless the base and sub are this user's own directories and no links; may raise OSError."""
    if uid() is None:
        return
    base = data_base()
    d = os.path.join(base, sub) if sub else base
    old = os.umask(0o077)
    try:
        if os.path.islink(base):  # before makedirs, which would create the directory behind the link
            return
        os.makedirs(d, exist_ok=True)
        for p in (d, base):
            if os.path.islink(p) or os.lstat(p).st_uid != uid():
                return
        path = os.path.join(d, name)
        if os.path.lexists(path) and os.lstat(path).st_size >= limit:
            os.replace(path, path + ".1")
        # O_NOFOLLOW: no write through a planted link; O_NONBLOCK: a FIFO there fails instead of blocking.
        fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
        try:
            os.write(fd, line.encode("utf-8"))
        finally:
            os.close(fd)
    finally:
        os.umask(old)


def run_git(*args, timeout=3):
    """No stdin and no fsmonitor, so neither a prompt nor a configured daemon can stall the hook. The repository's
    config cannot start a program through a signature check or, in a partial clone, a fetch of a missing object."""
    import subprocess  # here, not at the top: a hook that never runs git skips about 8-10 ms of import
    try:
        # An empty GIT_ALLOW_PROTOCOL also covers a git without GIT_NO_LAZY_FETCH, and no protocol.* config lifts it.
        r = subprocess.run(("git", "-c", "core.fsmonitor=false", "-c", "log.showSignature=false") + args,
                           stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=timeout,
                           env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL=""))
    except (OSError, subprocess.TimeoutExpired):
        return -1, b""
    return r.returncode, r.stdout


def git_dirs(cwd, timeout=3):
    """(toplevel, git dir, common dir), absolute; git before 2.31 (--path-format) prints the dirs relative to cwd."""
    code, out = run_git("-C", cwd, "rev-parse", "--show-toplevel", "--git-dir", "--git-common-dir", timeout=timeout)
    lines = out.splitlines() if code == 0 else []
    if len(lines) != 3:
        return None
    return tuple(os.path.abspath(os.path.join(cwd, os.fsdecode(p))) for p in lines)


ABSENT = "no file has exactly that name"


def exact(top, path):
    """"" when every part of PATH (relative to TOP) exists under exactly that name and is no symlink, else why not;
    ABSENT only when nothing opens under the missing name. A volume that folds names also opens `docs/plan\u017f` as
    docs/plans, a link included, and git's `icase` folds ASCII only."""
    at = top
    for part in path.split("/"):
        try:
            if part not in os.listdir(at):
                there = os.path.lexists(os.path.join(at, part))
                return "another name that the volume reads as this one is there" if there else ABSENT
        except OSError:
            return "it cannot be read"
        at = os.path.join(at, part)
        if os.path.islink(at):
            return "it is reached through a symlink"
    return ""


def foreign(top, path, git=run_git):
    """Why the file or directory PATH (relative to TOP) may have come with the repository, "" when it did not."""
    why = exact(top, path)
    if why:
        return why
    code = git("-C", top, "ls-files", "--error-unmatch", "--", ":(top,icase,literal)" + path)[0]
    if code == 0:
        return "git tracks it"
    if code != 1:
        return "git cannot say whether it is tracked"
    # 128 for a path inside a submodule, which the outer repository's ls-files does not list.
    return "" if git("-C", top, "check-ignore", "-q", "--", path)[0] in (0, 1) else "it lies inside a submodule"


def main_checkout(top, common):
    """The main checkout when top is a linked worktree; a bare repository or submodule (no .git common dir) gives None."""
    if os.path.basename(common) != ".git":
        return None
    main = os.path.dirname(common)
    return main if os.path.isdir(main) and os.path.realpath(main) != os.path.realpath(top) else None
