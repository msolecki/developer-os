#!/bin/sh
# Tests plugin/skills/session-retro/harvest.py against a synthetic transcript (tests/fixtures/session-retro).
# Run from the repository root: sh tests/session-retro-harvest.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
failed=0
today=$(date -u +%F)
R=$(pwd)
H="$R/plugin/skills/session-retro/harvest.py"
mkdir -p "$T/projects/p"
sed "s/@TODAY@/$today/g" tests/fixtures/session-retro/projects/p/s1.jsonl > "$T/projects/p/s1.jsonl"
h() { python3 -I "$H" --root "$T/projects" --cwd /work/demo "$@"; }
# expect NAME WANT GOT
expect() {
  if [ "$3" = "$2" ]; then echo "ok   session-retro harvest: $1"; else printf 'FAIL session-retro harvest: %s: expected\n%s\ngot\n%s\n' "$1" "$2" "$3" >&2; failed=1; fi
}

want=$(printf 'rejection\t%s\t1\tdemo\t-\tuse pnpm here, not npm\nrepeated-error\t%s\t3\tdemo\t-\tRead: File does not exist: <path>\nretraction\t%s\t1\tdemo\t-\tYou'"'"'re right, I misread the lockfile.' "$today" "$today" "$today")
expect "one line per seeded candidate in 14d" "$want" "$(h --since 14d | grep -v '^#')"

want=$(printf 'rejection\t%s\t1\tdemo\t-\tuse pnpm here, not npm\nrejection\t2020-01-01\t1\tdemo\t-\tEdit' "$today")
expect "all adds the 2020 rejection" "$want" "$(h --since all | grep '^rejection')"

h --since bogus >/dev/null 2>&1
expect "a bad --since exits 2" 2 $?
h --since 99999999999d >/dev/null 2>&1
expect "an out-of-range --since exits 2" 2 $?
h --since 14d --all-projects >/dev/null 2>&1
expect "--cwd with --all-projects exits 2" 2 $?

expect "a missing root prints nothing" "" "$(python3 -I "$H" --since all --root "$T/none")"

# r ID DATE CWD TEXT [SESSION]: one assistant retraction line.
r() { printf '{"type":"assistant","uuid":"%s","sessionId":"%s","timestamp":"%sT11:00:00.000Z","cwd":"%s","message":{"content":[{"type":"text","text":"I was wrong about %s."}]}}\n' "$1" "${5:--}" "$2" "$3" "$4"; }

mkdir -p "$T/many/q"
i=0
while [ $i -lt 17 ]; do r "r-$i" "$today" /work/demo "item $i"; i=$((i + 1)); done > "$T/many/q/s.jsonl"
out=$(python3 -I "$H" --since 14d --root "$T/many" --cwd /work/demo)
expect "at most 15 per kind" 15 "$(printf '%s\n' "$out" | grep -c '^retraction')"
expect "the cut is counted" "# 2 more not shown (15 per kind)" "$(printf '%s\n' "$out" | grep '^# 2 more')"

# The cut keeps the newest, wherever the walk finds them: 15 older ones in "a", 2 of today in "z".
old=$(python3 -c 'import datetime; print(datetime.datetime.now(datetime.timezone.utc).date() - datetime.timedelta(days=3))')
mkdir -p "$T/recent/a" "$T/recent/z"
i=0
while [ $i -lt 15 ]; do r "o-$i" "$old" /work/demo "old item $i"; i=$((i + 1)); done > "$T/recent/a/s.jsonl"
{ r n-1 "$today" /work/demo "new item 1" 1234567890abcdef; r n-2 "$today" /work/demo "new item 2" 1234567890abcdef; } > "$T/recent/z/s.jsonl"
out=$(python3 -I "$H" --since 14d --root "$T/recent" --cwd /work/demo)
expect "the newest candidates are kept" 2 "$(printf '%s\n' "$out" | grep -c 'new item')"
expect "the session column holds 8 characters of the id" \
  "$(printf 'retraction\t%s\t1\tdemo\t12345678\tI was wrong about new item 1.' "$today")" \
  "$(printf '%s\n' "$out" | grep 'new item 1')"

