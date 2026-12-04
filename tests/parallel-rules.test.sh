#!/bin/sh
# parallel-rules.py: prints rules/parallel.md only in a repository with more than one worktree.
# Target: tests/parallel-rules.test.sh in developer-os (HOOK and ROOT default to the repository layout).
set -u
here=$(cd "$(dirname "$0")" && pwd)
HOOK=${HOOK:-$here/../plugin/hooks/parallel-rules.py}
ROOT=${ROOT:-$here/../plugin}
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fails=0
run() { printf '{"source":"startup","cwd":"%s"}' "$1" | CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK"; }
check() { if [ "$1" = "$2" ]; then echo "ok   $3"; else echo "FAIL $3 (got: $1)"; fails=$((fails+1)); fi; }
has() { case $1 in *"$2"*) echo yes ;; *) echo no ;; esac; }

check "$(run "$t" | wc -c | tr -d ' ')" 0 "outside git: no output"
# No commit: an orphan worktree (git 2.42+) needs none, so no identity or commit hook is involved.
git -C "$t" init -q r
check "$(run "$t/r" | wc -c | tr -d ' ')" 0 "one worktree: no output"
git -C "$t/r" worktree add -q --orphan -b lane "$t/w" || { echo "FAIL setup: git worktree add --orphan"; exit 1; }
check "$(has "$(run "$t/r")" "own git worktree")" yes "two worktrees: parallel rules printed"
check "$(has "$(run "$t/w")" "own git worktree")" yes "inside the second worktree: printed too"
check "$(printf '{"cwd":"%s"}' "$t/r" | DEVELOPER_OS_PARALLEL_RULES=off CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK" | wc -c | tr -d ' ')" 0 "opt-out: no output"
check "$(cd "$t" && printf 'not json' | CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK"; echo "exit=$?")" "exit=0" "bad input outside git: silent, exit 0"
[ "$fails" -eq 0 ] && echo PASS || { echo "$fails FAIL"; exit 1; }
