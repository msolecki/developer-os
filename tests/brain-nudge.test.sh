#!/bin/sh
# Tests for plugin/hooks/brain-nudge.py and the plan trigger in plugin/hooks/patterns.py, with synthetic hook input
# and transcripts (#215). Run from anywhere: sh tests/brain-nudge.test.sh
hooks="$(cd "$(dirname "$0")/.." && pwd)/plugin/hooks"
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1

mkdir -p "$tmp/vault" "$tmp/cfg" "$tmp/nocfg" "$tmp/home" "$tmp/off" "$tmp/work/app/docs/plans"
printf 'Brain vault: %s\n' "$tmp/vault" > "$tmp/cfg/CLAUDE.md"
printf 'Brain vault: %s\n' "$tmp/vault" > "$tmp/off/CLAUDE.md"
printf '{"pluginConfigs":{"developer-os@x":{"options":{"brain_index":false}}}}' > "$tmp/off/settings.json"

# check NAME GOT WANT
check() { assert_eq "$1" "$3" "$2"; }
# json SESSION TRANSCRIPT TOOL [EXTRA]: hook input for TOOL; EXTRA is raw JSON members appended to the object.
json() {
  printf '{"session_id":"%s","transcript_path":"%s","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"%s","tool_input":{}%s}' \
    "$1" "$2" "$tmp/work/app" "$3" "${4:-}"
}
# plan SESSION TRANSCRIPT PATH: PostToolUse input of a Write of PATH under the project.
plan() {
  printf '{"session_id":"%s","transcript_path":"%s","cwd":"%s","hook_event_name":"PostToolUse","tool_name":"Write","tool_input":{"file_path":"%s/%s","content":"# Plan"},"tool_use_id":"t1"%s}' \
    "$1" "$2" "$tmp/work/app" "$tmp/work/app" "$3" "${4:-}"
}
# run HOOK JSON [ENV=VALUE...]: sets $r to "fire" (additionalContext naming brain-search), "silent", or what went wrong.
run() {
  h=$1 j=$2
  shift 2
  out=$(printf '%s' "$j" | env -i PATH="$PATH" HOME="$tmp/home" CLAUDE_PLUGIN_DATA="$tmp/data" CLAUDE_CONFIG_DIR="$tmp/cfg" \
    DEVELOPER_OS_HOOK_TRACE=1 "$@" python3 "$hooks/$h" 2>"$tmp/stderr")
  code=$?
  if [ -s "$tmp/stderr" ]; then r="stderr $(head -c 300 "$tmp/stderr")"
  elif [ "$code" -ne 0 ]; then r="exit $code"
  elif [ -z "$out" ]; then r=silent
  else case $out in *'"additionalContext": "developer-os: '*'developer-os:brain-search skill'*) r=fire ;; *) r="output $out" ;; esac
  fi
}

: > "$tmp/empty.jsonl"
printf '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"Skill","input":{"skill":"developer-os:brain-search","args":"csp"}}]}}\n' > "$tmp/searched.jsonl"
printf '{"type":"user","message":{"content":"<command-name>/brain-search</command-name>"}}\n' > "$tmp/typed.jsonl"
printf '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1","content":"{\\"skill\\":\\"brain-search\\"}"}]}}\n' > "$tmp/quoted.jsonl"
printf '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1","content":"x <command-name>/brain-search</command-name> y"}]}}\n' > "$tmp/quoted-cmd.jsonl"
printf '{"type":"user","message":{"content":[{"type":"text","text":"<command-message>brain-search</command-message>\\n<command-name>/developer-os:brain-search</command-name>"}]}}\n' > "$tmp/typed-list.jsonl"

