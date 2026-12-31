#!/bin/sh
# Tests for plugin/hooks/capture-nudge.py with synthetic hook input and transcripts.
# Run from anywhere: sh tests/capture-nudge.test.sh
hook="$(cd "$(dirname "$0")/.." && pwd)/plugin/hooks/capture-nudge.py"
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1

# calls FILE N: appends N tool_use entries; done_msg FILE [TEXT]: appends a text message, by default the status block.
calls() {
  i=0
  while [ "$i" -lt "$2" ]; do
    printf '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t%s","name":"Read"}]}}\n' "$i" >> "$1"
    i=$((i + 1))
  done
}
status='**Done** x. **Not done** none. **Needs you** none.'
done_msg() { printf '{"type":"assistant","message":{"content":[{"type":"text","text":"%s"}]}}\n' "${2:-$status}" >> "$1"; }

# transcript FILE N: a JSONL file with N tool_use entries and a closing status block.
transcript() {
  : > "$1"
  calls "$1" "$2"
  done_msg "$1"
}

# outcome EXIT STDOUT: "fire" for exit 0 with Stop additionalContext, "silent" for exit 0 with no output.
outcome() {
  if [ "$1" -ne 0 ]; then echo "exit $1"
  elif [ -z "$2" ]; then echo silent
  else case $2 in *'"hookEventName": "Stop", "additionalContext": "'*) echo fire ;; *) echo "output $2" ;; esac
  fi
}

# run JSON [ENV=VALUE...]: sets $code (an outcome) and $out; stderr goes to $tmp/stderr, which must stay empty (T18).
run() {
  json=$1
  shift
  out=$(printf '%s' "$json" | env -i PATH="$PATH" HOME="$tmp/home" CLAUDE_PLUGIN_DATA="$tmp/data" CLAUDE_CONFIG_DIR="$tmp/config" \
    DEVELOPER_OS_HOOK_TRACE=1 "$@" python3 "$hook" 2>>"$tmp/stderr")
  code=$(outcome $? "$out")
}

# check NAME GOT WANT
check() { assert_eq "$1" "$3" "$2"; }

transcript "$tmp/long.jsonl" 31
transcript "$tmp/short.jsonl" 5
input() { printf '{"session_id":"%s","transcript_path":"%s","hook_event_name":"Stop","stop_hook_active":false%s}' "$1" "$2" "${3:-}"; }

run "$(input s1 "$tmp/long.jsonl")"
check "fires above threshold" "$code" fire
case $out in *session-retro*"31 tool calls"* | *"31 tool calls"*session-retro*) r=yes ;; *) r=no ;; esac
check "reminder names session-retro and the count" "$r" yes
[ -f "$tmp/data/capture-nudge/s1" ] && r=yes || r=no
check "marker created" "$r" yes
check "marker mode is 0600" "$(python3 -c 'import os, sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$tmp/data/capture-nudge/s1")" 0o600

# S8-11: the marker is written without following a link planted at its path: the victim is never created or changed.
mkdir -p "$tmp/outside"
ln -s "$tmp/outside/victim" "$tmp/data/capture-nudge/s-link"
run "$(input s-link "$tmp/long.jsonl")"
check "a link at the marker path is not written through" "$([ -e "$tmp/outside/victim" ] && echo created || echo absent)" absent
check "the link is replaced by the marker" "$([ -L "$tmp/data/capture-nudge/s-link" ] && echo link || echo file)" file

