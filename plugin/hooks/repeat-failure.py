#!/usr/bin/env python3
"""PostToolUseFailure hook: on every third failure of the same tool call in a session, tells the agent to
stop retrying it unchanged and diagnose the cause. A model that keeps calling the same failing tool is
the commonest runaway loop; a rule loaded at session start does not fire at the moment it happens.

The same call means the same tool name and input (for Bash, the command alone) from the same agent. A
failure more than 10 minutes after the previous one of that call starts the count again, so a test run
that is red now and then during the work is not a loop. A success does not reset the count (that would
need a hook on every call), so a red-green-red test run inside the window still counts; the message
leaves that case to the agent ("if nothing changed between the runs"). It fires at every third failure of a
run (3, 6, 9...), from the sixth on telling the agent to stop and ask the user, and gives no decision: the
call has already failed. Entries whose last failure is older than the window are dropped on each write.

Fails open: every unexpected state exits 0 with no output.
"""
import hashlib
import json
import os
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import _devos
except ImportError:
    sys.exit(0)

LIMIT = 3
WINDOW = 600  # seconds between failures that still count as one run


def main():
    if _devos.off("DEVELOPER_OS_REPEAT_FAILURE", "repeat_failure"):
        return 0
    data = _devos.read_input()
    if data.get("is_interrupt") is True:
        return 0
    sid = data.get("session_id")
    tool = data.get("tool_name")
    args = data.get("tool_input")
    if not (_devos.valid_sid(sid) and isinstance(tool, str) and isinstance(args, dict)):
        return 0
    if tool == "Bash":
        args = args.get("command")  # the description changes between otherwise identical retries
    key = json.dumps([data.get("agent_id") or "", tool, args], sort_keys=True)
    key = hashlib.sha256(key.encode("utf-8", "replace")).hexdigest()[:16]

    state_dir = _devos.data_dir("repeat-failure")
    if not state_dir:
        return 0
    path = state_dir + "/" + sid
    if os.path.islink(path):
        return 0
    # A corrupt file (a writer killed by the timeout) restarts the counts instead of disabling the hook.
    # Parallel failures can lose an increment or fire twice; both are harmless, so there is no lock.
    counts = {}
    try:
        with open(path, encoding="utf-8") as f:
            counts = json.load(f)
    except (OSError, ValueError):
        pass  # no file or a corrupt one: start from empty counts
    if not isinstance(counts, dict):
        counts = {}
    now = time.time()
    prev = counts.get(key)
    # [count, time of the last failure]; anything else (an old or corrupt entry) starts a new run.
    fresh = (isinstance(prev, list) and len(prev) == 2 and isinstance(prev[0], int) and prev[0] > 0
             and isinstance(prev[1], (int, float)) and now - prev[1] <= WINDOW)
    n = prev[0] + 1 if fresh else 1
    # Only entries still inside the window can count again, so the rest are dropped and the file stays small.
    counts = {k: v for k, v in counts.items()
              if isinstance(v, list) and len(v) == 2 and isinstance(v[1], (int, float)) and now - v[1] <= WINDOW}
    counts[key] = [n, now]
    # Written to a temp file and renamed, so a reader never sees a half-written file.
    tmp = "%s.%d.tmp" % (path, os.getpid())
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(counts, f)
    os.replace(tmp, path)

    for entry in os.scandir(state_dir):
        try:
            if entry.is_file(follow_symlinks=False) and now - entry.stat(follow_symlinks=False).st_mtime >= 8 * 86400:
                os.remove(entry.path)
        except OSError:
            pass  # a file another session removed or holds; the next run prunes it

    if n % LIMIT:
        return 0
    if n < 2 * LIMIT:
        msg = ("developer-os: this exact %s call has failed %d times, each within 10 minutes of the last. If nothing "
               "changed between the runs, do not run it again unchanged: read the error, find the cause, then change "
               "the approach or ask the user." % (tool, n))
    else:
        msg = ("developer-os: this exact %s call has now failed %d times, each within 10 minutes of the last. "
               "Retrying has not worked: stop and ask the user, with the error and what you tried." % (tool, n))
    sys.stdout.write(json.dumps({"hookSpecificOutput": {"hookEventName": "PostToolUseFailure", "additionalContext": msg}}))
    return 0


if __name__ == "__main__":
    try:
        code = main()
    except Exception:
        code = 0
        try:
            _devos.crashed("repeat-failure")
        except Exception:
            pass  # the crash record is best effort; the hook still fails open (D6)
    sys.exit(code)
