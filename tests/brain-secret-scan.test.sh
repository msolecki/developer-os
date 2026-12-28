#!/bin/sh
# plugin/skills/brain-capture/secret_scan.py: the skills' secret scan uses guard_core.py's SECRET (T61, T12).
# Tokens are built at run time, so this file holds none for gitleaks to find.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/plugin/skills/brain-capture/secret_scan.py
. "$(dirname "$0")/lib.sh" || exit 1
expect() { assert_eq "secret_scan: $1" "$2" "$3"; }
scan() { printf '%s\n' "$1" | python3 -I "$2" 2>/dev/null; echo "exit=$?"; }

aws="AKIA$(printf 'ABCDEFGHIJKLMNOP')"
pw="$(printf 'pass')word = hunter2hunter"
expect "clean note" "no match
exit=0" "$(scan 'A lesson with no secret.' "$S")"
expect "key on line 2" "line 2: AKIA...
exit=1" "$(scan "first line
key $aws" "$S")"
expect "password assignment" "line 1: pass...
exit=1" "$(scan "$pw" "$S")"
expect "redacted note" "no match
exit=0" "$(scan 'password = [REDACTED]' "$S")"
expect "two hits" "line 1: AKIA...
line 3: pass...
exit=1" "$(scan "$aws
ok
$pw" "$S")"
# A file named as an argument is not scanned, so it must never read as clean.
printf 'key %s\n' "$aws" > "$T/note.md"
expect "a path argument is a usage error, not a clean scan" "usage: secret_scan.py < <file>
exit=2" "$(python3 -I "$S" "$T/note.md" </dev/null 2>&1; echo "exit=$?")"

v=$(printf 'abcd%s' '1234efgh5678')
for k in "AWS_SECRET_ACCESS_KEY=wJalr$v" "SECRET_KEY=django-insecure-$v" "PRIVATE_KEY=$v" "\"secret_key\": \"$v\""; do
  expect "compound key name: ${k%%[=:]*}" "exit=1" "$(scan "$k" "$S" | tail -n 1)"
  h=$(printf '%s\n' "$k" | python3 -I -B -c 'import sys
sys.path.insert(0, sys.argv[1] + "/plugin/skills/session-retro")
import harvest
print(harvest.redact(sys.stdin.read().strip()))' "$R" 2>&1)
  case "$h" in *"$v"*) echo "FAIL harvest: not redacted: $h" >&2; failed=1 ;; *) echo "ok   harvest redacts: ${k%%[=:]*}" ;; esac
done
expect "ordinary assignment stays clean" "no match
exit=0" "$(scan 'token_count = 3' "$S")"
# A bind placeholder or an env reference after `=` is not a secret value (T2).
for k in 'claimToken = :token)' 'api_key = $API_KEY_FROM_ENV' 'secret = ?placeholder'; do
  expect "placeholder stays clean: $k" "exit=0" "$(scan "$k" "$S" | tail -n 1)"
done
# A real value glued behind a placeholder is still a secret.
for k in "$(printf 'pass')word = \${DB}hunter2xyz" "$(printf 'pass')word = \$FOO-realsecret"; do
  expect "glued value is found: $k" "exit=1" "$(scan "$k" "$S" | tail -n 1)"
done
expect "token = literal still matches" "exit=1" "$(scan "token = $v" "$S" | tail -n 1)"
expect "quoted password still matches" "exit=1" "$(scan "$(printf 'pass')word = \"hunter22x\"" "$S" | tail -n 1)"
expect "AWS secret access key still matches" "exit=1" "$(scan "AWS_SECRET_ACCESS_KEY=$(printf 'wJalrXUtnFEMI%s' '/K7MDENG')" "$S" | tail -n 1)"
# sk- inside a word is a note name, not a key: [[verify-task-premises-against-commits]].
expect "sk- inside a word stays clean" "no match
exit=0" "$(scan '[[verify-ta''sk-premises-against-commits]] and [[client-a''sk-for-instructions-before-x]]' "$S")"
sk="s""k-$(printf 'proj%s' 'ABCDEFGHIJKLMNOPQRSTUV')"
expect "sk- key after a space" "line 1: sk-p...
exit=1" "$(scan "key $sk" "$S")"
expect "sk- key after a quote" "line 1: sk-p...
exit=1" "$(scan "OPENAI_KEY='$sk'" "$S")"

same=$(python3 -I -B -c 'import sys
sys.path[:0] = [sys.argv[1] + "/plugin/hooks", sys.argv[1] + "/plugin/skills/brain-capture"]
import guard_core, secret_scan
p = secret_scan.pattern()
print(p.pattern == guard_core.SECRET.pattern and p.flags == guard_core.SECRET.flags)' "$R" 2>&1)
expect "same pattern and flags as guard_core.SECRET" "True" "$same"
grep -q 'AKIA' "$S" && { echo "FAIL secret_scan: secret_scan.py holds a pattern copy" >&2; failed=1; }

mkdir -p "$T/plugin/skills/brain-capture"
cp "$S" "$T/plugin/skills/brain-capture/"
expect "guard_core.py missing" "exit=2" "$(scan "$pw" "$T/plugin/skills/brain-capture/secret_scan.py")"
mkdir -p "$T/plugin/hooks"
printf 'import sys\n' > "$T/plugin/hooks/guard_core.py"
expect "guard_core.py without SECRET" "exit=2" "$(scan "$pw" "$T/plugin/skills/brain-capture/secret_scan.py")"
printf 'SECRET = re.compile(compute())\n' > "$T/plugin/hooks/guard_core.py"
expect "SECRET in another form" "exit=2" "$(scan "$pw" "$T/plugin/skills/brain-capture/secret_scan.py")"
printf 'SECRET = re.compile(r"ab"\n                    r"c\\"d", re.I)\n' > "$T/plugin/hooks/guard_core.py"
expect "split literal with a flag" "line 1: ABC\"...
exit=1" "$(scan 'x ABC"D' "$T/plugin/skills/brain-capture/secret_scan.py")"

grep -q 'skills/brain-capture/secret_scan.py' "$R/plugin/skills/brain-capture/SKILL.md" ||
  { echo "FAIL secret_scan: brain-capture does not call secret_scan.py" >&2; failed=1; }
if grep -rl 'AKIA\[' "$R/plugin/skills" >/dev/null; then
  echo "FAIL secret_scan: a skill holds a copy of the secret pattern:" >&2; grep -rl 'AKIA\[' "$R/plugin/skills" >&2; failed=1
fi
exit $failed