run brain-nudge.py "$(json a1 "$tmp/empty.jsonl" Agent)"
check "Agent dispatch without a brain-search: reminder" "$r" fire
case $out in *permissionDecision*) v=no ;; *'"hookEventName": "PreToolUse"'*) v=yes ;; *) v=no ;; esac
check "the reminder is PreToolUse context, no permission decision" "$v" yes
# HOOKS-21: the text reaches the model with the dispatch's result, so it asks for what is still possible then.
case $out in *'skill now on the libraries'*'pass the ones that bear on the work to agents still running and into later briefs'*) v=yes ;; *) v=no ;; esac
check "the reminder asks to run it now and to pass the notes on to running and later agents" "$v" yes
[ -f "$tmp/data/brain-nudge/a1" ] && v=yes || v=no
check "marker written" "$v" yes
run brain-nudge.py "$(json a1 "$tmp/empty.jsonl" Agent)"
check "second dispatch in the same session: silent" "$r" silent
run brain-nudge.py "$(json a2 "$tmp/empty.jsonl" Workflow)"
check "Workflow run: reminder" "$r" fire
run brain-nudge.py "$(json a3 "$tmp/empty.jsonl" Task)"
check "Task, the Agent tool's name before Claude Code 2.1.63: silent" "$r" silent
run brain-nudge.py "$(json a4 "$tmp/empty.jsonl" Bash)"
check "another tool: silent" "$r" silent
run brain-nudge.py "$(json a5 "$tmp/searched.jsonl" Agent)"
check "a brain-search Skill call earlier: silent" "$r" silent
[ -f "$tmp/data/brain-nudge/a5" ] && v=yes || v=no
check "a searched session is marked, so later dispatches skip the scan" "$v" yes
run brain-nudge.py "$(json a6 "$tmp/typed.jsonl" Agent)"
check "a typed /brain-search earlier: silent" "$r" silent
run brain-nudge.py "$(json a7 "$tmp/quoted.jsonl" Agent)"
check "brain-search quoted in a tool result does not count" "$r" fire
run brain-nudge.py "$(json a14 "$tmp/quoted-cmd.jsonl" Agent)"
check "a typed-command tag inside a tool result (a file read) does not count" "$r" fire
run brain-nudge.py "$(json a15 "$tmp/typed-list.jsonl" Agent)"
check "a typed /developer-os:brain-search in a text block: silent" "$r" silent
run brain-nudge.py "$(json a16 "$tmp/empty.jsonl" Agent ',"tool_input":{"subagent_type":"Explore"}')"
check "a read-only Explore dispatch: silent" "$r" silent
[ -e "$tmp/data/brain-nudge/a16" ] && v=yes || v=no
check "a read-only dispatch spends no marker" "$v" no
run brain-nudge.py "$(json a16 "$tmp/empty.jsonl" Agent ',"tool_input":{"subagent_type":"developer-os:scout"}')"
check "a scout dispatch: silent" "$r" silent
# HOOKS-32: a review or a verification of finished work is no large task.
for a in architecture-reviewer code-reviewer database-reviewer frontend-reviewer infra-reviewer \
  performance-engineer security-auditor verifier; do
  [ -f "$hooks/../agents/$a.md" ] && v=yes || v=no
  check "$a is an agent of the plugin" "$v" yes
  run brain-nudge.py "$(json a16 "$tmp/empty.jsonl" Agent ',"tool_input":{"subagent_type":"developer-os:'"$a"'"}')"
  check "a $a dispatch: silent" "$r" silent
done
[ -e "$tmp/data/brain-nudge/a16" ] && v=yes || v=no
check "a review dispatch spends no marker" "$v" no
run brain-nudge.py "$(json a16 "$tmp/empty.jsonl" Agent ',"tool_input":{"subagent_type":"developer-os:implementer"}')"
check "a later implementer dispatch still reminds" "$r" fire
rm -f "$tmp/data/errors.jsonl"
run brain-nudge.py "$(json h11a "$tmp/empty.jsonl" Agent ',"tool_input":{"subagent_type":["Explore"]}')"
check "a list subagent_type: reminder, no crash" "$r" fire
run brain-nudge.py "$(json h11b "$tmp/empty.jsonl" Agent ',"tool_input":{"subagent_type":{"a":1}}')"
check "a dict subagent_type: reminder, no crash" "$r" fire
[ -e "$tmp/data/errors.jsonl" ] && v=yes || v=no
check "a non-string subagent_type leaves no crash record" "$v" no
run brain-nudge.py "$(json a8 "$tmp/empty.jsonl" Agent)" CLAUDE_CONFIG_DIR="$tmp/nocfg"
check "no vault configured: silent" "$r" silent
[ -e "$tmp/data/brain-nudge/a8" ] && v=yes || v=no
check "no vault: no marker, so a vault set later still reminds" "$v" no
run brain-nudge.py "$(json a9 "$tmp/empty.jsonl" Agent ',"agent_id":"x","agent_type":"developer-os:scout"')"
check "inside a subagent: silent" "$r" silent
run brain-nudge.py "$(json a10 "$tmp/empty.jsonl" Agent)" DEVELOPER_OS_BRAIN_INDEX=off
check "DEVELOPER_OS_BRAIN_INDEX=off: silent" "$r" silent
run brain-nudge.py "$(json a11 "$tmp/empty.jsonl" Agent)" CLAUDE_CONFIG_DIR="$tmp/off"
check "brain_index option false: silent" "$r" silent
run brain-nudge.py "$(json a12 "$tmp/missing.jsonl" Agent)"
check "no transcript: silent" "$r" silent
run brain-nudge.py "$(json '../x' "$tmp/empty.jsonl" Agent)"
check "an invalid session id: silent" "$r" silent
run brain-nudge.py 'not json'
check "input that is not JSON: silent" "$r" silent
run brain-nudge.py "$(json a13 "$tmp/empty.jsonl" Agent)" CLAUDE_PLUGIN_DATA=/dev/null/x
check "no data directory: silent, no crash" "$r" silent

