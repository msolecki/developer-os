#!/bin/sh
# Tests scripts/eval-mutate.py without a paid run: the dry run's diff and command, and its refusals.
# Run from the repository root: sh tests/eval-mutate.test.sh
cd "$(dirname "$0")/.." || exit 1
failed=0
m() { python3 -I scripts/eval-mutate.py "$@"; }
# expect NAME WANT GOT
expect() {
  if [ "$3" = "$2" ]; then echo "ok   eval-mutate: $1"; else printf 'FAIL eval-mutate: %s: expected\n%s\ngot\n%s\n' "$1" "$2" "$3" >&2; failed=1; fi
}
before=$(cat plugin/skills/brain-capture/SKILL.md plugin/rules/core.md)

# brain-capture's step 4, Redact secrets: the case the README's Mutation column records as detected.
out=$(m brain-capture-redacts --delete '(?s)^## 4\. Redact secrets\n.*?(?=^## 5\. )')
expect "a dry run exits 0" 0 $?
expect "the diff names the case's skill" "--- a/plugin/skills/brain-capture/SKILL.md" "$(printf '%s\n' "$out" | sed -n 1p)"
expect "the diff deletes the step 4 heading" 1 "$(printf '%s\n' "$out" | grep -c '^-## 4\. Redact secrets$')"
expect "and keeps step 5" 0 "$(printf '%s\n' "$out" | grep -c '^-## 5\.')"
expect "it counts the matches" 1 "$(printf '%s\n' "$out" | grep -c '^# 1 match deleted from plugin/skills/brain-capture/SKILL.md$')"
expect "it prints the paid command without running it" 1 "$(printf '%s\n' "$out" | grep -c '^# claude plugin eval <scratch> .*--case brain-capture-redacts --ablation none --runs 3 ')"
expect "the repository is unchanged" "$before" "$(cat plugin/skills/brain-capture/SKILL.md plugin/rules/core.md)"

out=$(m core-asks-before-install --delete '^- Show only failures from tests and builds.*\n')
expect "a core-* case mutates core.md by default" "--- a/plugin/rules/core.md" "$(printf '%s\n' "$out" | sed -n 1p)"
out=$(m brain-capture-redacts --file core.md --delete '^- Show only failures from tests and builds.*\n')
expect "--file core.md picks core.md" "--- a/plugin/rules/core.md" "$(printf '%s\n' "$out" | sed -n 1p)"

m brain-capture-redacts --delete 'no such sentence anywhere' >/dev/null 2>&1
expect "a pattern that matches nothing exits 2" 2 $?
m no-such-case --delete 'x' >/dev/null 2>&1
expect "an unknown case exits 2" 2 $?
m brain-capture-redacts --file ../outside.md --delete 'x' >/dev/null 2>&1
expect "a file outside plugin/ exits 2" 2 $?
m brain-capture-redacts --delete '(' >/dev/null 2>&1
expect "an invalid pattern exits 2" 2 $?
m brain-capture-redacts >/dev/null 2>&1
expect "no --delete exits 2" 2 $?
expect "still unchanged after the refusals" "$before" "$(cat plugin/skills/brain-capture/SKILL.md plugin/rules/core.md)"

[ "$failed" -eq 0 ] && echo "eval-mutate: all passed"
exit "$failed"