# SITE-09: the site's demo quotes this message (with its own count) and does not call the nudge a single offer.
wfjs="$(cd "$(dirname "$0")/.." && pwd)/site/assets/wf.js"
quoted=$(printf '%s' "$out" | python3 -c 'import json, re, sys
msg = json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"]
print(re.sub(r"made \d+ tool calls", "made 34 tool calls", msg))')
grep -qF -- "$quoted" "$wfjs" && r=yes || r=no
check "site/assets/wf.js quotes the Stop reminder" "$r" yes
grep -qF 'offers this once' "$wfjs" && r=yes || r=no
check "site/assets/wf.js does not call the Stop reminder once-only" "$r" no
# UI-06: the same words are in the HTML, which the script only enhances.
siteroot="$(cd "$(dirname "$0")/.." && pwd)/site"
grep -qF -- "$quoted" "$siteroot/index.html" && r=yes || r=no
check "site/index.html quotes the Stop reminder" "$r" yes
grep -qE 'offers (this|session-retro) once' "$siteroot/workflow.html" && r=yes || r=no
check "site/workflow.html does not call the Stop reminder once-only" "$r" no

run "$(input s1 "$tmp/long.jsonl")"
check "second call in the same session" "$code" silent

run "$(input s2 "$tmp/short.jsonl")"
check "below threshold" "$code" silent

transcript "$tmp/blob.jsonl" 20
i=0
while [ "$i" -lt 20 ]; do
  printf '{"type":"api-request-blob","message":{"content":[{"type":"tool_use","id":"t%s","name":"Read"}]}}\n' "$i" >> "$tmp/blob.jsonl"
  i=$((i + 1))
done
run "$(input s2b "$tmp/blob.jsonl")"
check "api-request-blob copies not counted" "$code" silent

transcript "$tmp/printed.jsonl" 5
i=0
while [ "$i" -lt 30 ]; do
  printf '{"type":"user","message":{"content":[{"tool_use_id":"x%s","type":"tool_result","content":"{\\"type\\":\\"tool_use\\"}"}]},"toolUseResult":{"content":[{"type":"tool_use","id":"y"}]}}\n' "$i" >> "$tmp/printed.jsonl"
  i=$((i + 1))
done
run "$(input s2c "$tmp/printed.jsonl")"
check "tool_use printed inside a tool_result not counted" "$code" silent

run "$(input s3 "$tmp/short.jsonl")" DEVELOPER_OS_CAPTURE_NUDGE_MIN=3
check "custom threshold" "$code" fire

run "$(input s4 "$tmp/long.jsonl" | sed 's/"stop_hook_active":false/"stop_hook_active": true/')"
check "stop_hook_active true" "$code" silent

run "$(input s5 "$tmp/long.jsonl" ',"agent_id":"a1","agent_type":"Explore"')"
check "subagent (agent_id present)" "$code" silent

run "$(input s6 "$tmp/long.jsonl")" DEVELOPER_OS_CAPTURE_NUDGE=off
check "disabled with env off" "$code" silent

mkdir -p "$tmp/off"
printf '{"pluginConfigs":{"developer-os@x":{"options":{"capture_nudge":false}}}}' > "$tmp/off/settings.json"
run "$(input s6 "$tmp/long.jsonl")" CLAUDE_CONFIG_DIR="$tmp/off"
check "disabled with the capture_nudge option false" "$code" silent

run "$(input s10 "$tmp/long.jsonl")" CLAUDE_CODE_ENTRYPOINT=sdk-cli
check "headless run (sdk-cli entrypoint)" "$code" silent

run "$(input s11 "$tmp/long.jsonl")" CLAUDE_CODE_ENTRYPOINT=cli
check "interactive run (cli entrypoint)" "$code" fire

run "$(input ../x "$tmp/long.jsonl")"
check "session_id with path traversal" "$code" silent
[ -e "$tmp/data/x" ] || [ -e "$tmp/x" ] && r=yes || r=no
check "nothing created outside the marker dir" "$r" no

run "$(input s7 "$tmp/missing.jsonl")"
check "missing transcript" "$code" silent

run "not json"
check "malformed input" "$code" silent

run "$(input s8 "$tmp/long.jsonl" | python3 -c 'import json, sys; print(json.dumps(json.load(sys.stdin), indent=2))')"
check "input split across lines" "$code" fire

mkdir -p "$tmp/q\"dir" && cp "$tmp/long.jsonl" "$tmp/q\"dir/t.jsonl"
run "$(input s8q "$tmp/q\\\"dir/t.jsonl")"
check "escaped quote in transcript_path" "$code" fire
run "$(input s8n "$tmp/long.jsonl" ',"meta":{"agent_id":"a2"}')"
check "agent_id nested in another key is not a subagent" "$code" fire

# Background launches in Claude Code's transcript format; a <task-notification> marks one finished.
mkdir -p "$tmp/tasks" && touch "$tmp/tasks/a1.output" "$tmp/tasks/b1.output"
agent_launch='{"type":"user","message":{"content":[{"tool_use_id":"toolu_A1","type":"tool_result","content":[{"type":"text","text":"Async agent launched successfully. (internal)\nagentId: a1 (use \"to: a1\")\noutput_file: '"$tmp"'/tasks/a1.output\nIf asked..."}]}]}}'
bash_launch='{"type":"user","message":{"content":[{"tool_use_id":"toolu_B1","type":"tool_result","content":"Command running in background with ID: b1. Output is being written to: '"$tmp"'/tasks/b1.output. You will be notified."}]}}'
notified() { printf '{"type":"user","message":{"content":"<task-notification>\\n<task-id>x</task-id>\\n<tool-use-id>%s</tool-use-id>\\n<status>completed</status>"}}\n' "$1"; }

