#!/usr/bin/env python3
"""PreToolUse guard for Bash, Monitor, PowerShell, Edit, Write, MultiEdit, NotebookEdit and WebFetch: the rules are
in guard_core.py. On PostToolUse and PostToolUseFailure of the same tools it only marks an asked call as run (ran()).

Python never caches the bytecode of the script it runs, and this hook runs before nearly every tool call, so this
file only imports guard_core (whose bytecode is cached in __pycache__) and runs it. The hook directory is put on
sys.path by hand, since `python3 -I` leaves the script's own directory out. Fail-open: an import or run error
prints nothing on stdout and exits 0, so the normal permission flow applies; crashed() leaves a trace of it.
"""
import os
import sys

ERRORS_BYTES = 1 << 16


def crashed(hook):
    """Leave a trace of the exception being handled without changing the decision. DEVELOPER_OS_HOOK_TRACE=1 prints
    the traceback to stderr, so a test can tell a crash from a silent pass. One line is appended to
    `${CLAUDE_PLUGIN_DATA}/errors.jsonl`: time, hook, exception class and the file and line of the innermost frame,
    never the message, which can carry the command or a path. The directory must be the user's own, with no
    symlink; at ERRORS_BYTES the file moves to `errors.jsonl.1`. DEVELOPER_OS_GUARD_LOG=off disables the file."""
    import json
    import time
    import traceback
    if os.environ.get("DEVELOPER_OS_HOOK_TRACE") == "1":
        sys.stderr.write(traceback.format_exc())
    if os.environ.get("DEVELOPER_OS_GUARD_LOG") == "off":
        return
    kind, _, tb = sys.exc_info()
    frames = traceback.extract_tb(tb)
    at = "%s:%s" % (os.path.basename(frames[-1].filename), frames[-1].lineno) if frames else ""
    getuid = getattr(os, "getuid", None)  # _devos.uid() inline: no user id (native Windows) leaves no trace file
    if not getuid:
        return
    base = os.environ.get("CLAUDE_PLUGIN_DATA") or "%s/developer-os-%d" % (os.environ.get("TMPDIR") or "/tmp", getuid())
    old = os.umask(0o077)
    try:
        if os.path.islink(base):  # before makedirs, which would create the directory behind the link
            return
        os.makedirs(base, exist_ok=True)
        if os.path.islink(base) or os.lstat(base).st_uid != getuid():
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


TAIL = 1 << 16  # bytes at the end of the ask log searched for the ask a `ran` line answers
POST = ("PostToolUse", "PostToolUseFailure")


def ran(raw):
    """PostToolUse and PostToolUseFailure: when this call's tool_use_id was logged as an ask (guard_core.log() writes
    its sha256 prefix as `id`), append `{"ts", "ran": <same hash>}` to the ask log, so an approved ask can be told
    from a refused one; a failure counts too, since the user approved the call before it failed. Returns False when
    the input is no such event, so the guard checks it. Prints nothing. Only the last TAIL bytes of the log are
    searched: the ask was written right before the call. Same checks as log(): the user's own directories, no symlink,
    O_NOFOLLOW and O_NONBLOCK; DEVELOPER_OS_GUARD_LOG=off disables it."""
    import json
    try:
        data = json.loads(raw.decode("utf-8", "replace"))
    except ValueError:
        return False  # no event to route: the guard decides, as for any input
    if not (isinstance(data, dict) and data.get("hook_event_name") in POST):
        return False
    tid = data.get("tool_use_id")
    if os.environ.get("DEVELOPER_OS_GUARD_LOG") == "off" or not (isinstance(tid, str) and tid):
        return True
    import hashlib
    import time
    h = hashlib.sha256(tid.encode("utf-8", "replace")).hexdigest()[:16]
    getuid = getattr(os, "getuid", None)  # _devos.uid() inline: no user id (native Windows), no ask log
    if not getuid:
        return True
    base = os.environ.get("CLAUDE_PLUGIN_DATA") or "%s/developer-os-%d" % (os.environ.get("TMPDIR") or "/tmp", getuid())
    path = base + "/guard/asks.jsonl"
    for p in (base, base + "/guard", path):
        if not os.path.lexists(p) or os.path.islink(p) or os.lstat(p).st_uid != getuid():
            return True
    fd = os.open(path, os.O_RDWR | os.O_APPEND | os.O_NOFOLLOW | os.O_NONBLOCK)
    try:
        st = os.fstat(fd)
        if (st.st_mode & 0o170000) != 0o100000:  # a regular file only (stat.S_ISREG without the import)
            return True
        size = st.st_size
        os.lseek(fd, max(0, size - TAIL), os.SEEK_SET)
        if ('"id":"%s"' % h).encode() not in os.read(fd, TAIL):
            return True
        line = json.dumps({"ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "ran": h}, separators=(",", ":"))
        os.write(fd, (line + "\n").encode("utf-8"))
    finally:
        os.close(fd)
    return True


if __name__ == "__main__":
    try:
        raw = sys.stdin.buffer.read()
        # The substring test only spares the PreToolUse path a parse; ran() decides on the parsed hook_event_name, so
        # a command that mentions the name still reaches the guard.
        if b'"PostToolUse' in raw and ran(raw):
            sys.exit(0)
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import guard_core
        guard_core.RAW.append(raw)
        guard_core.main()
    except Exception:
        try:
            crashed("guard")
        except Exception:
            pass
    sys.exit(0)