# Scope: by default the current repository and its worktrees; other projects only with --all-projects.
mkdir -p "$T/repo/.git/worktrees/wt" "$T/wt/sub" "$T/other" "$T/scope/p"
printf 'gitdir: %s/repo/.git/worktrees/wt\n' "$T" > "$T/wt/.git"
printf '../..\n' > "$T/repo/.git/worktrees/wt/commondir"
{ i=0
  while [ $i -lt 16 ]; do r "x-$i" "$today" "$T/other" "other item $i"; i=$((i + 1)); done
  r m-1 "$today" "$T/repo" "main item"
  r w-1 "$today" "$T/wt/sub" "worktree item"
} > "$T/scope/p/s.jsonl"
out=$(cd "$T/wt" && python3 -I "$H" --since 14d --root "$T/scope")
expect "default scope: no other project" 0 "$(printf '%s\n' "$out" | grep -c 'other item')"
expect "default scope: the worktree joins its repository" \
  "$(printf 'retraction\t%s\t1\trepo\t-\tI was wrong about main item.\nretraction\t%s\t1\trepo\t-\tI was wrong about worktree item.' "$today" "$today")" \
  "$(printf '%s\n' "$out" | grep '^retraction')"
expect "default scope: the footer names it" 1 "$(printf '%s\n' "$out" | grep -c '^# window .*, this repository$')"
out=$(python3 -I "$H" --since 14d --root "$T/scope" --all-projects)
expect "--all-projects: the small project gets its turn" 2 "$(printf '%s\n' "$out" | grep -c '	repo	')"
expect "--all-projects: the big one fills the rest" 13 "$(printf '%s\n' "$out" | grep -c 'other item')"
# A scoped scan json.loads only the lines that may be in scope: 2 of the 18 lines.
loads=$(python3 -I -B -c 'import json, sys
sys.path.insert(0, sys.argv[1])
import harvest
n = [0]
real = json.loads
def counting(*a, **k):
    n[0] += 1
    return real(*a, **k)
harvest.json.loads = counting
found = []
harvest.scan(sys.argv[2], None, harvest.repository(sys.argv[3]), set(), found, [])
print(n[0], len(found))' "$R/plugin/skills/session-retro" "$T/scope/p/s.jsonl" "$T/repo")
expect "scope: out-of-scope lines are not parsed, in-scope ones are" "2 2" "$loads"
# A file that shows only another repository at its start is not read to its end; one that changes in early still counts.
mkdir -p "$T/late/p"
{ i=0
  while [ $i -lt 150 ]; do r "l-$i" "$today" "$T/other" "far item $i"; i=$((i + 1)); done
  r l-m "$today" "$T/repo" "late main item"
} > "$T/late/p/s.jsonl"
out=$(python3 -I "$H" --since 14d --root "$T/late" --cwd "$T/repo")
expect "scope: a file that starts in another repository is read only at its start" 0 "$(printf '%s\n' "$out" | grep -c 'item')"
{ r e-1 "$today" "$T/other" "early other item"; r e-2 "$today" "$T/repo" "early main item"; } > "$T/late/p/s.jsonl"
out=$(python3 -I "$H" --since 14d --root "$T/late" --cwd "$T/repo")
expect "scope: a session that changes into the repository early is kept" 1 "$(printf '%s\n' "$out" | grep -c 'early main item')"

# The fake secrets are assembled at run time, so no secret scanner flags this file.
mkdir -p "$T/secret/p"
key="ghp_$(printf '0123456789abcdefghij')ABCDEFGHIJ"
slack="xox$(printf 'b')-1234-secret-tail"
url="postgres://admin:$(printf 'hunter')22@db.internal:5432/app"
jwt="eyJhbGciOiJIUzI1NiJ9.$(printf 'eyJ')zdWIiOiIxIn0.sig"
pem="-----BEGIN RSA $(printf 'PRIVATE') KEY-----\\nMIIEpAIBAAKCAQEA\\n-----END RSA $(printf 'PRIVATE') KEY-----"
{ printf '{"type":"assistant","uuid":"s-1","timestamp":"%sT10:00:00.000Z","cwd":"/work/demo","message":{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"npm i"}}]}}\n' "$today"
  printf '{"type":"user","uuid":"s-2","timestamp":"%sT10:00:01.000Z","cwd":"/work/demo","toolUseResult":"User rejected tool use","message":{"content":[{"type":"tool_result","tool_use_id":"t1","is_error":true,"content":"the user said: use %s and %s"}]}}\n' "$today" "$key" "$slack"
  printf '{"type":"user","uuid":"s-3","timestamp":"%sT10:00:02.000Z","cwd":"/work/demo","message":{"content":"[Request interrupted by user"}}\n' "$today"
  printf '{"type":"user","uuid":"s-4","timestamp":"%sT10:00:03.000Z","cwd":"/work/demo","message":{"content":"db is %s, mail jan.kowalski@client.example from 192.168.1.20 now"}}\n' "$today" "$url"
  printf '{"type":"assistant","uuid":"s-5","timestamp":"%sT10:00:04.000Z","cwd":"/work/demo","message":{"content":[{"type":"text","text":"I was wrong, token %s and %s end"}]}}\n' "$today" "$jwt" "$pem"
} > "$T/secret/p/s.jsonl"
out=$(python3 -I "$H" --since 14d --root "$T/secret" --cwd /work/demo)
expect "redaction: the rejection reason" \
  "$(printf 'rejection\t%s\t1\tdemo\t-\tuse [REDACTED] and [REDACTED]' "$today")" "$(printf '%s\n' "$out" | grep '^rejection')"
expect "redaction: the interjection" \
  "$(printf 'interjection\t%s\t1\tdemo\t-\tdb is postgres[REDACTED] mail [REDACTED] from [REDACTED] now' "$today")" "$(printf '%s\n' "$out" | grep '^interjection')"
expect "redaction: the retraction" \
  "$(printf 'retraction\t%s\t1\tdemo\t-\tI was wrong, token [REDACTED] and [REDACTED] end' "$today")" "$(printf '%s\n' "$out" | grep '^retraction')"
expect "redaction: nothing secret is left" "" "$(printf '%s\n' "$out" | grep -E 'ghp_|xoxb|hunter22|kowalski|192\.168|eyJ|MIIE')"
# A repeated error is redacted before its paths and digits are normalized; an opener is redacted too.
aws="AKIA$(printf 'ABCD1234EFGH5678')"
mkdir -p "$T/secret2/p"
{ printf '{"type":"user","uuid":"e-0","timestamp":"%sT09:00:00.000Z","cwd":"/work/demo","message":{"content":"deploy with %s please"}}\n' "$today" "$aws"
  printf '{"type":"assistant","uuid":"e-1","timestamp":"%sT10:00:00.000Z","cwd":"/work/demo","message":{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"psql"}},{"type":"tool_use","id":"t2","name":"Bash","input":{"command":"psql"}},{"type":"tool_use","id":"t3","name":"Bash","input":{"command":"git commit -m x"}}]}}\n' "$today"
  for t in t1 t2; do
    printf '{"type":"user","uuid":"e-%s","timestamp":"%sT10:00:01.000Z","cwd":"/work/demo","message":{"content":[{"type":"tool_result","tool_use_id":"%s","is_error":true,"content":"cannot reach %s key %s"}]}}\n' "$t" "$today" "$t" "$url" "$aws"
  done
  printf '{"type":"user","uuid":"e-t3","timestamp":"%sT10:00:02.000Z","cwd":"/work/demo","message":{"content":[{"type":"tool_result","tool_use_id":"t3","content":"[main abc1234] x"}]}}\n' "$today"
} > "$T/secret2/p/s.jsonl"
out=$(python3 -I "$H" --since 14d --root "$T/secret2" --cwd /work/demo)
expect "redaction: a repeated error" \
  "$(printf 'repeated-error\t%s\t2\tdemo\t-\tBash: cannot reach postgres[REDACTED] key [REDACTED]' "$today")" "$(printf '%s\n' "$out" | grep '^repeated-error')"
expect "redaction: an opener" \
  "$(printf 'clean-finish\t%s\t1\tdemo\t-\tdeploy with [REDACTED] please' "$today")" "$(printf '%s\n' "$out" | grep '^clean-finish')"
mkdir -p "$T/bare/skills/session-retro"
cp "$H" "$T/bare/skills/session-retro/harvest.py"
out=$(python3 -I "$T/bare/skills/session-retro/harvest.py" --since 14d --root "$T/secret" --cwd /work/demo)
expect "without guard.py's SECRET every snippet is withheld" \
  "$(printf 'interjection\t%s\t1\tdemo\t-\t[REDACTED]' "$today")" "$(printf '%s\n' "$out" | grep '^interjection')"
expect "without guard.py's SECRET the footer says so" 1 "$(printf '%s\n' "$out" | grep -c '^# snippets withheld')"

exit $failed