{ cat "$tmp/long.jsonl"; printf '%s\n' "$agent_launch"; } > "$tmp/bg-agent.jsonl"
run "$(input s12 "$tmp/bg-agent.jsonl")"
check "background agent still running" "$code" silent
[ -e "$tmp/data/capture-nudge/s12" ] && r=yes || r=no
check "deferral keeps the marker unspent" "$r" no

{ cat "$tmp/bg-agent.jsonl"; notified toolu_A1; } > "$tmp/bg-agent-done.jsonl"
run "$(input s12 "$tmp/bg-agent-done.jsonl")"
check "fires once the background agent is notified" "$code" fire

{ cat "$tmp/bg-agent-done.jsonl"; printf '%s\n' "$bash_launch"; } > "$tmp/bg-bash.jsonl"
run "$(input s13 "$tmp/bg-bash.jsonl")"
check "background command still running" "$code" silent

{ cat "$tmp/bg-bash.jsonl"; notified toolu_B1; } > "$tmp/bg-bash-done.jsonl"
run "$(input s13 "$tmp/bg-bash-done.jsonl")"
check "fires once every background task is notified" "$code" fire

touch -t 202001010000 "$tmp/tasks/a1.output"
run "$(input s14 "$tmp/bg-agent.jsonl")"
check "un-notified task with a stale output file does not block" "$code" fire

# An untrusted launch-line path never reaches find: GNU find runs a bare "-delete" (macOS BSD find rejects it).
mkdir -p "$tmp/cwd/src" && touch "$tmp/cwd/rel.output" "$tmp/cwd/src/a.ts" "$tmp/fresh.log"
for p in rel.output -delete "$tmp/fresh.log"; do
  { cat "$tmp/long.jsonl"; printf '{"type":"user","message":{"content":[{"tool_use_id":"toolu_X1","type":"tool_result","content":"Command running in background with ID: x. Output is being written to: %s"}]}}\n' "$p"; } > "$tmp/bg-bad.jsonl"
  rm -f "$tmp/data/capture-nudge/s15"
  (cd "$tmp/cwd" && run "$(input s15 "$tmp/bg-bad.jsonl")"; echo "$code" > "$tmp/code")
  check "output path outside tasks/ ($p) is ignored" "$(cat "$tmp/code")" fire
done
[ -e "$tmp/cwd/rel.output" ] && [ -e "$tmp/cwd/src/a.ts" ] && r=yes || r=no
check "cwd untouched by an option-like output path" "$r" yes

# Monitor: event notices carry only <task-id>; a terminal notice also carries <tool-use-id>.
monitor() { printf '{"type":"user","message":{"content":[{"tool_use_id":"toolu_M1","type":"tool_result","content":"Monitor started (task bm1, expires in 30m unless the source ends first)."}]},"timestamp":"%s"}\n' "$1"; }
event='{"type":"user","message":{"content":"<task-notification>\n<task-id>bm1</task-id>\n<summary>Monitor event: \"x\"</summary>"}}'
{ cat "$tmp/long.jsonl"; monitor "$(date -u +%Y-%m-%dT%H:%M:%S.000Z)"; printf '%s\n' "$event"; } > "$tmp/mon.jsonl"
run "$(input s16 "$tmp/mon.jsonl")"
check "armed Monitor with only event notices defers" "$code" silent
[ -e "$tmp/data/capture-nudge/s16" ] && r=yes || r=no
check "Monitor deferral keeps the marker unspent" "$r" no

{ cat "$tmp/mon.jsonl"; notified toolu_M1; } > "$tmp/mon-done.jsonl"
run "$(input s16 "$tmp/mon-done.jsonl")"
check "fires once the Monitor has a terminal notice" "$code" fire

{ cat "$tmp/long.jsonl"; monitor 2020-01-01T00:00:00.000Z; } > "$tmp/mon-old.jsonl"
run "$(input s17 "$tmp/mon-old.jsonl")"
check "Monitor started over 30 minutes ago does not block" "$code" fire

