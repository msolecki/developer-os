#!/bin/sh
# plugin/skills/audit-to-backlog/run_checks.py: runs the Checks the audit workflow returns. Run from the repository root.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
R=$(pwd)/plugin/skills/audit-to-backlog/run_checks.py
. "$(dirname "$0")/lib.sh" || exit 1
expect() { assert_eq "run_checks: $1" "$2" "$3"; }
r=$T/repo
mkdir -p "$r/tests" "$r/sub"
git init -q "$r"
echo hello > "$r/a.txt"
printf 'echo ran >> ran.log\nexit 1\n' > "$r/tests/red.sh"
printf 'sleep 30 &\nwait\n' > "$r/tests/slow.sh"
git -C "$r" add a.txt tests
echo 'exit 1' > "$r/tests/untracked.sh"

# run JSON [ARG...]: writes JSON to a file and runs the script on it from outside the repository.
run() { printf '%s' "$1" > "$T/in.json"; shift; (cd "$T" && python3 -I "$R" "$T/in.json" --root "$r" "$@" 2>&1); }

out=$(run '{"checks": [
  {"id": "A-01", "commands": ["grep -q hello a.txt"]},
  {"id": "A-02", "commands": ["grep -q absent a.txt"]},
  {"id": "A-03", "commands": ["grep -q x missing.txt"]},
  {"id": "A-04", "commands": ["no-such-command-here"]},
  {"id": "A-05", "commands": ["grep -q hello a.txt", "grep -q absent a.txt"]},
  {"id": "A-06", "commands": ["grep -q hello a.txt", "test -f a.txt"]},
  {"id": "A-07", "commands": ["grep -q hello a.txt"], "unrun": ["B-02"]},
  {"id": "A-08", "commands": ["test -f a.txt && grep -q \"absent\" a.txt"]}]}'; echo "exit=$?")
expect "done, red, broken and rewrite, in the run root whatever the current directory" "A-01	done	exit 0
A-02	red	exit 1
A-03	broken	exit 2
A-04	broken	exit 127
A-05	rewrite	its own Check exits 0, the Check of a finding merged into it does not (exit 1)
A-06	done	exit 0
A-07	rewrite	its own Check exits 0, a finding merged into it has a Check that was not run: B-02
A-08	red	exit 1
ran 10 commands for 8 entries: 2 done, 2 red, 2 broken, 2 rewrite" "$(printf '%s\n' "$out" | sed '$d')"
expect "a finished run exits 0" "exit=0" "$(printf '%s\n' "$out" | tail -n 1)"

red='[{"id": "S-01", "commands": ["test -f a.txt && sh tests/red.sh"]}]'
out=$(run "$red" | head -n 1)
expect "a script not named with --read is not run" "S-01	unread	tests/red.sh" "$out"
expect "it left no trace" no "$([ -e "$r/ran.log" ] && echo yes || echo no)"
expect "a script named with --read runs once" "S-01	red	exit 1 1" "$(run "$red" --read tests/red.sh | head -n 1) $(grep -c ran "$r/ran.log")"
expect "an untracked script is blocked even with --read" "S-02	blocked	tests/untracked.sh is not tracked by git" \
  "$(run '[{"id": "S-02", "commands": ["! sh tests/untracked.sh"]}]' --read tests/untracked.sh | head -n 1)"
expect "an interpreter after a quoted separator is no script, a flag before the path is skipped" "S-03	red	exit 1
S-04	unread	tests/red.sh" \
  "$(run '[{"id": "S-03", "commands": ["grep -q \"a; sh b\" a.txt"]}, {"id": "S-04", "commands": ["test -f a.txt;python3 -I tests/red.sh"]}]' | head -n 2)"
expect "a command that does not parse is blocked" "S-05	blocked	it does not parse as a shell command" \
  "$(run '[{"id": "S-05", "commands": ["grep \"x a.txt"]}]' | head -n 1)"

start=$(date +%s)
expect "a Check over the limit is a timeout" "T-01	timeout	over 1 s" \
  "$(run '[{"id": "T-01", "commands": ["sh tests/slow.sh"]}]' --read tests/slow.sh --timeout 1 | head -n 1)"
expect "its child processes do not hold the run" yes "$([ $(($(date +%s) - start)) -lt 15 ] && echo yes || echo no)"

for bad in 'not json' '{}' '[{"id": "X"}]' '[{"id": "X", "commands": []}]' '[{"id": "X", "commands": ["a"]}, {"id": "X", "commands": ["b"]}]'; do
  run "$bad" > /dev/null; expect "bad input exits 2: $bad" 2 $?
done
printf '[]' > "$T/in.json"
python3 -I "$R" "$T/in.json" --root "$T/none" > /dev/null 2>&1; expect "a missing root exits 2" 2 $?
python3 -I "$R" "$T/in.json" --root "$r/sub" > /dev/null 2>&1; expect "a root that is not the top of a repository exits 2" 2 $?
python3 -I "$R" > /dev/null 2>&1; expect "no arguments exits 2" 2 $?
exit $failed
