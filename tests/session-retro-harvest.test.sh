#!/bin/sh
# Tests plugin/skills/session-retro/harvest.py against a synthetic transcript (tests/fixtures/session-retro).
# Run from the repository root: sh tests/session-retro-harvest.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
today=$(date -u +%F)
R=$(pwd)
H="$R/plugin/skills/session-retro/harvest.py"
mkdir -p "$T/projects/p"
sed "s/@TODAY@/$today/g" tests/fixtures/session-retro/projects/p/s1.jsonl > "$T/projects/p/s1.jsonl"
h() { python3 -I "$H" --root "$T/projects" --cwd /work/demo "$@"; }
# expect NAME WANT GOT
expect() { assert_eq "session-retro harvest: $1" "$2" "$3"; }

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

# S8-8: "today" is the local date, as everywhere else in the plugin. One of the POSIX zones UTC+14 and UTC-11 has a
# date other than UTC's at any instant.
for zone in UTC-14 UTC+11; do
  [ "$(TZ=$zone date +%F)" != "$(date -u +%F)" ] && break
done
mkdir -p "$T/empty"
expect "the window footer ends at the local date" "# window all..$(TZ=$zone date +%F), 0 files, all projects" \
  "$(TZ=$zone python3 -I "$H" --since all --all-projects --root "$T/empty")"

# S8-2: a CLAUDE_CONFIG_DIR inside the working directory's repository is ignored (a project's `env` block can set
# it), so ~/.claude is read instead: the empty home reads 0 files, the planted config would read 1.
mkdir -p "$T/gitrepo/.git" "$T/gitrepo/cfg/projects/p" "$T/cfghome/.claude/projects/p"
sed "s/@TODAY@/$today/g" tests/fixtures/session-retro/projects/p/s1.jsonl > "$T/gitrepo/cfg/projects/p/s1.jsonl"
expect "a CLAUDE_CONFIG_DIR inside the repository is not read" "0 files" \
  "$(cd "$T/gitrepo" && HOME=$T/cfghome CLAUDE_CONFIG_DIR=$T/gitrepo/cfg python3 -I "$H" --since all --all-projects | grep -o '[0-9]* files')"
expect "a CLAUDE_CONFIG_DIR outside the repository is read" "1 files" \
  "$(cd "$T/gitrepo" && HOME=$T/none CLAUDE_CONFIG_DIR=$T python3 -I "$H" --since all --all-projects | grep -o '[0-9]* files')"

# `repo` is the one shape the skill pre-approves (`harvest.py" repo *`): it takes --since alone, so nothing after it
# can widen the scope to another project.
expect "repo reads this repository" "# window all..$(date +%F), 0 files, this repository" \
  "$(cd "$T/gitrepo" && HOME=$T/cfghome CLAUDE_CONFIG_DIR= python3 -I "$H" repo --since all)"
for wide in --all-projects "--cwd /work/demo" "--root $T/projects" "--since 1d"; do
  # shellcheck disable=SC2086
  (cd "$T/gitrepo" && HOME=$T/cfghome CLAUDE_CONFIG_DIR= python3 -I "$H" repo --since all $wide >/dev/null 2>&1)
  expect "repo refuses ${wide%% *}" 2 $?
done
python3 -I "$H" repo >/dev/null 2>&1
expect "repo without --since exits 2" 2 $?
expect "the skill pre-approves only the repo shape of harvest.py" 'harvest.py" repo *' \
  "$(grep '^allowed-tools:' "$R/plugin/skills/session-retro/SKILL.md" | grep -o 'harvest\.py"[^)]*')"

# N07: lines that are no user or assistant record name the likely cause on stderr; the exit status stays 0.
mkdir -p "$T/fmt/p"
printf '%s\n%s\n' '{"kind":"msg","id":"1"}' 'not json' > "$T/fmt/p/x.jsonl"
expect "unrecognised transcript lines: one stderr line naming the cause" \
  "harvest.py: read 2 transcript lines but recognised no user or assistant record; the transcript format may have changed" \
  "$(python3 -I "$H" --since all --all-projects --root "$T/fmt" 2>&1 >/dev/null)"