# The Stop input's background_tasks lists in-flight tasks; when present, the transcript's launch lines are not read.
run "$(input s20 "$tmp/long.jsonl" ',"background_tasks":[{"id":"t1","type":"shell","status":"running"}],"session_crons":[]')"
check "non-empty background_tasks defers" "$code" silent
[ -e "$tmp/data/capture-nudge/s20" ] && r=yes || r=no
check "background_tasks deferral keeps the marker unspent" "$r" no
touch "$tmp/tasks/a1.output"
run "$(input s21 "$tmp/bg-agent.jsonl" ',"background_tasks":[],"session_crons":[]')"
check "empty background_tasks overrides the transcript's launch lines" "$code" fire

# HOOKS-33: a server or watcher never leaves background_tasks, so a shell task defers for its first 30 minutes only. The
# list gives no start time: it comes from the task's launch line in the transcript.
# shell_launch ID TIMESTAMP: a launch line as Claude Code writes it; an empty TIMESTAMP leaves the field out.
shell_launch() {
  printf '{"type":"user","message":{"content":[{"tool_use_id":"toolu_%s","type":"tool_result","content":"Command running in background with ID: %s. Output is being written to: %s/tasks/%s.output. You will be notified when it completes."}]}%s}\n' \
    "$1" "$1" "$tmp" "$1" "${2:+,\"timestamp\":\"$2\"}"
}
# bg TASK...: the background_tasks member for tasks written as TYPE:ID.
bg() {
  list=
  for t in "$@"; do list="$list${list:+,}{\"id\":\"${t#*:}\",\"type\":\"${t%%:*}\",\"status\":\"running\",\"description\":\"d\"}"; done
  printf ',"background_tasks":[%s],"session_crons":[]' "$list"
}
now=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
{ shell_launch dev1 2020-01-01T00:00:00.000Z; cat "$tmp/long.jsonl"; } > "$tmp/dev-old.jsonl"
run "$(input d1 "$tmp/dev-old.jsonl" "$(bg shell:dev1)")"
check "a long-running shell task does not defer" "$code" fire
{ shell_launch dev1 "$now"; cat "$tmp/long.jsonl"; } > "$tmp/dev-new.jsonl"
run "$(input d2 "$tmp/dev-new.jsonl" "$(bg shell:dev1)")"
check "a shell task started in the last 30 minutes defers" "$code" silent
[ -e "$tmp/data/capture-nudge/d2" ] && r=yes || r=no
check "and keeps the marker unspent" "$r" no
{ shell_launch dev1 2020-01-01T00:00:00.000Z; shell_launch build2 "$now"; cat "$tmp/long.jsonl"; } > "$tmp/dev-both.jsonl"
run "$(input d3 "$tmp/dev-both.jsonl" "$(bg shell:dev1 shell:build2)")"
check "an old and a new shell task: the new one defers" "$code" silent
run "$(input d3 "$tmp/dev-both.jsonl" "$(bg shell:dev1)")"
check "once the new one has ended, the old one does not defer" "$code" fire
for kind in subagent monitor workflow other; do
  run "$(input "d4$kind" "$tmp/dev-old.jsonl" "$(bg shell:dev1 "$kind:x1")")"
  check "a $kind task next to an old shell task defers" "$code" silent
done
run "$(input d5 "$tmp/long.jsonl" "$(bg shell:gone)")"
check "a shell task without a launch line defers (age unknown)" "$code" silent
{ shell_launch dev1 ''; cat "$tmp/long.jsonl"; } > "$tmp/dev-undated.jsonl"
run "$(input d6 "$tmp/dev-undated.jsonl" "$(bg shell:dev1)")"
check "a launch line without a timestamp defers (age unknown)" "$code" silent
run "$(input d7 "$tmp/dev-old.jsonl" ',"background_tasks":[{"type":"shell"}]')"
check "a shell task without an id defers" "$code" silent
# After a nudge the hook reads only past its offset; the launch line before it still dates the task.
{ calls "$tmp/dev-old.jsonl" 30; done_msg "$tmp/dev-old.jsonl"; }
run "$(input d1 "$tmp/dev-old.jsonl" "$(bg shell:dev1)")"
check "a task launched before the last nudge does not defer the next one" "$code" fire
# Text that quotes a launch line of the task, in a later tool result, does not make it young again.
{ shell_launch dev1 2020-01-01T00:00:00.000Z; cat "$tmp/long.jsonl"; shell_launch dev1 "$now"; done_msg /dev/stdout; } > "$tmp/dev-quoted.jsonl"
run "$(input d8 "$tmp/dev-quoted.jsonl" "$(bg shell:dev1)")"
check "the first launch line of a task counts" "$code" fire

