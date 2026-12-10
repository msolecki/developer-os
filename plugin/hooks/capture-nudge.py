#!/usr/bin/env python3
"""Stop hook: after DEVELOPER_OS_CAPTURE_NUDGE_MIN tool calls (default 30) since the session started or since
its last session-retro, at a turn that ends a task, asks the agent to run session-retro. It never prints
transcript content.

A turn ends a task when its last message carries the core status block (the "Not done" and "Needs you"
labels) and does not end in a question. A session-retro the user started by hand counts like a nudged one,
and the nudge re-arms after another DEVELOPER_OS_CAPTURE_NUDGE_MIN calls.

Fails open: every unexpected state exits 0, so a broken reminder never blocks a session.
Skips headless and SDK runs (claude -p sets CLAUDE_CODE_ENTRYPOINT=sdk-cli): nobody is there to answer,
and the hook input itself carries no non-interactive signal. CLAUDE_CODE_ENTRYPOINT is undocumented; if a
release drops it, a headless run gets one extra turn (stop_hook_active stops a second), not a loop.
"""
import json
import os
import re
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import _devos
except ImportError:
    sys.exit(0)

LAUNCH = re.compile(
    r'"tool_use_id":"([A-Za-z0-9_]+)","type":"tool_result","content":(?:\[\{"type":"text","text":)?'
    r'"(?:Async agent launched|Command running in background)(?:[^"\\]|\\.)*(?:output_file|written to): ([^ "\\]+)')
MONITOR = re.compile(
    r'"tool_use_id":"[A-Za-z0-9_]+","type":"tool_result","content":(?:\[\{"type":"text","text":)?"Monitor started \(task ')
MONITOR_FIELDS = re.compile(r'.*"tool_use_id":"([A-Za-z0-9_]*)","type":"tool_result".*"timestamp":"([0-9T:.Z-]*)"')
TYPED_RETRO = re.compile(r"<command-name>/(?:[A-Za-z0-9_-]+:)?session-retro</command-name>")
MARKER = re.compile(r"([0-9]{1,15}) ([0-9]{1,9}) ([0-9]{1,9})")


def is_retro(name):
    return isinstance(name, str) and (name == "session-retro" or name.endswith(":session-retro"))


def scan_line(line, want_text):
    """(tool_use count, session-retro started, assistant text or None) for one transcript line. Only an
    assistant message's tool_use blocks count; a tool_result that printed a transcript, or an api-request-blob
    line (a stored request body repeating earlier turns), has another top-level type. A typed /session-retro
    is a user prompt, never a tool_result that printed the command tag."""
    if not ('"tool_use"' in line or "session-retro" in line
            or (want_text and '"text"' in line and '"type":"assistant"' in line)):
        return 0, False, None  # skips the JSON parse on most lines
    try:
        entry = json.loads(line)
        content = entry["message"]["content"]
        kind = entry.get("type")
    except (ValueError, TypeError, KeyError, AttributeError):
        return 0, False, None
    if kind == "user":
        if isinstance(content, str):
            return 0, bool(TYPED_RETRO.search(content)), None
        if isinstance(content, list):
            texts = [c.get("text") for c in content if isinstance(c, dict) and c.get("type") == "text"]
            return 0, any(isinstance(t, str) and TYPED_RETRO.search(t) for t in texts), None
        return 0, False, None
    if kind != "assistant" or not isinstance(content, list):
        return 0, False, None
    n, retro, texts = 0, False, []
    for c in content:
        if not isinstance(c, dict):
            continue
        if c.get("type") == "tool_use":
            n += 1
            args = c.get("input")
            if c.get("name") == "Skill" and isinstance(args, dict) and is_retro(args.get("skill")):
                retro = True
        elif c.get("type") == "text" and isinstance(c.get("text"), str):
            texts.append(c["text"])
    text = "\n".join(texts) if want_text and texts else None
    return n, retro, text


def ends_task(text):
    """The core rules end a task with a status block; a message ending in a question waits for an answer."""
    if not isinstance(text, str) or "Not done" not in text or "Needs you" not in text:
        return False
    return not text.rstrip().rstrip("*_` \t").endswith("?")


