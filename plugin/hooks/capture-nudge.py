#!/usr/bin/env python3
"""Stop hook: at the end of a long task, asks the agent to run session-retro; fails open. See docs/reference/hooks.md."""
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
    """(tool_use count, retro started, assistant text); a printed transcript or api-request-blob line has another type."""
    if not ('"tool_use"' in line or "session-retro" in line
            or (want_text and '"text"' in line and '"type":"assistant"' in line)):
        return 0, False, None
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
    # Undocumented: if a release drops it, a headless run gets one extra turn (stop_hook_active stops a second).
    if os.environ.get("CLAUDE_CODE_ENTRYPOINT", "").startswith("sdk-"):
        return 0

    data = _devos.read_input()
    if data.get("stop_hook_active") is True or "agent_id" in data:
        return 0

    # A non-empty list means the turn ended to wait, so the hook defers without touching the marker.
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

    # "<byte offset> <calls up to it> <calls at the last nudge or retro>"; an empty marker (older release) is spent.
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
    # One streaming pass: a transcript can run to hundreds of MB; a line without its newline is still being written.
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

    # background_tasks present and empty: the transcript guess below, for older releases, is not needed.
    if isinstance(tasks, list):
        launches, monitors = [], []

    # The mtime bound: a notification is not guaranteed, and a task that vanished would defer for the whole session.
    now = time.time()
    for task_id, out in launches:
        if task_id in finished:
            continue
        out = out[:-1] if out.endswith(".") else out
        # The path comes from tool output anyone can print, so "/tmp" must not defer.
        if out.startswith("/") and "/tasks/" in out[1:]:
            try:
                if now - os.stat(out).st_mtime < 1800:
                    return 0
            except OSError:
                pass  # the task output is gone, so it defers nothing

    # Only a Monitor's terminal notice carries <tool-use-id>; expiry may leave none, so the start time bounds the wait.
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