# NUDGE-01: markers older than 8 days are pruned at a dispatch; a fresh one and the new one stay.
# ago DAYS: a `touch -t` stamp (portable, no GNU date) of DAYS days back.
ago() { python3 -c 'import sys, time; print(time.strftime("%Y%m%d%H%M", time.localtime(time.time() - float(sys.argv[1]) * 86400)))' "$1"; }
touch -t "$(ago 9)" "$tmp/data/brain-nudge/old9"
touch -t "$(ago 1)" "$tmp/data/brain-nudge/new1"
run brain-nudge.py "$(json n1 "$tmp/empty.jsonl" Agent)"
check "a dispatch with old and fresh markers: reminder" "$r" fire
[ -e "$tmp/data/brain-nudge/old9" ] && v=kept || v=removed
check "a marker 9 days old is pruned" "$v" removed
[ -e "$tmp/data/brain-nudge/new1" ] && v=kept || v=removed
check "a marker 1 day old stays" "$v" kept
[ -e "$tmp/data/brain-nudge/n1" ] && v=kept || v=removed
check "the new session's marker stays" "$v" kept

# The plan trigger lives in patterns.py, which already runs on every Write (D30: no second process per edit).
run patterns.py "$(plan p1 "$tmp/empty.jsonl" docs/plans/2026-12-11-refactor.md)"
check "first plan written: reminder" "$r" fire
case $out in *"the plan 2026-12-11-refactor.md"*) v=yes ;; *) v=no ;; esac
check "the reminder names the plan" "$v" yes
# HOOKS-21: a headless main session is told no vault note at an edit; the plan reminder is not one and stays.
run patterns.py "$(plan h21 "$tmp/empty.jsonl" docs/plans/2026-12-11-refactor.md)" CLAUDE_CODE_ENTRYPOINT=sdk-cli
check "a plan written in a headless main session: reminder" "$r" fire
run patterns.py "$(plan p1 "$tmp/empty.jsonl" docs/plans/2026-12-12-other.md)"
check "a second plan in the same session: silent" "$r" silent
run brain-nudge.py "$(json p1 "$tmp/empty.jsonl" Agent)"
check "a dispatch after the plan's reminder: silent (one per session)" "$r" silent
run patterns.py "$(plan p2 "$tmp/empty.jsonl" docs/plans/.devos-state.md)"
check "the state card is no plan: silent" "$r" silent
run patterns.py "$(plan p3 "$tmp/empty.jsonl" docs/plans/backlog.md)"
check "the backlog is no plan: silent" "$r" silent
run patterns.py "$(plan p4 "$tmp/empty.jsonl" docs/plans/backlog-done.md)"
check "the done backlog is no plan: silent" "$r" silent
# HOOKS-10: the backlog is whatever the `Backlog:` line names (`_devos.backlog_paths`), also wrapped in backticks.
printf 'Backlog: `docs/plans/Tasks.md`\n' > "$tmp/work/app/AGENTS.md"
run patterns.py "$(plan p3b "$tmp/empty.jsonl" docs/plans/tasks.md)"
check "a differently named backlog from the Backlog: line is no plan: silent" "$r" silent
run patterns.py "$(plan p3c "$tmp/empty.jsonl" docs/plans/other-plan.md)"
check "a plan next to a declared backlog: reminder" "$r" fire
rm "$tmp/work/app/AGENTS.md"
run patterns.py "$(plan p3d "$tmp/empty.jsonl" docs/plans/tasks.md)"
check "without the Backlog: line the same file is a plan: reminder" "$r" fire
run patterns.py "$(plan p5 "$tmp/empty.jsonl" docs/notes.md)"
check "a doc outside docs/plans: silent" "$r" silent
run patterns.py "$(plan p6 "$tmp/searched.jsonl" docs/plans/2026-12-11-refactor.md)"
check "a plan after a brain-search: silent" "$r" silent
run patterns.py "$(plan p7 "$tmp/empty.jsonl" docs/plans/2026-12-11-refactor.md)" DEVELOPER_OS_BRAIN_INDEX=off
check "a plan with brain-index off: silent" "$r" silent
# NUDGE-02: the guards on the patterns.py route.
run patterns.py "$(plan q1 "$tmp/empty.jsonl" docs/plans/2026-12-11-refactor.md ',"agent_id":"x","agent_type":"developer-os:implementer"')"
check "a plan written by a subagent: silent" "$r" silent
[ -e "$tmp/data/brain-nudge/q1" ] && v=yes || v=no
check "a plan written by a subagent spends no marker" "$v" no
run patterns.py "$(plan q2 "$tmp/empty.jsonl" node_modules/x/docs/plans/a.md)"
check "a plan under node_modules/: silent" "$r" silent
[ -e "$tmp/data/brain-nudge/q2" ] && v=yes || v=no
check "a plan under node_modules/ spends no marker" "$v" no
mkdir -p "$tmp/elsewhere"
ln -s "$tmp/elsewhere/planted" "$tmp/data/brain-nudge/q3"
run patterns.py "$(plan q3 "$tmp/empty.jsonl" docs/plans/2026-12-11-refactor.md)"
check "a plan with a symlinked marker: silent" "$r" silent
[ -e "$tmp/elsewhere/planted" ] && v=yes || v=no
check "nothing is written through the marker symlink" "$v" no

