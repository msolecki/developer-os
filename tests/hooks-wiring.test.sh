#!/bin/sh
# plugin/hooks/hooks.json routes every tool a hook checks to it: the guard sees each tool that runs a shell command,
# writes a file or fetches a URL, patterns.py each edit tool, brain-nudge.py each Agent or Workflow dispatch, and
# subagent-rules.py every SubagentStart; each hook
# switch read through _devos.off is a boolean userConfig option in plugin/.claude-plugin/plugin.json.
# Run from anywhere: sh tests/hooks-wiring.test.sh
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh" || exit 1
python3 -I -c 'import json, sys
hooks = json.load(open(sys.argv[1]))["hooks"]
def tools(event, script):
    out = set()
    for h in hooks.get(event, []):
        if any(script in c.get("command", "") for c in h["hooks"]):
            out |= set(h.get("matcher", "*").split("|"))
    return out
fails = 0
ROWS = (
        ("PreToolUse", "guard.py", {"Bash", "Monitor", "PowerShell", "Edit", "Write", "MultiEdit", "NotebookEdit", "WebFetch"}),
        ("PostToolUse", "patterns.py", {"Edit", "Write", "MultiEdit", "NotebookEdit"}),
        # Agent was Task in older Claude Code releases (#215).
        ("PreToolUse", "brain-nudge.py", {"Agent", "Task", "Workflow"}),
        ("SubagentStart", "subagent-rules.py", {"*"}),
        # A forked session may run lanes, so it gets the parallel rules as well as the state card.
        ("SessionStart", "parallel-rules.py", {"startup", "clear", "compact", "resume", "fork"}),
        ("SessionStart", "state-card.py", {"compact", "resume", "fork"}),
        # TEST-12: the notices run on a fresh start only; the brain index also after a clear or a compaction.
        ("SessionStart", "notices.py", {"startup"}),
        ("SessionStart", "brain-index.py", {"startup", "clear", "compact"}),
        ("PostToolUseFailure", "repeat-failure.py", {"*"}),
        ("Stop", "capture-nudge.py", {"*"}))
for event, script, need in ROWS:
    missing = need - tools(event, script)
    if missing:
        fails += 1
        print("FAIL %s %s lacks %s" % (event, script, " ".join(sorted(missing))))
    else:
        print("ok   %s %s matches %s" % (event, script, " ".join(sorted(need))))
# A hook script that hooks.json runs but no row names would have its matcher unpinned.
import re
named = {r[1] for r in ROWS}
for event, entries in sorted(hooks.items()):
    for h in entries:
        for c in h["hooks"]:
            for script in re.findall(r"/hooks/([A-Za-z0-9_-]+\.py)", c.get("command", "")):
                if script not in named:
                    fails += 1
                    print("FAIL %s runs %s, which no row of the wiring table names" % (event, script))
# The guard decides before a call only: it has no entry on an event after the call.
for event in hooks:
    if event != "PreToolUse" and tools(event, "guard.py"):
        fails += 1
        print("FAIL %s runs guard.py" % event)
# Every hook switch read with _devos.off is a boolean userConfig option in plugin.json, on by default, and
# every boolean option is read by a hook.
import glob, os, re
root = os.path.dirname(os.path.dirname(sys.argv[1]))
options = json.load(open(os.path.join(root, ".claude-plugin", "plugin.json"))).get("userConfig", {})
read = set()
for f in glob.glob(os.path.join(root, "hooks", "*.py")):
    read |= set(re.findall(r"_devos\.off\(\"DEVELOPER_OS_[A-Z_]+\", \"([a-z_]+)\"\)", open(f).read()))
declared = {k for k, v in options.items() if v.get("type") == "boolean"}
for name in sorted(read | declared):
    v = options.get(name, {})
    if name in read and name in declared and v.get("default") is True:
        print("ok   option %s declared, on by default, and read" % name)
    else:
        fails += 1
        print("FAIL option %s: read=%s declared=%s default=%r" % (name, name in read, name in declared, v.get("default")))
if not read:
    fails += 1
    print("FAIL no hook reads a switch with _devos.off")
print("PASS" if not fails else "FAIL")
sys.exit(1 if fails else 0)' "$here/../plugin/hooks/hooks.json"
