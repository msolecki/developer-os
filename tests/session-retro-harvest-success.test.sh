#!/bin/sh
# Success kinds of plugin/skills/session-retro/harvest.py: accepted and clean-finish.
# Target: tests/session-retro-harvest-success.test.sh in developer-os. Run from the repository root.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
failed=0
d=$(date -u +%F)
H=${HARVEST:-plugin/skills/session-retro/harvest.py}
expect() {
  if [ "$3" = "$2" ]; then echo "ok   harvest success: $1"; else printf 'FAIL harvest success: %s: expected\n%s\ngot\n%s\n' "$1" "$2" "$3" >&2; failed=1; fi
}
u() { printf '{"type":"user","uuid":"%s","timestamp":"%sT10:00:00.000Z","cwd":"/work/demo","message":{"content":%s}}\n' "$1" "$d" "$2"; }
a() { printf '{"type":"assistant","uuid":"%s","timestamp":"%sT10:00:01.000Z","cwd":"/work/demo","message":{"content":%s}}\n' "$1" "$d" "$2"; }
commit='[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"git commit -m fix -- src/a.ts"}}]'
ok='[{"type":"tool_result","tool_use_id":"t1","content":"[main abc1234] fix"}]'

mkdir -p "$T/p/demo"
{ u s1-1 '"Fix the retry in checkout"'
  a s1-2 "$commit"; u s1-3 "$ok"
  a s1-4 '[{"type":"text","text":"Retry fixed with backoff; tests green at abc1234.\nDetails follow."}]'
  u s1-5 '"dzięki, działa"'
} > "$T/p/demo/s1.jsonl"
# A session with a commit and a rejection: no clean-finish.
{ u s2-1 '"Bump the lockfile"'
  a s2-2 '[{"type":"tool_use","id":"t9","name":"Bash","input":{"command":"npm install"}}]'
  printf '{"type":"user","uuid":"s2-3","timestamp":"%sT10:00:02.000Z","cwd":"/work/demo","toolUseResult":"User rejected tool use","message":{"content":[{"type":"tool_result","tool_use_id":"t9","is_error":true,"content":"the user said: use pnpm"}]}}\n' "$d"
  a s2-4 "$commit"; u s2-5 "$ok"
  a s2-6 '[{"type":"text","text":"Committed."}]'
  u s2-7 '"Now also update the README and the changelog for the release please"'
} > "$T/p/demo/s2.jsonl"
# A subagent transcript: its user turns are briefs, so no success kinds.
mkdir -p "$T/p/demo/s3/subagents"
{ u s3-1 '"Brief: fix the lint"'; a s3-2 "$commit"; u s3-3 "$ok"
  a s3-4 '[{"type":"text","text":"Done."}]'; u s3-5 '"ok"'
} > "$T/p/demo/s3/subagents/agent-x.jsonl"

out=$(python3 -I "$H" --since 14d --root "$T/p" | grep -v '^#')
expect "accepted: the turn the user approved" \
  "$(printf 'accepted\t%s\t1\tdemo\tRetry fixed with backoff; tests green at abc1234.' "$d")" "$(printf '%s\n' "$out" | grep '^accepted')"
expect "clean-finish: only the session without trouble" \
  "$(printf 'clean-finish\t%s\t1\tdemo\tFix the retry in checkout' "$d")" "$(printf '%s\n' "$out" | grep '^clean-finish')"
expect "a long follow-up request is not an approval" 1 "$(printf '%s\n' "$out" | grep -c '^accepted')"
expect "failure kinds still reported" 1 "$(printf '%s\n' "$out" | grep -c '^rejection')"
exit $failed
