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
A-07	blocked	its own Check exits 0, a finding merged into it has a Check that was not run: B-02
A-08	red	exit 1
ran 10 commands for 8 entries: 2 done, 2 red, 2 broken, 1 rewrite, 1 blocked" "$(printf '%s\n' "$out" | sed '$d')"
expect "a finished run exits 0" "exit=0" "$(printf '%s\n' "$out" | tail -n 1)"
expect "a done line shows the entry's verdict, another status does not" "V-01	done	exit 0, verdict CONFIRMED
V-02	done	exit 0, verdict NONE
V-03	red	exit 1" \
  "$(run '[{"id": "V-01", "commands": ["test -f a.txt"], "verdict": "CONFIRMED"}, {"id": "V-02", "commands": ["test -f a.txt"], "verdict": "NONE"}, {"id": "V-03", "commands": ["test -f none"], "verdict": "CONFIRMED"}]' | head -n 3)"
run '[{"id": "X", "commands": ["a"], "verdict": "done\nX\tred"}]' > /dev/null; expect "an unknown verdict exits 2" 2 $?

red='[{"id": "S-01", "commands": ["test -f a.txt && sh tests/red.sh"]}]'
out=$(run "$red" | head -n 1)
expect "a script not named with --read is not run" "S-01	unread	tests/red.sh" "$out"
expect "it left no trace" no "$([ -e "$r/ran.log" ] && echo yes || echo no)"
expect "a script named with --read runs once" "S-01	red	exit 1 1" "$(run "$red" --read tests/red.sh | head -n 1) $(grep -c ran "$r/ran.log")"
expect "an untracked script is blocked even with --read" "S-02	blocked	tests/untracked.sh is not a file tracked by git" \
  "$(run '[{"id": "S-02", "commands": ["! sh tests/untracked.sh"]}]' --read tests/untracked.sh | head -n 1)"
expect "an interpreter after a quoted separator is no script, a flag before the path is skipped" "S-03	red	exit 1
S-04	unread	tests/red.sh" \
  "$(run '[{"id": "S-03", "commands": ["grep -q \"a; sh b\" a.txt"]}, {"id": "S-04", "commands": ["test -f a.txt;python3 -I tests/red.sh"]}]' | head -n 2)"
expect "a command that does not parse is blocked" "S-05	blocked	it does not parse as a shell command" \
  "$(run '[{"id": "S-05", "commands": ["grep \"x a.txt"]}]' | head -n 1)"

# A quoted separator is a file name to the shell; shlex hands it over as a separator.
printf 'echo ran >> ran2.log\n' > "$r/;"
for c in 'sh \";\"' 'sh \"|\"' 'sh' 'sh tests/red.sh\rz' 'sh ../x.sh' 'sh /tmp/x.sh'; do
  json='[{"id": "Q-01", "commands": ["'$c'"]}]'
  got=$(run "$json" --read ';' --read tests/red.sh | head -n 1 | cut -f 2)
  expect "a runner without a plain script path is blocked: $c" blocked "$got"
done
expect "the file named ; did not run" no "$([ -e "$r/ran2.log" ] && echo yes || echo no)"

# SEC-40: a recent bash expands the subscript of test -v a second time, so `$''(` runs a command there.
for c in "test -v 'a[\$''(touch ran4.log)]'" "[ -v 'a[\$''(touch ran4.log)]' ]" "test -v 'a[\${ touch ran4.log; }]'" 'test -R x' \
  "! test -v x" "[ -f a.txt -o -v x ]" "test ';' = x -o -v 'a[\$''(touch ran4.log)]'" "test '(' a -a -v 'a[\$''(touch ran4.log)]' ')'"; do
  expect "a test that may run a command is blocked: $c" "T-02	blocked	it uses test in a way that may run a command" \
    "$(run '[{"id": "T-02", "commands": ["'"$c"'"]}]' | head -n 1)"
done
expect "the planted command did not run" no "$([ -e "$r/ran4.log" ] && echo yes || echo no)"
c="test -f a.txt && ! grep -v hello a.txt && grep -qE '^[a-z]+\$' a.txt"
expect "a -v and a bracket expression of grep still run" "T-03	done	exit 0" \
  "$(run '[{"id": "T-03", "commands": ["'"$c"'"]}]' | head -n 1)"

# git ls-files matches a directory by what it holds; an untracked __main__.py in it would run.
mkdir -p "$r/tools"
echo x > "$r/tools/tracked.txt"
git -C "$r" add tools
echo 'open("ran3.log", "w")' > "$r/tools/__main__.py"
expect "a directory is no tracked script" "D-01	blocked	tools is not a file tracked by git no" \
  "$(run '[{"id": "D-01", "commands": ["python3 tools"]}]' --read tools | head -n 1) $([ -e "$r/ran3.log" ] && echo yes || echo no)"

rm -f "$r/ran.log"
expect "an unread script of a merged finding stops the entry before anything runs" "M-01	unread	tests/slow.sh no" \
  "$(run '[{"id": "M-01", "commands": ["sh tests/red.sh", "sh tests/slow.sh"]}]' --read tests/red.sh | head -n 1) $([ -e "$r/ran.log" ] && echo yes || echo no)"
expect "a merged Check that timed out or was blocked keeps its own status" "M-02	timeout	the Check of a finding merged into it: over 1 s
M-03	blocked	the Check of a finding merged into it: tests/untracked.sh is not a file tracked by git" \
  "$(run '[{"id": "M-02", "commands": ["test -f a.txt", "sh tests/slow.sh"]}, {"id": "M-03", "commands": ["test -f a.txt", "sh tests/untracked.sh"]}]' --read tests/slow.sh --timeout 1 | head -n 2)"

echo 'exit "$1"' > "$r/tests/code.sh"
git -C "$r" add tests/code.sh
expect "126 is broken, a plain exit 2 is red" "E-01	broken	exit 126
E-02	red	exit 2" \
  "$(run '[{"id": "E-01", "commands": ["sh tests/code.sh 126"]}, {"id": "E-02", "commands": ["sh tests/code.sh 2"]}]' --read tests/code.sh | head -n 2)"

printf 'sleep 30 &\necho $! > child.pid\nwait\n' > "$r/tests/child.sh"
git -C "$r" add tests/child.sh
run '[{"id": "T-04", "commands": ["sh tests/child.sh"]}]' --read tests/child.sh --timeout 1 > /dev/null
child=$(cat "$r/child.pid" 2>/dev/null)
# kill -0 finds a killed orphan until the system reaps it, so ask for up to 2 s; one that was not killed sleeps for 30.
for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  left=gone
  kill -0 "${child:-$$}" 2>/dev/null && left="alive: ${child:-no pid written}"
  [ "$left" = gone ] && break
  perl -e 'select(undef, undef, undef, 0.1)'
done
expect "a timeout ends the child processes" gone "$left"
[ "$left" = gone ] || kill "$child" 2>/dev/null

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
