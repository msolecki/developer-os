#!/bin/sh
# Tests for plugin/hooks/repeat-failure.py with synthetic PostToolUseFailure input.
# Run from anywhere: sh tests/repeat-failure.test.sh
hook="$(cd "$(dirname "$0")/.." && pwd)/plugin/hooks/repeat-failure.py"
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1

# run JSON [ENV=VALUE...]: prints fire or silent; it runs in $(...), so a crash shows in $tmp/stderr, checked last (T18).
run() {
  json=$1
  shift
  out=$(printf '%s' "$json" | env -i PATH="$PATH" HOME="$tmp/home" CLAUDE_PLUGIN_DATA="$tmp/data" CLAUDE_CONFIG_DIR="$tmp/config" \
    DEVELOPER_OS_HOOK_TRACE=1 "$@" python3 "$hook" 2>>"$tmp/stderr")
  code=$?
  if [ "$code" -ne 0 ]; then echo "exit $code"
  elif [ -z "$out" ]; then echo silent
  else case $out in *'"hookEventName": "PostToolUseFailure", "additionalContext": "developer-os: '*) echo fire ;; *) echo "output $out" ;; esac
  fi
}

# check NAME GOT WANT
check() { assert_eq "$1" "$3" "$2"; }

# bash_fail SESSION COMMAND [DESCRIPTION]: a failed Bash call.
bash_fail() {
  printf '{"session_id":"%s","hook_event_name":"PostToolUseFailure","tool_name":"Bash","tool_input":{"command":"%s","description":"%s"},"error":"Exit code 1","is_interrupt":false}' "$1" "$2" "${3:-d}"
}

check "1st failure" "$(run "$(bash_fail s1 'npm test')")" silent
check "2nd failure, other description" "$(run "$(bash_fail s1 'npm test' 'run tests')")" silent
check "3rd failure fires" "$(run "$(bash_fail s1 'npm test')")" fire
check "4th failure silent" "$(run "$(bash_fail s1 'npm test')")" silent
check "5th failure silent" "$(run "$(bash_fail s1 'npm test')")" silent
check "6th failure fires" "$(run "$(bash_fail s1 'npm test')")" fire
check "7th failure silent" "$(run "$(bash_fail s1 'npm test')")" silent
text() { printf '%s' "$1" | env -i PATH="$PATH" HOME="$tmp/home" CLAUDE_PLUGIN_DATA="$tmp/data" CLAUDE_CONFIG_DIR="$tmp/config" \
  DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" 2>>"$tmp/stderr"; }
run "$(bash_fail s1x 'tsc')" >/dev/null; run "$(bash_fail s1x 'tsc')" >/dev/null
case $(text "$(bash_fail s1x 'tsc')") in *"stop and ask the user"*) r=yes ;; *) r=no ;; esac
check "3rd failure does not escalate" "$r" no
run "$(bash_fail s1x 'tsc')" >/dev/null; run "$(bash_fail s1x 'tsc')" >/dev/null
case $(text "$(bash_fail s1x 'tsc')") in *"failed 6 times"*"stop and ask the user"*) r=yes ;; *) r=no ;; esac
check "6th failure escalates to asking the user" "$r" yes
python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["stale"]=[2, 0]; json.dump(d, open(p, "w"))' "$tmp/data/repeat-failure/s1x"
run "$(bash_fail s1x 'other')" >/dev/null
check "entries older than the window are pruned" "$(grep -c stale "$tmp/data/repeat-failure/s1x")" 0
# HOOKS-22: PowerShell and Monitor carry a description too; a subagent has no user to ask.
# tool_fail SESSION TOOL COMMAND DESCRIPTION [AGENT]: a failed call of a command tool.
tool_fail() {
  printf '{"session_id":"%s","agent_id":"%s","tool_name":"%s","tool_input":{"command":"%s","description":"%s"},"error":"Exit code 1"}' "$1" "${5:-}" "$2" "$3" "$4"
}
for t in PowerShell Monitor; do
  run "$(tool_fail "s15$t" "$t" 'npm test' one)" >/dev/null; run "$(tool_fail "s15$t" "$t" 'npm test' two)" >/dev/null
  check "$t: 3rd failure with another description fires" "$(run "$(tool_fail "s15$t" "$t" 'npm test' three)")" fire
