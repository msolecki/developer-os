#!/bin/sh
# state-card.py: after the 2nd compaction of one session the card asks for a fresh session; never before,
# never on resume, and the counter is per session id. Target: tests/state-card-compactions.test.sh (developer-os).
set -u
here=$(cd "$(dirname "$0")" && pwd)
HOOK=${HOOK:-$here/../plugin/hooks/state-card.py}
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
git -C "$t" init -q r
export CLAUDE_PLUGIN_DATA="$t/data"
fails=0
run() { printf '{"source":"%s","session_id":"%s","cwd":"%s"}' "$1" "$2" "$t/r" | python3 -I "$HOOK"; }
has() { case $1 in *"$2"*) echo yes ;; *) echo no ;; esac; }
check() { if [ "$1" = "$2" ]; then echo "ok   $3"; else echo "FAIL $3"; fails=$((fails+1)); fi; }
S=aaaaaaaa-1111-2222-3333-444444444444
check "$(has "$(run compact $S)" "Compacted")" no  "1st compaction: no notice"
check "$(has "$(run resume $S)" "Compacted")" no   "resume: no notice, not counted"
check "$(has "$(run compact $S)" "Compacted 2 times")" yes "2nd compaction: notice"
check "$(has "$(run compact bbbbbbbb-1111)" "Compacted")" no "other session: own counter"
check "$(has "$(run compact '../../x')" "Compacted")" no "path-like session id: ignored"
check "$(ls "$t/data/compactions" | wc -l | tr -d ' ')" 2 "two counter files, none outside the data dir"
: > "$t/notadir"
check "$(has "$(CLAUDE_PLUGIN_DATA="$t/notadir" run compact $S)" "state card")" yes "unusable data dir: card still printed"
[ "$fails" -eq 0 ] && echo PASS || { echo "$fails FAIL"; exit 1; }