python3 -I "$H" --since all --all-projects --root "$T/fmt" >/dev/null 2>&1
expect "unrecognised transcript lines: exit 0" 0 $?
# A scoped run skips other repositories' records unparsed: they still show the format is known, so no warning.
mkdir -p "$T/foreign/p"
{ printf '%s\n' '{"type":"summary","summary":"x"}'
  printf '{"type":"assistant","uuid":"f-1","timestamp":"%sT11:00:00.000Z","cwd":"/work/elsewhere","message":{"content":[]}}\n' "$today"
} > "$T/foreign/p/s.jsonl"
expect "a scoped run over another repository's records prints nothing on stderr" "" \
  "$(python3 -I "$H" --since all --root "$T/foreign" --cwd /work/none 2>&1 >/dev/null)"
expect "recognised transcripts print nothing on stderr" "" "$(python3 -I "$H" --since all --root "$T/projects" --cwd /work/demo 2>&1 >/dev/null)"

# A record whose message is no object is skipped; the rest of the transcript is still harvested.
mkdir -p "$T/badmsg/p"
{ printf '{"type":"user","timestamp":"%sT10:00:00.000Z","cwd":"/work/demo","message":"plain"}\n' "$today"
  printf '{"type":"assistant","timestamp":"%sT10:00:01.000Z","cwd":"/work/demo","message":["plain"]}\n' "$today"
  printf '{"type":"assistant","timestamp":"%sT11:00:00.000Z","cwd":"/work/demo","message":{"content":[{"type":"text","text":"I was wrong about that."}]}}\n' "$today"
} > "$T/badmsg/p/s.jsonl"
out=$(python3 -I "$H" --since all --all-projects --root "$T/badmsg" 2>&1)
expect "a message that is no object: exit 0" 0 $?
expect "a message that is no object: the next record is harvested" 1 "$(printf '%s\n' "$out" | grep -c 'I was wrong about that')"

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
# PERF-09: most Bash calls name neither word, and reading a command as the shell does is the costly part of a wide scan.
mkdir -p "$T/words/p"
{ for c in 'ls -la' 'npm test' 'git commit -m x' 'gh pr merge 1'; do
    printf '{"type":"assistant","timestamp":"%sT10:00:00.000Z","cwd":"/work/demo","message":{"content":[{"type":"tool_use","id":"c","name":"Bash","input":{"command":"%s"}}]}}\n' "$today" "$c"
  done
} > "$T/words/p/s.jsonl"
parsed=$(python3 -I -B -c 'import sys
sys.path.insert(0, sys.argv[1])
import harvest
seen = []
harvest.finishes = seen.append
harvest.scan(sys.argv[2], None, None, set(), [], {})
print(", ".join(seen))' "$R/plugin/skills/session-retro" "$T/words/p/s.jsonl")
expect "only a command that names commit or merge is read as one" "git commit -m x, gh pr merge 1" "$parsed"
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
# SKILLS-33: a session whose directory is gone may be a removed worktree's: a scoped run counts it. Not counted: a
# session in a directory that exists, one in a removed directory inside this or another repository, one that enters the
# scope later, and a subagent's transcript.
mkdir -p "$T/gone/p/s1/subagents" "$T/else/.git"
r g-8 "$today" "$T/else/removed-dir" "elsewhere" > "$T/gone/p/s6.jsonl"
r g-1 "$today" "$T/removed-wt" "gone one" > "$T/gone/p/s1.jsonl"
r g-2 "$today" "$T/removed-wt/sub" "gone two" > "$T/gone/p/s2.jsonl"
r g-3 "$today" "$T/removed-wt" "gone agent" > "$T/gone/p/s1/subagents/a.jsonl"
r g-4 "$today" "$T/other" "existing" > "$T/gone/p/s3.jsonl"
r g-5 "$today" "$T/repo/removed-dir" "inside" > "$T/gone/p/s4.jsonl"
{ r g-6 "$today" "$T/removed-wt" "before"; r g-7 "$today" "$T/repo" "after"; } > "$T/gone/p/s5.jsonl"
out=$(python3 -I "$H" --since 14d --root "$T/gone" --cwd "$T/repo")
expect "scope: sessions whose directory is gone are counted" \
  "# 2 sessions left out: their directory no longer exists, so their repository is unknown (a removed worktree?); --all-projects reads them" \
  "$(printf '%s\n' "$out" | grep 'left out')"
expect "scope: the window footer stays last" 1 "$(printf '%s\n' "$out" | tail -n 1 | grep -c '^# window ')"
expect "--all-projects leaves no session out" 0 \
  "$(python3 -I "$H" --since 14d --root "$T/gone" --all-projects | grep -c 'left out')"
expect "scope: no left-out line when every directory exists" 0 \
  "$(python3 -I "$H" --since 14d --root "$T/late" --cwd "$T/repo" | grep -c 'left out')"

# The fake secrets are assembled at run time, so no secret scanner flags this file.
mkdir -p "$T/secret/p"
key="ghp_$(printf '0123456789abcdefghij')ABCDEFGHIJ"
slack="xox$(printf 'b')-1234-secret-tail"
url="postgres://admin:$(printf 'hunter')22@db.internal:5432/app"
jwt="eyJhbGciOiJIUzI1NiJ9.$(printf 'eyJ')zdWIiOiIxIn0.sig"
pem="-----BEGIN RSA $(printf 'PRIVATE') KEY-----\\nMIIEpAIBAAKCAQEA\\n-----END RSA $(printf 'PRIVATE') KEY-----"
{ printf '{"type":"assistant","uuid":"s-1","timestamp":"%sT10:00:00.000Z","cwd":"/work/demo","message":{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"npm i"}}]}}\n' "$today"
  printf '{"type":"user","uuid":"s-2","timestamp":"%sT10:00:01.000Z","cwd":"/work/demo","toolUseResult":"User rejected tool use","message":{"content":[{"type":"tool_result","tool_use_id":"t1","is_error":true,"content":"the user said: use %s and %s"}]}}\n' "$today" "$key" "$slack"
  # the agent goes on, so the interrupt below is its own event and not part of the rejection (HARVEST-03)
  printf '{"type":"assistant","uuid":"s-2a","timestamp":"%sT10:00:01.500Z","cwd":"/work/demo","message":{"content":[]}}\n' "$today"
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
# SEC-33: a PuTTY key file goes whole, up to its Private-MAC line, or to the end of a paste cut before that line.
ppk=$(python3 -I -B -c 'import sys
sys.path.insert(0, sys.argv[1])
import harvest
key = "PuTTY-User-Key-File-3: ssh-ed25519\nEncryption: none\nComment: c\nPublic-Lines: 1\nFAKEpublic\nPrivate-Lines: 1\nFAKEprivate\n"
print(" ".join(harvest.redact("before\n" + key + "Private-MAC: 00ff\nafter").split()))
print(" ".join(harvest.redact("before\n" + key).split()))' "$R/plugin/skills/session-retro")
expect "redaction: a PuTTY key file leaves no line, the text around it stays" \
  "$(printf 'before [REDACTED] after\nbefore [REDACTED]')" "$ppk"
mkdir -p "$T/bare/skills/session-retro"
cp "$H" "$T/bare/skills/session-retro/harvest.py"
out=$(python3 -I "$T/bare/skills/session-retro/harvest.py" --since 14d --root "$T/secret" --cwd /work/demo)
expect "without guard.py's SECRET every snippet is withheld" \
  "$(printf 'interjection\t%s\t1\tdemo\t-\t[REDACTED]' "$today")" "$(printf '%s\n' "$out" | grep '^interjection')"
expect "without guard.py's SECRET the footer says so" 1 "$(printf '%s\n' "$out" | grep -c '^# snippets withheld')"

# HARVEST-03: an isMeta record (a skill body) is not the user's words, and a rejection followed by the interrupt line
# is one candidate. Each builder prints one record; `candidates` scans what it reads and drops the footer.
# say TEXT: the user's text. meta TEXT: injected text. intr: the interrupt line. reject REASON: a rejected tool call.
rec() { printf '{"type":"%s","timestamp":"%sT10:00:00.000Z","cwd":"/work/demo",%s}\n' "$1" "$today" "$2"; }
say() { rec user "\"message\":{\"content\":\"$1\"}"; }
meta() { rec user "\"isMeta\":true,\"message\":{\"content\":\"$1\"}"; }
intr() { say '[Request interrupted by user for tool use]'; }
agent() { rec assistant "\"message\":{\"content\":[{\"type\":\"text\",\"text\":\"$1\"}]}"; }
commit() {
  rec assistant '"message":{"content":[{"type":"tool_use","id":"c","name":"Bash","input":{"command":"git commit -m x"}}]}'
  rec user '"message":{"content":[{"type":"tool_result","tool_use_id":"c","content":"ok"}]}'
}
reject() { rec user "\"toolUseResult\":\"User rejected tool use\",\"message\":{\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"t\",\"is_error\":true,\"content\":\"$1\"}]}"; }
candidates() {
  mkdir -p "$T/h3/p"
  cat > "$T/h3/p/s.jsonl"
  python3 -I "$H" --since 14d --root "$T/h3" --cwd /work/demo | grep -v '^#'
}
# line KIND SNIPPET
line() { printf '%s\t%s\t1\tdemo\t-\t%s' "$1" "$today" "$2"; }

expect "isMeta: never the opener" "$(line clean-finish 'fix the build')" \
  "$({ meta 'Base directory for this skill'; say 'fix the build'; commit; } | candidates)"
expect "isMeta: never an interjection snippet, and the pending one stays" "$(line interjection 'use the other file')" \
  "$({ intr; meta 'skill body'; say 'use the other file'; } | candidates)"
expect "isMeta: never an accepted reply" "" \
  "$({ say 'run the tests'; agent 'Done, tests pass.'; meta 'thanks'; } | candidates)"
expect "isMeta: the user's reply after it is still accepted" "$(line accepted 'Done, tests pass.')" \
  "$({ say 'run the tests'; agent 'Done, tests pass.'; meta 'skill body'; say 'ok'; } | candidates)"
expect "isMeta: a tool error is still counted" \
  "$(printf 'repeated-error\t%s\t2\tdemo\t-\t?: boom' "$today")" \
  "$({ for _ in 1 2; do rec user '"isMeta":true,"message":{"content":[{"type":"tool_result","tool_use_id":"e","is_error":true,"content":"boom"}]}'; done; } | candidates)"
expect "rejection then interrupt: one candidate, the next text is its reason" "$(line rejection 'use pnpm')" \
  "$({ reject no; intr; say 'use pnpm'; } | candidates)"
expect "rejection with a reason then interrupt: one candidate, the reason is kept" "$(line rejection 'use pnpm')" \
  "$({ reject 'the user said: use pnpm'; intr; say 'and go on'; } | candidates)"
expect "rejection, isMeta record, interrupt: one candidate" "$(line rejection 'use pnpm')" \
  "$({ reject no; meta 'skill body'; intr; say 'use pnpm'; } | candidates)"
expect "rejection, a parallel call's result, interrupt: one candidate" "$(line rejection 'use pnpm')" \
  "$({ reject no; rec user '"message":{"content":[{"type":"tool_result","tool_use_id":"o","content":"ok"}]}'; intr; say 'use pnpm'; } | candidates)"
want=$(printf '%s\n%s' "$(line interjection 'stop there')" "$(line rejection Edit)")
got=$({ rec assistant '"message":{"content":[{"type":"tool_use","id":"t","name":"Edit","input":{}}]}'
  reject no; agent 'Trying another way.'; intr; say 'stop there'; } | candidates)
expect "an interrupt after the agent went on is still an interjection" "$want" "$got"
want=$(printf '%s\n%s' "$(line interjection 'stop there')" "$(line rejection 'use pnpm')")
expect "a second interrupt after the user's text is still an interjection" "$want" \
  "$({ reject no; intr; say 'use pnpm'; intr; say 'stop there'; } | candidates)"

exit $failed