# session_crons lists /loop and other scheduled wakeups: the turn ends between iterations, not at the end.
run "$(input c1 "$tmp/long.jsonl" ',"background_tasks":[],"session_crons":[{"id":"cron-001","schedule":"*/5 * * * *"}]')"
check "non-empty session_crons defers" "$code" silent
[ -e "$tmp/data/capture-nudge/c1" ] && r=yes || r=no
check "session_crons deferral keeps the marker unspent" "$r" no

mkfifo "$tmp/fifo.jsonl"
run "$(input c2 "$tmp/fifo.jsonl" ',"background_tasks":[{"id":"t1"}]')"
check "background_tasks set: a FIFO transcript is not opened" "$code" silent

run "$(input q1 "$tmp/long.jsonl" ',"last_assistant_message":"**Done** x. **Not done** none. **Needs you** pick A or B?"')"
check "last message ending in a question" "$code" silent
[ -e "$tmp/data/capture-nudge/q1" ] && r=yes || r=no
check "question deferral keeps the marker unspent" "$r" no
run "$(input q2 "$tmp/long.jsonl" ',"last_assistant_message":"Now I will run the tests."')"
check "last message without the status block" "$code" silent
run "$(input q3 "$tmp/long.jsonl" ',"last_assistant_message":"**Done** x.\n**Not done** none.\n**Needs you** none."')"
check "last message with the status block fires" "$code" fire
{ calls "$tmp/mid.jsonl" 31; done_msg "$tmp/mid.jsonl" "Reading the next file now."; }
run "$(input q4 "$tmp/mid.jsonl")"
check "without last_assistant_message, the transcript's last text is used" "$code" silent

skill='{"type":"assistant","message":{"content":[{"type":"tool_use","id":"sk","name":"Skill","input":{"skill":"developer-os:session-retro"}}]}}'
{ cat "$tmp/long.jsonl"; printf '%s\n' "$skill"; done_msg /dev/stdout; } > "$tmp/retro.jsonl"
run "$(input r1 "$tmp/retro.jsonl")"
check "earlier session-retro Skill call: silent" "$code" silent
[ -e "$tmp/data/capture-nudge/r1" ] && r=yes || r=no
check "earlier session-retro Skill call spends the marker" "$r" yes
typed='{"type":"user","message":{"content":"<command-name>/developer-os:session-retro</command-name>"}}'
{ cat "$tmp/long.jsonl"; printf '%s\n' "$typed"; done_msg /dev/stdout; } > "$tmp/typed.jsonl"
run "$(input r2 "$tmp/typed.jsonl")"
check "typed /session-retro: silent" "$code" silent
printed='{"type":"user","message":{"content":[{"tool_use_id":"g","type":"tool_result","content":"<command-name>/developer-os:session-retro</command-name>"}]}}'
{ cat "$tmp/long.jsonl"; printf '%s\n' "$printed"; done_msg /dev/stdout; } > "$tmp/printed-retro.jsonl"
run "$(input r3 "$tmp/printed-retro.jsonl")"
check "a tool result that printed the command tag is not a retro" "$code" fire

{ calls "$tmp/retro.jsonl" 29; done_msg "$tmp/retro.jsonl"; }
run "$(input r1 "$tmp/retro.jsonl")"
check "29 calls after a retro: silent" "$code" silent
{ calls "$tmp/retro.jsonl" 1; done_msg "$tmp/retro.jsonl"; }
run "$(input r1 "$tmp/retro.jsonl")"
check "30 calls after a retro: fires again" "$code" fire
cp "$tmp/long.jsonl" "$tmp/rearm.jsonl"
run "$(input r4 "$tmp/rearm.jsonl")"; check "first nudge" "$code" fire
{ calls "$tmp/rearm.jsonl" 30; done_msg "$tmp/rearm.jsonl"; }
run "$(input r4 "$tmp/rearm.jsonl")"; check "30 calls after a nudge: fires again" "$code" fire
case $out in *"61 tool calls"*) r=yes ;; *) r=no ;; esac
check "re-armed nudge counts the whole session" "$r" yes
mkdir -p "$tmp/data/capture-nudge" && : > "$tmp/data/capture-nudge/r5"
run "$(input r5 "$tmp/rearm.jsonl")"
check "an empty marker from an older release stays spent" "$code" silent

