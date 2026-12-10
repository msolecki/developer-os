#!/bin/sh
# state-card.py: after the 2nd compaction of one session the card asks for a fresh session; never before,
# never on resume, and the counter is per session id. Target: tests/state-card-compactions.test.sh (developer-os).
set -u
here=$(cd "$(dirname "$0")" && pwd)
HOOK=${HOOK:-$here/../plugin/hooks/state-card.py}
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
# A temp home and no global or system git config, so the developer's own config cannot change a fixture (T90).
mkdir -p "$t/home"
export HOME="$t/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
git -C "$t" init -q r
export CLAUDE_PLUGIN_DATA="$t/data"
# A crash prints its traceback (T18) into $t/stderr, which must stay empty.
export DEVELOPER_OS_HOOK_TRACE=1
fails=0
run() { printf '{"source":"%s","session_id":"%s","cwd":"%s"}' "$1" "$2" "$t/r" | python3 -I "$HOOK" 2>>"$t/stderr"; }
has() { case $1 in *"$2"*) echo yes ;; *) echo no ;; esac; }
check() { if [ "$1" = "$2" ]; then echo "ok   $3"; else echo "FAIL $3"; fails=$((fails+1)); fi; }
S=aaaaaaaa-1111-2222-3333-444444444444
check "$(has "$(run compact $S)" "Compacted")" no  "1st compaction: no notice"
check "$(has "$(run resume $S)" "Compacted")" no   "resume: no notice, not counted"
check "$(has "$(run compact $S)" "Compacted 2 times")" yes "2nd compaction: notice"
check "$(has "$(run compact bbbbbbbb-1111)" "Compacted")" no "other session: own counter"
# Twice: a path-like id that were taken as a file name would reach a count of 2 at $t/x, outside the data dir.
check "$(has "$(run compact '../../x')" "Compacted")" no "path-like session id: ignored"
check "$(has "$(run compact '../../x')" "Compacted")" no "path-like session id: ignored again"
check "$(ls "$t/data/compactions" | wc -l | tr -d ' ')" 2 "two counter files in the data dir"
check "$(ls -A "$t" | grep -v '^stderr$' | tr '\n' ' ')" "data home r " "nothing written outside the data dir"
: > "$t/notadir"
check "$(has "$(CLAUDE_PLUGIN_DATA="$t/notadir" run compact $S)" "state card")" yes "unusable data dir: card still printed"
# Native Windows has no os.getuid: the counter is off, the card still prints.
nouid=$(printf '{"source":"compact","session_id":"%s","cwd":"%s"}' "$S" "$t/r" |
  python3 -I -c 'import os, runpy, sys; del os.getuid; sys.argv = [sys.argv[1]]; runpy.run_path(sys.argv[0], run_name="__main__")' "$HOOK")
check "$(has "$nouid" "state card")" yes "no os.getuid: card still printed"
# An aged marker that a parallel session prunes first (unlink raises FileNotFoundError) must not zero the count.
C=cccccccc-1111-2222-3333-444444444444
run compact $C >/dev/null
: > "$t/data/compactions/aged"
touch -t 200001010000 "$t/data/compactions/aged"
raced=$(printf '{"source":"compact","session_id":"%s","cwd":"%s"}' "$C" "$t/r" |
  python3 -I -c 'import os, runpy, sys
def gone(p, *a, **k): raise FileNotFoundError(2, "pruned by another session", p)
os.unlink = gone; sys.argv = [sys.argv[1]]; runpy.run_path(sys.argv[0], run_name="__main__")' "$HOOK" 2>>"$t/stderr")
check "$(has "$raced" "Compacted 2 times")" yes "aged marker pruned by another session: count kept"
check "$(cat "$t/stderr" 2>/dev/null)" "" "no run printed to stderr (no crash)"
[ "$fails" -eq 0 ] && echo PASS || { echo "$fails FAIL"; exit 1; }
