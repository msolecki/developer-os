#!/bin/sh
# parallel-rules.py: prints rules/parallel.md only in a repository with more than one worktree.
set -u
here=$(cd "$(dirname "$0")" && pwd)
HOOK=${HOOK:-$here/../plugin/hooks/parallel-rules.py}
ROOT=${ROOT:-$here/../plugin}
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
CLAUDE_CONFIG_DIR=$t/config; export CLAUDE_CONFIG_DIR  # never the user's own settings.json
# A temp home, no global git config and a fixed identity: the developer's git setup cannot reach the fixtures (T90).
mkdir -p "$t/home"
export HOME="$t/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
# A crash prints its traceback (T18) into $t/stderr, which must stay empty.
export DEVELOPER_OS_HOOK_TRACE=1 CLAUDE_PLUGIN_DATA="$t/data"
fails=0
run() { printf '{"source":"startup","cwd":"%s"}' "$1" | CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK" 2>>"$t/stderr"; }
check() { if [ "$1" = "$2" ]; then echo "ok   $3"; else echo "FAIL $3 (got: $1)"; fails=$((fails+1)); fi; }
has() { case $1 in *"$2"*) echo yes ;; *) echo no ;; esac; }

check "$(run "$t" | wc -c | tr -d ' ')" 0 "outside git: no output"
# An empty commit, not `worktree add --orphan` (git 2.42+): the supported floor is older.
git -C "$t" init -q r
git -C "$t/r" commit -q --allow-empty -m init || { echo "FAIL setup: git commit"; exit 1; }
check "$(run "$t/r" | wc -c | tr -d ' ')" 0 "one worktree: no output"
git -C "$t/r" worktree add -q -b lane "$t/w" || { echo "FAIL setup: git worktree add"; exit 1; }
check "$(has "$(run "$t/r")" "own git worktree")" yes "two worktrees: parallel rules printed"
check "$(has "$(run "$t/w")" "own git worktree")" yes "inside the second worktree: printed too"
# A prunable entry (its directory deleted, `git worktree prune` not run yet) is no second worktree (T43).
git -C "$t" init -q p
git -C "$t/p" commit -q --allow-empty -m init
git -C "$t/p" worktree add -q -b gone "$t/gone" || { echo "FAIL setup: git worktree add"; exit 1; }
rm -rf "$t/gone"
check "$(git -C "$t/p" worktree list --porcelain | grep -c '^prunable')" 1 "setup: git lists the entry as prunable"
check "$(run "$t/p" | wc -c | tr -d ' ')" 0 "one live worktree and a prunable entry: no output"
check "$(printf '{"cwd":"%s"}' "$t/r" | DEVELOPER_OS_PARALLEL_RULES=off CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK" | wc -c | tr -d ' ')" 0 "opt-out: no output"
mkdir -p "$t/off"
printf '{"pluginConfigs":{"developer-os@x":{"options":{"parallel_rules":false}}}}' > "$t/off/settings.json"
check "$(printf '{"cwd":"%s"}' "$t/r" | CLAUDE_CONFIG_DIR=$t/off CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK" | wc -c | tr -d ' ')" 0 \
  "parallel_rules option false: no output"
check "$(cd "$t" && printf 'not json' | CLAUDE_PLUGIN_ROOT=$ROOT python3 -I "$HOOK" 2>>"$t/stderr"; echo "exit=$?")" "exit=0" "bad input outside git: silent, exit 0"
check "$(run "$t/missing"; echo "exit=$?")" "exit=0" "missing cwd: silent, exit 0"
check "$(cat "$t/data/errors.jsonl" 2>/dev/null | wc -l | tr -d ' ')" 0 "missing cwd: no crash-log line"
check "$(cat "$t/stderr" 2>/dev/null)" "" "no run printed to stderr (no crash)"
# HOOKS-13: a parallel.md over the 1800-byte cap prints nothing; a missing one exits 0 (the crash goes to its own log).
mkdir -p "$t/root-big/rules" "$t/root-none/rules"
head -c 1800 /dev/zero | tr '\0' 'a' > "$t/root-big/rules/parallel.md"
check "$(printf '{"cwd":"%s"}' "$t/r" | CLAUDE_PLUGIN_ROOT=$t/root-big python3 -I "$HOOK" 2>>"$t/stderr" | wc -c | tr -d ' ')" 1800 \
  "a parallel.md of exactly 1800 bytes: printed"
head -c 1801 /dev/zero | tr '\0' 'a' > "$t/root-big/rules/parallel.md"
check "$(printf '{"cwd":"%s"}' "$t/r" | CLAUDE_PLUGIN_ROOT=$t/root-big python3 -I "$HOOK" 2>>"$t/stderr" | wc -c | tr -d ' ')" 0 \
  "an oversize (1801-byte) parallel.md: no output"
check "$(printf '{"cwd":"%s"}' "$t/r" | CLAUDE_PLUGIN_ROOT=$t/root-none python3 -I "$HOOK" 2>/dev/null; echo "exit=$?")" "exit=0" \
  "a missing parallel.md: no output, exit 0"
[ "$fails" -eq 0 ] && echo PASS || { echo "$fails FAIL"; exit 1; }
