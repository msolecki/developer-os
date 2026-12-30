#!/bin/sh
# Tests scripts/check-budget.py, which the Session budget stage of scripts/check.sh runs (D10): each SessionStart
# output under its own cap, each agent description at most AGENT_CAP characters, and the printed budget line.
# Run from the repository root: sh tests/check-budget.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
script=$(cd "$(dirname "$0")/.." && pwd)/scripts/check-budget.py

base() {
  rm -rf "$T/plugin" && mkdir -p "$T/plugin/rules" "$T/plugin/hooks" "$T/plugin/agents" "$T/plugin/skills/a" "$T/plugin/skills/b"
  printf 'core\n' > "$T/plugin/rules/core.md"
  printf 'parallel\n' > "$T/plugin/rules/parallel.md"
  printf 'CAP = 1800\n' > "$T/plugin/hooks/parallel-rules.py"
  printf 'CAP = 1024\n' > "$T/plugin/hooks/state-card.py"
  printf 'CAP, MAX_NOTES = 3000, 25\n' > "$T/plugin/hooks/brain-index.py"
  printf 'delegate\n' > "$T/plugin/rules/delegate.md"
  printf 'CAP = 1200\n' > "$T/plugin/hooks/subagent-rules.py"
  printf 'CAP = 1000\n' > "$T/plugin/hooks/notices.py"
  mkdir -p "$T/plugin/output-styles"
  printf 'style\n' > "$T/plugin/output-styles/a.md"
  printf 'longer style\n' > "$T/plugin/output-styles/b.md"
  printf -- '---\nname: scout\ndescription: Find facts.\ntools: Read\n---\n' > "$T/plugin/agents/scout.md"
  printf -- "---\nname: a\ndescription: 'It''s ten.'\n---\n" > "$T/plugin/skills/a/SKILL.md"
  printf -- '---\nname: b\ndescription: Hidden skill.\ndisable-model-invocation: true\n---\n' > "$T/plugin/skills/b/SKILL.md"
}
# expect NAME WANT(pass|fail) TEXT: runs the script on the fixture, then resets it.
expect() {
  out=$(python3 "$script" "$T" ${warn:-} 2>&1) && got=pass || got=fail
  case $out in *"$3"*) ;; *) got="$got without '$3'" ;; esac
  if [ "$got" = "$2" ]; then echo "ok   check-budget: $1"; else echo "FAIL check-budget: $1: expected $2, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
  base
}
long() { python3 -c "import sys; print('x' * int(sys.argv[1]))" "$1"; }

base
# 5 + 1800 + 1024 + 3000 (state card and brain index on compact) + 1000 notices + 13 (the longest output style)
# + 9 + 11 descriptions + 19 (`- developer-os:a: ` and the newline) + 37 (the agent's name and tool list); the hidden
# skill is not counted.
expect "the base fixture passes and prints the budget" pass "budget: a session loads at most 6918 characters, about 1729 tokens"
expect "notices and the longest output style are counted" pass "notices <= 1000, output style <= 13,"
expect "listing names and agent tool lists are counted" pass "listing names and agent tools 56, workflow entries 0"
mkdir -p "$T/plugin/workflows"
printf "export const meta = {\n  name: 'wf',\n  description: 'Does it.',\n  whenToUse: 'When asked',\n  phases: [\n    { title: 'A' },\n  ],\n}\n" > "$T/plugin/workflows/w.js"
expect "a workflow's listing entry is counted" pass "a session loads at most 6959 characters"
mkdir -p "$T/plugin/workflows"
printf 'export const meta = {\n  name: "wf",\n}\n' > "$T/plugin/workflows/w.js"
expect "a workflow whose meta cannot be read fails" fail "size: plugin/workflows/w.js: no one-line name and description in meta"
printf 'LIMIT = 10\n' > "$T/plugin/hooks/notices.py"
expect "notices.py without CAP fails" fail "size: plugin/hooks/notices.py: no module-level CAP"
warn="--skill-warn 8"
expect "skill descriptions over --skill-warn warn and still pass" pass "warning: budget: skill descriptions total 9 characters, over 8"
warn="--skill-warn 9"
out=$(python3 "$script" "$T" $warn 2>&1)
case $out in *warning*) echo "FAIL check-budget: a total equal to --skill-warn warns" >&2; failed=1 ;; *) echo "ok   check-budget: a total equal to --skill-warn does not warn" ;; esac
warn=
# R-34: one threshold for the same total, 90% of the 12000 cap, which scripts/check.sh warns at too.
printf -- '---\nname: a\ndescription: %s\n---\n' "$(long 10800)" > "$T/plugin/skills/a/SKILL.md"
out=$(python3 "$script" "$T" 2>&1)
case $out in *warning*) echo "FAIL check-budget: a total of 10800 warns by default" >&2; failed=1 ;; *) echo "ok   check-budget: a total of 10800 does not warn by default" ;; esac
printf -- '---\nname: a\ndescription: %s\n---\n' "$(long 10801)" > "$T/plugin/skills/a/SKILL.md"
expect "a total of 10801 warns by default" pass "warning: budget: skill descriptions total 10801 characters, over 10800"
long 7101 > "$T/plugin/rules/core.md"
expect "core.md over 7100 bytes fails" fail "size: plugin/rules/core.md: 7102 bytes, limit 7100"
long 1800 > "$T/plugin/rules/parallel.md"
expect "parallel.md over its hook cap fails" fail "size: plugin/rules/parallel.md: 1801 bytes, parallel-rules.py cap 1800"
long 1200 > "$T/plugin/rules/delegate.md"
expect "delegate.md over its hook cap fails" fail "size: plugin/rules/delegate.md: 1201 bytes, subagent-rules.py cap 1200"
printf 'CAP = 2000\n' > "$T/plugin/hooks/state-card.py"
expect "a state-card cap of 2000 passes: each hook has its own 10000" pass ""
printf 'CAP = 10001\n' > "$T/plugin/hooks/state-card.py"
expect "a state-card cap over 10000 fails" fail "size: plugin/hooks/state-card.py: CAP 10001 is over"
printf 'CAP, MAX_NOTES = 12000, 25\n' > "$T/plugin/hooks/brain-index.py"
expect "a tuple-assigned brain-index cap over 10000 fails" fail "size: plugin/hooks/brain-index.py: CAP 12000"
printf 'LIMIT = 10\n' > "$T/plugin/hooks/state-card.py"
expect "a hook without CAP fails" fail "size: plugin/hooks/state-card.py: no module-level CAP"
printf -- '---\nname: scout\ndescription: %s\n---\n' "$(long 500)" > "$T/plugin/agents/scout.md"
expect "a 500-character agent description fails" fail "size: plugin/agents/scout.md: description is 500 characters, limit 450"
printf -- '---\nname: scout\ndescription: >\n  Folded.\n---\n' > "$T/plugin/agents/scout.md"
expect "a folded description fails" fail "size: plugin/agents/scout.md: description is not on one line"

[ "$failed" -eq 0 ] && echo "check-budget: all passed"
exit "$failed"