def main():
    if _devos.off("DEVELOPER_OS_CAPTURE_NUDGE", "capture_nudge"):
        return 0
    if os.environ.get("CLAUDE_CODE_ENTRYPOINT", "").startswith("sdk-"):
        return 0

    data = _devos.read_input()
    if data.get("stop_hook_active") is True or "agent_id" in data:
        return 0

    # Gates that need only the input come before the transcript is opened. Newer Claude Code releases list
    # in-flight tasks in background_tasks and scheduled wakeups (/loop, CronCreate, ScheduleWakeup) in
    # session_crons, both present when its task registry is reachable: a non-empty list means the turn ended
    # to wait, so the hook defers without touching the marker.
    tasks, crons = data.get("background_tasks"), data.get("session_crons")
    if (isinstance(tasks, list) and tasks) or (isinstance(crons, list) and crons):
        return 0
    last = data.get("last_assistant_message")
    if isinstance(last, str) and not ends_task(last):
        return 0

    sid = _devos.field(data, "session_id")
    if not _devos.valid_sid(sid):
        return 0
    transcript = _devos.field(data, "transcript_path")
    if not os.path.isfile(transcript):
        return 0

    # The marker holds "<byte offset> <tool calls up to it> <tool calls at the last nudge or retro>", so a
    # later Stop reads only the new tail. An empty marker (an older release) means already nudged.
    marker = os.path.join(_devos.data_base(), "capture-nudge", sid)
    offset = n = base = 0
    if os.path.exists(marker):
        m = MARKER.fullmatch(_devos.read_regular(marker, 64, links=False).strip())
        if not m:
            return 0
        offset, n, base = (int(g) for g in m.groups())
        if os.path.getsize(transcript) < offset:
            offset = n = base = 0

    minimum = os.environ.get("DEVELOPER_OS_CAPTURE_NUDGE_MIN", "30")
    minimum = int(minimum) if minimum.isdigit() and minimum.isascii() else 30
    # One streaming pass over the unread tail: a transcript can run to hundreds of MB, and only the few
    # launch and Monitor lines are kept. A line without its newline is still being written and waits.
    want_text = not isinstance(last, str)
    retro_seen = False
    finished, launches, monitors = set(), [], []
    end = offset
    with open(transcript, "rb") as f:
        f.seek(offset)
        for raw in f:
            if not raw.endswith(b"\n"):
                break
            end += len(raw)
            line = raw.decode("utf-8", "replace")
            calls, retro, text = scan_line(line, want_text)
            n += calls
            if retro:
                base, retro_seen = n, True
            if text is not None:
                last = text
            finished.update(re.findall(r"<tool-use-id>([A-Za-z0-9_]+)</tool-use-id>", line))
            launches.extend(LAUNCH.findall(line))
            if MONITOR.search(line):
                monitors.append(line)

    # The marker directory must be ours and not a link, or another local user could steer the cleanup.
    def save(count_base):
        marker_dir = _devos.data_dir("capture-nudge")
        if not marker_dir:
            return False
        with open(marker_dir + "/" + sid, "w", encoding="utf-8") as f:
            f.write("%d %d %d\n" % (end, n, count_base))
        return True

    if n - base < minimum:
        # A retro started by hand spends the marker like a nudge, so the session is not asked twice.
        if retro_seen:
            save(base)
        return 0
    if not ends_task(last):
        return 0

    # background_tasks present and empty: the transcript guess below is not needed.
    if isinstance(tasks, list):
        launches, monitors = [], []

    # Older releases: defers, without spending the marker, while a background agent or command launched in
    # the scanned part of the session has no <task-notification> yet and its output file changed in the last
    # 30 minutes: the turn ended to wait for it. The mtime bound matters because a notification is not
    # guaranteed; without it, a task that vanished silently would suppress the nudge for the rest of the session.
    now = time.time()
    for task_id, out in launches:
        if task_id in finished:
            continue
        out = out[:-1] if out.endswith(".") else out
        # The path comes from tool output anyone can print: only an absolute path under the harness's
        # tasks/ directory is checked, so "/tmp" cannot defer.
        if out.startswith("/") and "/tasks/" in out[1:]:
            try:
                if now - os.stat(out).st_mtime < 1800:
                    return 0
            except OSError:
                pass  # the task output is gone, so it defers nothing

    # Also defers while a Monitor started in the last 30 minutes has no terminal notice. Event notices carry
    # only <task-id>; the terminal ones ("stream ended", "script failed") also carry <tool-use-id>, which is
    # what is matched. Expiry may leave no notice at all, so the start timestamp bounds the wait instead.
    # The bound is fixed, so a Monitor armed with a timeout over 30 minutes stops deferring after 30.
    # ISO timestamps in UTC compare as strings.
    cutoff = time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(now - 1800))
    for line in monitors:
        m = MONITOR_FIELDS.match(line)
        if m and m.group(2) > cutoff and m.group(1) not in finished:
            return 0

    if not save(n):
        return 0
    marker_dir = os.path.dirname(marker)
    for entry in os.scandir(marker_dir):
        try:
            if entry.is_file(follow_symlinks=False) and now - entry.stat(follow_symlinks=False).st_mtime >= 8 * 86400:
                os.remove(entry.path)
        except OSError:
            pass  # a file another session removed or holds; the next run prunes it

    # additionalContext, unlike exit 2 or decision "block", continues the turn without a hook error label.
    msg = ("developer-os: this session made %d tool calls. Run the developer-os:session-retro skill: "
           "propose the wrap-up to the user and apply only what they approve. If nothing qualifies, "
           "end your turn with no output." % n)
    sys.stdout.write(json.dumps({"hookSpecificOutput": {"hookEventName": "Stop", "additionalContext": msg}}))
    return 0


if __name__ == "__main__":
    try:
        code = main()
    except Exception:
        code = 0
        try:
            _devos.crashed("capture-nudge")
        except Exception:
            pass  # the crash record is best effort; the hook still fails open (D6)
    sys.exit(code)