done
cont='git rebase --continue'
for c in aaa1111 bbb2222; do
  run "{\"session_id\":\"s16\",\"tool_name\":\"PowerShell\",\"tool_input\":{\"command\":\"$cont\"},\"error\":\"$c\"}" >/dev/null
done
check "PowerShell: --continue stopping on a new commit is not a repeat" \
  "$(run "{\"session_id\":\"s16\",\"tool_name\":\"PowerShell\",\"tool_input\":{\"command\":\"$cont\"},\"error\":\"ccc3333\"}")" silent
ws() { printf '{"session_id":"s17","tool_name":"Monitor","tool_input":{"ws":{"url":"%s"},"description":"d"}}' "$1"; }
run "$(ws wss://a.test)" >/dev/null; run "$(ws wss://a.test)" >/dev/null
check "Monitor without a command keys on the whole input" "$(run "$(ws wss://b.test)")" silent
for i in 1 2; do run "$(tool_fail s18 Bash make d a1)" >/dev/null; done
third=$(text "$(tool_fail s18 Bash make d a1)")
for i in 4 5; do run "$(tool_fail s18 Bash make d a1)" >/dev/null; done
sixth=$(text "$(tool_fail s18 Bash make d a1)")
for pair in "3rd~$third" "6th~$sixth"; do
  case ${pair#*~} in *"ask the user"*) r=asks ;; *"stop, and report the error and what you tried in your final answer"*) r=reports ;; *) r="output ${pair#*~}" ;; esac
  check "${pair%%~*} failure in a subagent says to report back" "$r" reports
done
# HOOKS-34: a headless main session (claude -p, a lane) has no user to ask either.
htext() { printf '%s' "$1" | env -i PATH="$PATH" HOME="$tmp/home" CLAUDE_PLUGIN_DATA="$tmp/data" CLAUDE_CONFIG_DIR="$tmp/config" \
  CLAUDE_CODE_ENTRYPOINT="$2" DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" 2>>"$tmp/stderr"; }
for e in sdk-cli sdk-py cli; do
  [ "$e" = cli ] && want=asks || want=reports
  for i in 1 2; do run "$(bash_fail "s22$e" make)" >/dev/null; done
  third=$(htext "$(bash_fail "s22$e" make)" "$e")
  for i in 4 5; do run "$(bash_fail "s22$e" make)" >/dev/null; done
  sixth=$(htext "$(bash_fail "s22$e" make)" "$e")
  for pair in "3rd~$third" "6th~$sixth"; do
    case ${pair#*~} in *"ask the user"*) r=asks ;; *"stop, and report the error and what you tried in your final answer"*) r=reports ;; *) r="output ${pair#*~}" ;; esac
    check "entrypoint $e, ${pair%%~*} failure: $want" "$r" "$want"
  done
done
check "other command" "$(run "$(bash_fail s1 'npm run lint')")" silent
check "other session" "$(run "$(bash_fail s2 'npm test')")" silent
run "$(bash_fail s3 'make')" >/dev/null; run "$(bash_fail s3 'make')" >/dev/null
check "interrupt not counted" "$(run '{"session_id":"s3","tool_name":"Bash","tool_input":{"command":"make"},"is_interrupt":true}')" silent
check "3rd make fires" "$(run "$(bash_fail s3 'make')")" fire
edit='{"session_id":"s4","agent_id":"a1","tool_name":"Edit","tool_input":{"file_path":"/x/a.ts","old_string":"a","new_string":"b"}}'
run "$edit" >/dev/null; run "$edit" >/dev/null
check "Edit 3rd fires" "$(run "$edit")" fire
# HOOKS-16: agent_id is part of the key, so parallel subagents do not trip each other's third-failure warning.
agent_edit() { printf '{"session_id":"s4b","agent_id":"%s","tool_name":"Edit","tool_input":{"file_path":"/x/a.ts","old_string":"a","new_string":"b"}}' "$1"; }
run "$(agent_edit a1)" >/dev/null; run "$(agent_edit a1)" >/dev/null
check "a failure of another agent is no third failure of the first" "$(run "$(agent_edit a2)")" silent
check "the same call of the main agent is no third failure either" "$(run "$(agent_edit '')")" silent
check "the first agent's own third failure fires" "$(run "$(agent_edit a1)")" fire
run "$(bash_fail s5 'ls')" >/dev/null; run "$(bash_fail s5 'ls')" >/dev/null
check "off switch" "$(run "$(bash_fail s5 'ls')" DEVELOPER_OS_REPEAT_FAILURE=off)" silent
mkdir -p "$tmp/off"
printf '{"pluginConfigs":{"developer-os@x":{"options":{"repeat_failure":false}}}}' > "$tmp/off/settings.json"
check "repeat_failure option false" "$(run "$(bash_fail s5 'ls')" CLAUDE_CONFIG_DIR="$tmp/off")" silent
check "bad JSON" "$(run 'not json')" silent
# HOOKS-27: an empty entry of an older marketplace does not hide the active one's option.
printf '{"pluginConfigs":{"developer-os@old":{"options":{}},"developer-os@new":{"options":{"repeat_failure":false}}}}' > "$tmp/off/settings.json"
run "$(bash_fail s19 'ls')" CLAUDE_CONFIG_DIR="$tmp/off" >/dev/null; run "$(bash_fail s19 'ls')" CLAUDE_CONFIG_DIR="$tmp/off" >/dev/null
check "an entry without the option does not hide a later one" "$(run "$(bash_fail s19 'ls')" CLAUDE_CONFIG_DIR="$tmp/off")" silent
printf '{"pluginConfigs":{"developer-os@x":{"options":["repeat_failure"]}}}' > "$tmp/off/settings.json"
run "$(bash_fail s21 'ls')" CLAUDE_CONFIG_DIR="$tmp/off" >/dev/null; run "$(bash_fail s21 'ls')" CLAUDE_CONFIG_DIR="$tmp/off" >/dev/null
check "options that are no object leave the hook on" "$(run "$(bash_fail s21 'ls')" CLAUDE_CONFIG_DIR="$tmp/off")" fire
# HOOKS-27: the same command in another directory is another call.
cwd_fail() { printf '{"session_id":"s20","cwd":"%s","tool_name":"Bash","tool_input":{"command":"npm test"}}' "$1"; }
run "$(cwd_fail /a)" >/dev/null; run "$(cwd_fail /b)" >/dev/null
check "one failure in each of three directories: silent" "$(run "$(cwd_fail /c)")" silent
run "$(cwd_fail /a)" >/dev/null
check "a third failure in one directory fires" "$(run "$(cwd_fail /a)")" fire
mkdir -p "$tmp/data/repeat-failure" && printf '[]' > "$tmp/data/repeat-failure/s7"
run "$(bash_fail s7 'make')" >/dev/null; run "$(bash_fail s7 'make')" >/dev/null
check "corrupt state file is reset" "$(run "$(bash_fail s7 'make')")" fire
printf '{"x":' > "$tmp/data/repeat-failure/s8"
run "$(bash_fail s8 'make')" >/dev/null; run "$(bash_fail s8 'make')" >/dev/null
check "truncated state file is reset" "$(run "$(bash_fail s8 'make')")" fire
check "no temp file left" "$(ls "$tmp/data/repeat-failure" | grep -c tmp)" 0
run "$(bash_fail s9 'npm test')" >/dev/null; run "$(bash_fail s9 'npm test')" >/dev/null
# Age every entry past the 10-minute window, as a red test run later in the session would find them.
python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); json.dump({k: [v[0], v[1] - 601] for k, v in d.items()}, open(p, "w"))' "$tmp/data/repeat-failure/s9"
check "failure after 10 minutes starts a new run" "$(run "$(bash_fail s9 'npm test')")" silent
run "$(bash_fail s9 'npm test')" >/dev/null
check "3rd of the new run fires" "$(run "$(bash_fail s9 'npm test')")" fire
# cont_fail SESSION COMMAND SHA: a git --continue step stopped on commit SHA's conflict.
cont_fail() {
  printf '{"session_id":"%s","tool_name":"Bash","tool_input":{"command":"%s"},"error":"Exit code 1\\nerror: could not apply %s... msg","is_interrupt":false}' "$1" "$2" "$3"
}
cp='git -c core.editor=true cherry-pick --continue'
run "$(cont_fail s10 "$cp" aaa1111)" >/dev/null; run "$(cont_fail s10 "$cp" bbb2222)" >/dev/null
check "cherry-pick --continue stopping on a new commit is not a repeat" "$(run "$(cont_fail s10 "$cp" ccc3333)")" silent
run "$(cont_fail s11 'git rebase --continue' aaa1111)" >/dev/null; run "$(cont_fail s11 'git rebase --continue' aaa1111)" >/dev/null
check "rebase --continue failing on the same commit fires" "$(run "$(cont_fail s11 'git rebase --continue' aaa1111)")" fire
run "$(cont_fail s12 'npm test' aaa1111)" >/dev/null; run "$(cont_fail s12 'npm test' bbb2222)" >/dev/null
skip='git -C /r rebase --skip'
run "$(cont_fail s13 "$skip" aaa1111)" >/dev/null; run "$(cont_fail s13 "$skip" bbb2222)" >/dev/null
check "git -C ... rebase --skip on a new commit is not a repeat" "$(run "$(cont_fail s13 "$skip" ccc3333)")" silent
run "$(cont_fail s14 'git rebase --abort' aaa1111)" >/dev/null; run "$(cont_fail s14 'git rebase --abort' bbb2222)" >/dev/null
check "rebase --abort keeps the command-only key" "$(run "$(cont_fail s14 'git rebase --abort' ccc3333)")" fire
check "other commands ignore the error text" "$(run "$(cont_fail s12 'npm test' ccc3333)")" fire
# TEST-25: one file per session, so an old one is pruned; a link at the state path is not read, though it holds two failures.
printf '{}' > "$tmp/data/repeat-failure/old-session"
touch -t "$(python3 -c 'import time; print(time.strftime("%Y%m%d%H%M", time.localtime(time.time() - 8.5 * 86400)))')" "$tmp/data/repeat-failure/old-session"
run "$(bash_fail s23 'make')" >/dev/null
check "an old state file is pruned" "$([ -e "$tmp/data/repeat-failure/old-session" ] && echo kept || echo removed)" removed
check "the session's own state file stays" "$([ -e "$tmp/data/repeat-failure/s23" ] && echo kept || echo removed)" kept
run "$(bash_fail s23 'make')" >/dev/null
mv "$tmp/data/repeat-failure/s23" "$tmp/planted"
cp "$tmp/planted" "$tmp/planted.before"
ln -s "$tmp/planted" "$tmp/data/repeat-failure/s23"
check "a linked state file is refused: no output" "$(run "$(bash_fail s23 'make')")" silent
check "a linked state file is refused: the link and its target are unchanged" \
  "$([ -L "$tmp/data/repeat-failure/s23" ] && cmp "$tmp/planted" "$tmp/planted.before" && echo same)" same
check "bad session id" "$(run "$(bash_fail '../x' 'ls')")" silent
mkdir -p "$tmp/link-data" && ln -s "$tmp/elsewhere" "$tmp/link-data/repeat-failure"
mkdir -p "$tmp/elsewhere"
check "symlinked state dir" "$(printf '%s' "$(bash_fail s6 ls)" | env -i PATH="$PATH" HOME="$tmp/home" CLAUDE_PLUGIN_DATA="$tmp/link-data" \
  CLAUDE_CONFIG_DIR="$tmp/config" DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" 2>>"$tmp/stderr"; echo "rc=$?")" "rc=0"
check "nothing written through the link" "$(ls "$tmp/elsewhere")" ""
check "no run printed to stderr (no crash)" "$(cat "$tmp/stderr")" ""

[ "$failed" -eq 0 ] && echo "repeat-failure: all passed"
exit "$failed"
