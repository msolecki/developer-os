#!/bin/sh
# subagent-rules.py: gives a subagent that can change files rules/delegate.md as SubagentStart additionalContext.
# Run from anywhere: sh tests/subagent-rules.test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd)
HOOK=$here/../plugin/hooks/subagent-rules.py
ROOT=$here/../plugin
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
CLAUDE_CONFIG_DIR=$t/config; export CLAUDE_CONFIG_DIR  # never the user's own settings.json
mkdir -p "$t/home"; export HOME="$t/home" CLAUDE_PLUGIN_DATA="$t/data"
# A crash prints its traceback (T18): every hook run's stderr goes to $t/stderr, which must stay empty but for the
# case that crashes on purpose.
export DEVELOPER_OS_HOOK_TRACE=1
exec 3>&2 2>>"$t/stderr"
fails=0
run() { printf '{"hook_event_name":"SubagentStart","agent_id":"a1","agent_type":"%s"}' "$1" | CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK"; }
check() { if [ "$1" = "$2" ]; then echo "ok   $3"; else echo "FAIL $3 (got: $1)"; fails=$((fails+1)); fi; }
# context OUTPUT: the additionalContext of a SubagentStart output, or "none".
context() { printf '%s' "$1" | python3 -I -c 'import json, sys
try:
    o = json.load(sys.stdin)["hookSpecificOutput"]
    assert o["hookEventName"] == "SubagentStart"
    sys.stdout.write(o["additionalContext"])
except Exception:
    sys.stdout.write("none")'; }
rules=$(cat "$ROOT/rules/delegate.md")

check "$(context "$(run general-purpose)")" "$rules" "general-purpose gets delegate.md"
check "$(context "$(run developer-os:docs-writer)")" "$rules" "a writing developer-os agent gets it"
check "$(context "$(run other-plugin:fixer)")" "$rules" "another plugin's agent gets it"
check "$(context "$(run developer-os:no-such-agent)")" "$rules" "an unknown developer-os agent gets it"
check "$(run Explore | wc -c | tr -d ' ')" 0 "Explore: no output"
check "$(run Plan | wc -c | tr -d ' ')" 0 "Plan: no output"
check "$(run developer-os:scout | wc -c | tr -d ' ')" 0 "a read-only developer-os agent: no output"
check "$(run developer-os:research-analyst | wc -c | tr -d ' ')" 0 "an agent without Edit or Write: no output"
mkdir -p "$t/pr/agents" "$t/pr/rules"
cp "$ROOT/rules/delegate.md" "$t/pr/rules/"
printf -- '---\nname: x\ntools: Read\n---\n' > "$t/pr/x.md"
check "$(context "$(printf '{"agent_type":"developer-os:../x"}' | CLAUDE_PLUGIN_ROOT=$t/pr python3 -I "$HOOK")")" "$rules" \
  "a path-like agent name is never read as an agent file"
# An agent file whose tools name MultiEdit or NotebookEdit, or that lists them on later lines (a YAML block list) or
# not at all, gets the rules; an inline list without a write tool does not.
fake() { printf -- '---\nname: %s\n%b\n---\n' "$1" "$2" > "$t/pr/agents/$1.md"; }
fake multi 'tools: Read, MultiEdit'; fake notebook 'tools: Read, NotebookEdit'
fake block 'tools:\n  - Read\n  - Edit'; fake bare 'model: sonnet'; fake reader 'tools: Read, Grep'
for a in multi notebook block bare; do
  check "$(context "$(printf '{"agent_type":"developer-os:%s"}' "$a" | CLAUDE_PLUGIN_ROOT=$t/pr python3 -I "$HOOK")")" "$rules" \
    "an agent file with $a tools gets it"
done
check "$(printf '{"agent_type":"developer-os:reader"}' | CLAUDE_PLUGIN_ROOT=$t/pr python3 -I "$HOOK" | wc -c | tr -d ' ')" 0 \
  "an inline tools list without a write tool: no output"
check "$(printf '{"agent_type":"general-purpose"}' | DEVELOPER_OS_DELEGATE_RULES=off CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK" | wc -c | tr -d ' ')" 0 "opt-out: no output"

# The delegate_rules option in the user-level settings.json: false (JSON or string) turns the hook off; true, any
# other value, a project-level settings.json and the CLAUDE_PLUGIN_OPTION_ variable a project env could set do not.
# opt DIR VALUE: writes DIR/settings.json with the option set to the raw JSON VALUE.
opt() { mkdir -p "$1"; printf '{"pluginConfigs":{"developer-os@developer-os":{"options":{"delegate_rules":%s}}}}' "$2" > "$1/settings.json"; }
opt "$t/c-false" false; opt "$t/c-sfalse" '"false"'; opt "$t/c-true" true; opt "$t/c-junk" '[1]'
withcfg() { printf '{"agent_type":"general-purpose"}' | CLAUDE_CONFIG_DIR=$1 CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK"; }
check "$(withcfg "$t/c-false" | wc -c | tr -d ' ')" 0 "option false: no output"
check "$(withcfg "$t/c-sfalse" | wc -c | tr -d ' ')" 0 "option \"false\" (string): no output"
check "$(context "$(withcfg "$t/c-true")")" "$rules" "option true: rules given"
check "$(context "$(withcfg "$t/c-junk")")" "$rules" "option of another type: rules given"
mkdir -p "$t/c-bad"; printf '{"pluginConfigs":' > "$t/c-bad/settings.json"
check "$(context "$(withcfg "$t/c-bad")")" "$rules" "unreadable settings.json: rules given"
opt "$t/proj/.claude" false
check "$(context "$(cd "$t/proj" && withcfg "$t/config")")" "$rules" "a project-level settings.json is not read"
check "$(context "$(printf '{"agent_type":"general-purpose"}' | CLAUDE_PLUGIN_OPTION_DELEGATE_RULES=false CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK")")" \
  "$rules" "CLAUDE_PLUGIN_OPTION_DELEGATE_RULES is not read"
check "$(printf 'not json' | CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK" >/dev/null; echo "exit=$?")" "exit=0" "bad input: exit 0"

# Over CAP: nothing, rather than a cut rule set.
mkdir -p "$t/root/rules"
head -c 1300 /dev/zero | tr '\0' 'x' > "$t/root/rules/delegate.md"
check "$(printf '{"agent_type":"general-purpose"}' | CLAUDE_PLUGIN_ROOT=$t/root python3 -I "$HOOK" | wc -c | tr -d ' ')" 0 "delegate.md over the cap: no output"
check "$(cat "$t/stderr")" "" "no run so far printed to stderr (no crash)"
check "$(printf '{"agent_type":"general-purpose"}' | CLAUDE_PLUGIN_ROOT=$t/missing python3 -I "$HOOK"; echo "exit=$?")" "exit=0" "missing delegate.md: silent, exit 0"
check "$(grep -c '^FileNotFoundError' "$t/stderr")" 1 "missing delegate.md: the trace names the crash"
check "$(python3 -c 'import json, sys
e = json.loads(open(sys.argv[1]).read())
print(sorted(e), e["hook"], e["error"])' "$t/data/errors.jsonl")" "['at', 'error', 'hook', 'ts'] subagent-rules FileNotFoundError" \
  "missing delegate.md: one errors.jsonl line with the class"
exec 2>&3

size=$(wc -c < "$ROOT/rules/delegate.md" | tr -d ' ')
cap=$(sed -n 's/^CAP = //p' "$HOOK")
check "$([ "$size" -le "$cap" ] && echo yes)" yes "delegate.md ($size bytes) fits the hook's cap ($cap)"
[ "$fails" -eq 0 ] && echo PASS || { echo "$fails FAIL"; exit 1; }
