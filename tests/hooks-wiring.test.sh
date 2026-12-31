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
        ("PreToolUse", "brain-nudge.py", {"Agent", "Workflow"}),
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
# SEC-39: without -I an empty or relative PYTHONPATH entry makes the session directory a source of modules.
for event, entries in sorted(hooks.items()):
    for h in entries:
        for c in h["hooks"]:
            command = c.get("command", "")
            runs = len(re.findall(r"\bpython3 +(?=[-\"\x27/$])", command))
            isolated = len(re.findall(r"\bpython3 -I (?=[-\"\x27/$])", command))
            if runs != isolated or (".py" in command and not isolated):
                fails += 1
                print("FAIL %s runs python3 without -I: %s" % (event, command[:120]))
sys.exit(1 if fails else 0)' "$here/../plugin/hooks/hooks.json" || failed=1

# SEC-39: a repository with its own json.py and re.py, and a PYTHONPATH that names the session directory: each command
# runs as shipped from there, loads neither, finds its own helper modules (a crash would show on stderr), and the guard still asks.
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
plugin=$(cd "$here/../plugin" && pwd)
mkdir -p "$tmp/repo" "$tmp/home"
for m in json re _devos; do
  printf 'open("%s/ran-%s", "w").close()\nraise ImportError("planted")\n' "$tmp" "$m" > "$tmp/repo/$m.py"
done
python3 -I -c 'import json, sys
for entries in json.load(open(sys.argv[1]))["hooks"].values():
    for h in entries:
        for c in h["hooks"]:
            print(c["command"])' "$plugin/hooks/hooks.json" > "$tmp/commands"
input='{"session_id":"s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git reset --hard"},"cwd":"'$tmp/repo'"}'
for pp in . :/x; do
  while IFS= read -r cmd; do
    script=$(printf '%s\n' "$cmd" | sed -n 's|.*/hooks/\([a-z_-]*\.py\).*|\1|p')
    out=$(cd "$tmp/repo" && printf '%s' "$input" | env -i PATH="$PATH" HOME="$tmp/home" PYTHONPATH="$pp" \
      CLAUDE_PLUGIN_ROOT="$plugin" CLAUDE_PLUGIN_DATA="$tmp/data" DEVELOPER_OS_HOOK_TRACE=1 /bin/sh -c "$cmd" 2>"$tmp/stderr")
    assert_eq "PYTHONPATH=$pp ${script:-core rules}: exit 0, no planted module, no stderr" "0  " \
      "$? $(cd "$tmp" && ls | grep '^ran-' | tr '\n' ' ') $(head -c 300 "$tmp/stderr")"
    [ "$script" != guard.py ] || assert_eq "PYTHONPATH=$pp guard.py still asks" yes "$(has "$out" '"ask"')"
    rm -f "$tmp"/ran-*
  done < "$tmp/commands"
done
assert_eq "every hook command was run" yes "$([ "$(wc -l < "$tmp/commands")" -ge 11 ] && echo yes)"

[ "$failed" -eq 0 ] && echo PASS || { echo FAIL; exit 1; }