# TEST-23: a truncated transcript (shorter than the stored offset) is counted from its start again.
transcript "$tmp/cut.jsonl" 45
run "$(input t1 "$tmp/cut.jsonl")"; check "45 calls: first nudge" "$code" fire
transcript "$tmp/cut.jsonl" 31
run "$(input t1 "$tmp/cut.jsonl")"; check "a truncated transcript is counted from its start" "$code" fire
case $out in *"31 tool calls"*) r=yes ;; *) r=no ;; esac
check "a truncated transcript: the count is the new file's" "$r" yes
# TEST-23: a half-written last line is counted by the run that finds it complete.
transcript "$tmp/half.jsonl" 31
printf '{"type":"assistant","message":{"content":[{"type":"tool_use",' >> "$tmp/half.jsonl"
run "$(input t2 "$tmp/half.jsonl")"; check "a half-written last line: nudge on the complete ones" "$code" fire
printf '"id":"h","name":"Read"}]}}\n' >> "$tmp/half.jsonl"
{ calls "$tmp/half.jsonl" 29; done_msg "$tmp/half.jsonl"; }
run "$(input t2 "$tmp/half.jsonl")"; check "the half-written line, once complete, is the 30th call" "$code" fire
case $out in *"61 tool calls"*) r=yes ;; *) r=no ;; esac
check "the half-written line is counted once" "$r" yes

touch -t 202001010000 "$tmp/data/capture-nudge/old"
run "$(input s9 "$tmp/long.jsonl")"
[ -e "$tmp/data/capture-nudge/old" ] && r=yes || r=no
check "markers 8 days old or older removed" "$r" no

# A link planted by another local user; the foreign-owner half needs a second uid (root), so only the link is tested.
mkdir -p "$tmp/data2" "$tmp/target"; touch -t 202001010000 "$tmp/target/old"
ln -s "$tmp/target" "$tmp/data2/capture-nudge"
run "$(input s18 "$tmp/long.jsonl")" CLAUDE_PLUGIN_DATA="$tmp/data2"
check "symlinked marker dir: silent" "$code" silent
[ -e "$tmp/target/s18" ] && r=yes || r=no; check "symlinked marker dir: no marker in the link target" "$r" no
[ -e "$tmp/target/old" ] && r=yes || r=no; check "symlinked marker dir: old file in the target kept" "$r" yes

mkdir -p "$tmp/real3"; ln -s "$tmp/real3" "$tmp/data3"
run "$(input s19 "$tmp/long.jsonl")" CLAUDE_PLUGIN_DATA="$tmp/data3"
check "symlinked marker parent: silent" "$code" silent
[ -e "$tmp/real3/capture-nudge/s19" ] && r=yes || r=no; check "symlinked marker parent: no marker" "$r" no

transcript "$tmp/t29.jsonl" 29; transcript "$tmp/t30.jsonl" 30
run "$(input b29 "$tmp/t29.jsonl")"; check "29 tool calls stay below the default threshold" "$code" silent
run "$(input b30 "$tmp/t30.jsonl")"; check "30 tool calls reach the default threshold" "$code" fire
run "$(input b31 "$tmp/t30.jsonl")" DEVELOPER_OS_CAPTURE_NUDGE_MIN=abc; check "a non-numeric threshold falls back to 30" "$code" fire
printf '%s' "$(input b32 "$tmp/long.jsonl")" | env -i PATH="$PATH" TMPDIR="$tmp/t" CLAUDE_CONFIG_DIR="$tmp/config" DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" >/dev/null 2>>"$tmp/stderr"; [ -f "$tmp/t/developer-os-$(id -u)/capture-nudge/b32" ] && r=yes || r=no; check "without CLAUDE_PLUGIN_DATA the marker goes under TMPDIR" "$r" yes
sid="t$$"; m="/tmp/developer-os-$(id -u)/capture-nudge/$sid"
out=$(printf '%s' "$(input "$sid" "$tmp/long.jsonl")" | env -i PATH="$PATH" TMPDIR=/tmp CLAUDE_CONFIG_DIR="$tmp/config" DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" 2>>"$tmp/stderr"); code=$(outcome $? "$out"); check "TMPDIR=/tmp: fires" "$code" fire
out=$(printf '%s' "$(input "$sid" "$tmp/long.jsonl")" | env -i PATH="$PATH" TMPDIR=/tmp CLAUDE_CONFIG_DIR="$tmp/config" DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" 2>>"$tmp/stderr"); code=$(outcome $? "$out"); check "TMPDIR=/tmp: fires once" "$code" silent
rm -f "$m"
check "no run printed to stderr (no crash)" "$(cat "$tmp/stderr" 2>/dev/null)" ""

[ "$failed" -eq 0 ] && echo "capture-nudge: all passed"
exit "$failed"
