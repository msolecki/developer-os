#!/bin/sh
# state-card.py: after the 2nd compaction of one session the card asks for a fresh session.
set -u
here=$(cd "$(dirname "$0")" && pwd)
HOOK=${HOOK:-$here/../plugin/hooks/state-card.py}
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
# A temp home and no global or system git config, so the developer's own config cannot change a fixture (T90).
mkdir -p "$t/home"
export HOME="$t/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
. "$here/lib.sh" || exit 1
git -C "$t" init -q r
export CLAUDE_PLUGIN_DATA="$t/data"
# A crash prints its traceback (T18) into $t/stderr, which must stay empty.
export DEVELOPER_OS_HOOK_TRACE=1
# Run from a headless session (a lane), the test would inherit its entrypoint; each headless case sets its own.
unset CLAUDE_CODE_ENTRYPOINT
run() { printf '{"source":"%s","session_id":"%s","cwd":"%s"}' "$1" "$2" "$t/r" | python3 -I "$HOOK" 2>>"$t/stderr"; }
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
# Native Windows has no os.getuid.
nouid=$(printf '{"source":"compact","session_id":"%s","cwd":"%s"}' "$S" "$t/r" |
  python3 -I -c 'import os, runpy, sys; del os.getuid; sys.argv = [sys.argv[1]]; runpy.run_path(sys.argv[0], run_name="__main__")' "$HOOK")
check "$(has "$nouid" "state card")" yes "no os.getuid: card still printed"
C=cccccccc-1111-2222-3333-444444444444
run compact $C >/dev/null
: > "$t/data/compactions/aged"
touch -t 200001010000 "$t/data/compactions/aged"
raced=$(printf '{"source":"compact","session_id":"%s","cwd":"%s"}' "$C" "$t/r" |
  python3 -I -c 'import os, runpy, sys
def gone(p, *a, **k): raise FileNotFoundError(2, "pruned by another session", p)
os.remove = gone; sys.argv = [sys.argv[1]]; runpy.run_path(sys.argv[0], run_name="__main__")' "$HOOK" 2>>"$t/stderr")
check "$(has "$raced" "Compacted 2 times")" yes "aged marker pruned by another session: count kept"
# S8-11: the counter is written without following a link planted at its path (the victim is never created or changed).
L=dddddddd-1111-2222-3333-444444444444
mkdir -p "$t/outside"
ln -s "$t/outside/victim" "$t/data/compactions/$L"
run compact $L >/dev/null
check "$([ -e "$t/outside/victim" ] && echo created || echo absent)" absent "a link at the counter path is not written through"
check "$([ -L "$t/data/compactions/$L" ] && echo link || cat "$t/data/compactions/$L")" 1 "the link is replaced by the counter"
# HOOKS-20: a subagent's compaction carries the main session's id and an agent_id; it is not the session's compaction.
sub() { printf '{"agent_id":"%s","source":"compact","session_id":"%s","cwd":"%s"}' "$1" "$2" "$t/r" | python3 -I "$HOOK" 2>>"$t/stderr"; }
E=eeeeeeee-1111-2222-3333-444444444444
run compact $E >/dev/null
first=$(sub a1 $E)
second=$(sub a1 $E)
check "$(has "$first$second" "Compacted")" no "subagent compaction: no fresh-session line"
check "$(has "$second" "state card")" yes "subagent compaction: the rest of the card is printed"
check "$(cat "$t/data/compactions/$E")" 1 "subagent compaction: the session's count is unchanged"
check "$(has "$(run compact $E)" "Compacted 2 times")" yes "the main session's own count goes on"
F=ffffffff-1111-2222-3333-444444444444
sub a2 $F >/dev/null
check "$([ -e "$t/data/compactions/$F" ] && echo created || echo absent)" absent "subagent compaction: no counter file"
# A main session started with `claude --agent` has an agent_type and no agent_id: it is counted.
typed() { printf '{"agent_type":"reviewer","source":"compact","session_id":"%s","cwd":"%s"}' "$F" "$t/r" | python3 -I "$HOOK" 2>>"$t/stderr"; }
typed >/dev/null
check "$(has "$(typed)" "Compacted 2 times")" yes "agent_type without agent_id: counted as the main session"
# HOOKS-30: a headless session (claude -p, a lane) has nobody to open a fresh session, so it is not told to hand over.
H=99999999-1111-2222-3333-444444444444
CLAUDE_CODE_ENTRYPOINT=sdk-cli run compact $H >/dev/null
headless=$(CLAUDE_CODE_ENTRYPOINT=sdk-cli run compact $H)
check "$(has "$headless" "state card")$(has "$headless" "Compacted")$(has "$headless" "fresh session")" yesnono \
  "headless: the card without the fresh-session line"
check "$(cat "$t/data/compactions/$H")" 2 "headless: the compactions are still counted"
check "$(has "$(CLAUDE_CODE_ENTRYPOINT=cli run compact $H)" "Compacted 3 times")" yes "resumed interactively: the line is back"
check "$(cat "$t/stderr" 2>/dev/null)" "" "no run printed to stderr (no crash)"
[ "$failed" -eq 0 ] && echo PASS || exit 1