# NUDGE-05: PLAN regex edges and the concurrent-dispatch race (O_EXCL).
run patterns.py "$(plan e1 "$tmp/empty.jsonl" docs/plans/sub/x.md)"
check "a plan in a nested docs/plans/sub/ directory: silent" "$r" silent
run patterns.py "$(plan e2 "$tmp/empty.jsonl" docs/plans/.hidden.md)"
check "a hidden file in docs/plans: silent" "$r" silent
run patterns.py "$(plan e3 "$tmp/empty.jsonl" docs/plans/notes.txt)"
check "a non-.md file in docs/plans: silent" "$r" silent
# Parallel dispatches of one session: the O_EXCL marker lets exactly one give the reminder. A long transcript (the scan
# of it is the window between the exists check and the marker write) makes every process pass the check first.
python3 -c 'import sys
with open(sys.argv[1], "w") as f:
    f.write("{\"type\":\"user\",\"message\":{\"content\":\"x\"}}\n" * 1500000)' "$tmp/long.jsonl"
for k in 1 2 3 4 5 6; do
  printf '%s' "$(json race1 "$tmp/long.jsonl" Agent)" | env -i PATH="$PATH" HOME="$tmp/home" CLAUDE_PLUGIN_DATA="$tmp/data" \
    CLAUDE_CONFIG_DIR="$tmp/cfg" python3 "$hooks/brain-nudge.py" > "$tmp/race.$k" 2>&1 &
done
wait
check "six parallel dispatches of one session: exactly one reminder" "$(cat "$tmp"/race.? | grep -o 'brain-search skill' | grep -c .)" 1

[ -e "$tmp/data/errors.jsonl" ] && v=yes || v=no
check "no crash recorded" "$v" no

[ "$failed" -eq 0 ] && echo "brain-nudge: all passed"
exit "$failed"
