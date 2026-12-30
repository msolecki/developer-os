#!/bin/sh
# A test must not depend on the caller's git repository variables, and must not hang the check: a sandboxed worker
# (factory's implementer) runs the check with GIT_OBJECT_DIRECTORY and GIT_ALTERNATE_OBJECT_DIRECTORIES set, which sent
# every fixture repository's objects to the caller's repository and failed tests/guard.test.sh and
# tests/brain-index.test.sh. scripts/run-scrubbed.sh is what scripts/check.sh runs every test and shard through.
# Run from anywhere: sh tests/git-env.test.sh
here=$(cd "$(dirname "$0")" && pwd)
run=$here/../scripts/run-scrubbed.sh
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
. "$here/lib.sh" || exit 1

# check NAME GOT WANT
check() { assert_eq "$1" "$3" "$2"; }

# The caller's variables; the keys of a GIT_CONFIG_COUNT go with it.
set_git_env() {
  export GIT_DIR=$tmp/d GIT_WORK_TREE=$tmp/w GIT_INDEX_FILE=$tmp/i GIT_OBJECT_DIRECTORY=$tmp/o \
    GIT_ALTERNATE_OBJECT_DIRECTORIES=$tmp/a GIT_COMMON_DIR=$tmp/c GIT_NAMESPACE=n GIT_PREFIX=p GIT_CONFIG_COUNT=1 \
    GIT_CONFIG_KEY_0=core.logAllRefUpdates GIT_CONFIG_VALUE_0=false GIT_CONFIG_PARAMETERS="'core.x=y'" GIT_CONFIG=$tmp/g
}
scrubbed='^GIT_(DIR|WORK_TREE|INDEX_FILE|OBJECT_DIRECTORY|ALTERNATE_OBJECT_DIRECTORIES|COMMON_DIR|NAMESPACE|PREFIX|CONFIG|CONFIG_COUNT|CONFIG_PARAMETERS)='

# 1. None of the scrubbed variables reaches the command; the rest of the environment does.
printf '%s\n' 'env | grep "^GIT_" | sort; echo "keep=$KEEP_ME"' > "$tmp/env.test.sh"
out=$(set_git_env; KEEP_ME=yes; export KEEP_ME; sh "$run" 30 sh "$tmp/env.test.sh" 2>&1)
check "the command's exit status" "$?" 0
leaked=$(printf '%s\n' "$out" | grep -E "$scrubbed")
check "no repository-location git variable survives" "$leaked" ""
check "another variable is kept" "$(printf '%s\n' "$out" | grep -c '^keep=yes$')" 1

# A test run directly, without run-scrubbed.sh, must not write to the repository a caller's GIT_DIR names (a git hook sets
# it): `git -C <fixture> config core.hooksPath /dev/null` would turn that repository's hooks off. tests/lib.sh drops the
# same variables. Every other file here loads it (a lanes test through lanes-cases.sh), whether it runs git itself or only
# through a script it calls, and loads it before any line that names git.
out=$(set_git_env; . "$here/lib.sh"; env | grep -E "$scrubbed")
check "lib.sh drops the repository-location git variables" "$out" ""
# unprotected DIR: the .sh files of DIR that never load lib.sh, or name git on an earlier line that is no comment.
unprotected() {
  for f in "$1"/*.sh; do
    [ "${f##*/}" = lib.sh ] || awk -v f="${f##*/}" '/^[[:space:]]*#/ || loaded { next }
      /^\. ".*\/(lib|lanes-cases)\.sh"/ { loaded = 1; next }
      !early && /(^|[^A-Za-z0-9_.-])git([^A-Za-z0-9_-]|$)/ { early = FNR }
      END { if (early) print f ": git on line " early " before lib.sh"; else if (!loaded) print f ": no lib.sh" }' "$f"
  done
}
mkdir "$tmp/scan"
printf '. "$(dirname "$0")/lib.sh" || exit 1\ngit init -q r\n' > "$tmp/scan/good.test.sh"
printf 'sh -c "git  checkout -b x"\n. "$here/lib.sh" || exit 1\n' > "$tmp/scan/late.test.sh"
printf '# . "$here/lib.sh"\nunset GIT_DIR\npython3 x.py\n' > "$tmp/scan/none.test.sh"
check "the scan names a file that loads lib.sh late or never" "$(unprotected "$tmp/scan")" \
  "late.test.sh: git on line 1 before lib.sh
none.test.sh: no lib.sh"
check "every test file loads lib.sh before it names git" "$(unprotected "$here")" ""
(unset GIT_DIR GIT_WORK_TREE; git init -q "$tmp/caller") || exit 1
files() { find "$tmp/caller" -type f -exec cksum {} + | sort; }
before=$(files)
for t in worktree-hooks no-ai-attribution; do
  out=$(GIT_DIR=$tmp/caller/.git; export GIT_DIR; sh "$here/$t.test.sh" 2>&1)
  check "$t.test.sh passes under a caller's GIT_DIR" "$?" 0
  check "$t.test.sh leaves the caller's repository alone" "$(files)" "$before"
done

# 2. A command over the limit is killed with exit 142 and a message that names the limit; a failing one gets none.
printf '%s\n' 'sleep 20' > "$tmp/slow.test.sh"
out=$(sh "$run" 1 sh "$tmp/slow.test.sh" 2>&1)
check "a command over its limit exits 142" "$?" 142
check "the timeout message names the limit" "$(printf '%s\n' "$out" | grep -c 'killed after 1 s')" 1
printf '%s\n' 'exit 3' > "$tmp/fail.test.sh"
out=$(sh "$run" 30 sh "$tmp/fail.test.sh" 2>&1)
check "a failing command keeps its exit status" "$?" 3
check "a failing command gets no timeout message" "$(printf '%s\n' "$out" | grep -c 'killed after')" 0

# A descendant of the command dies with it: the limit kills the whole process group, not only the direct child.
printf '%s\n' 'sleep 30 >/dev/null 2>&1 & echo $! > "$1"; wait' > "$tmp/child.test.sh"
out=$(sh "$run" 1 sh "$tmp/child.test.sh" "$tmp/child.pid" 2>&1)
check "a command with a background child still exits 142" "$?" 142
child=$(cat "$tmp/child.pid" 2>/dev/null)
alive=0
for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  kill -0 "$child" 2>/dev/null || { alive=0; break; }
  alive=1
  perl -e 'select(undef, undef, undef, 0.1)'
done
check "a background child of a killed command does not survive" "$alive" 0
[ -z "$child" ] || kill "$child" 2>/dev/null
# A command that ignores SIGTERM is killed too, and the exit stays 142.
printf '%s\n' 'trap "" TERM; sleep 20 >/dev/null 2>&1 & wait' > "$tmp/stubborn.test.sh"
out=$(sh "$run" 1 sh "$tmp/stubborn.test.sh" 2>&1)
check "a command that ignores SIGTERM still exits 142" "$?" 142

# The direct child dies on the SIGTERM, a grandchild ignores it: the parent still sends SIGKILL to the group.
printf '%s\n' '(trap "" TERM; exec sleep 30) >/dev/null 2>&1 & echo $! > "$1"; sleep 30' > "$tmp/orphan.test.sh"
out=$(sh "$run" 1 sh "$tmp/orphan.test.sh" "$tmp/orphan.pid" 2>&1)
check "a command whose child dies on SIGTERM exits 142" "$?" 142
orphan=$(cat "$tmp/orphan.pid" 2>/dev/null)
alive=0
for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  kill -0 "$orphan" 2>/dev/null || { alive=0; break; }
  alive=1
  perl -e 'select(undef, undef, undef, 0.1)'
done
check "a grandchild that ignores SIGTERM does not survive the limit" "$alive" 0
[ -z "$orphan" ] || kill -9 "$orphan" 2>/dev/null

# A signal to the runner's perl process stops the command's group and exits 128 plus the signal.
printf '%s\n' 'sleep 30 >/dev/null 2>&1 & echo $! > "$1"; wait' > "$tmp/sig.test.sh"
sh "$run" 60 sh "$tmp/sig.test.sh" "$tmp/sig.pid" >/dev/null 2>&1 &
runner=$!
for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  [ -s "$tmp/sig.pid" ] && break
  perl -e 'select(undef, undef, undef, 0.1)'
done
sigchild=$(cat "$tmp/sig.pid" 2>/dev/null)
check "the signal fixture started within 2 s" "$([ -n "$sigchild" ] && echo 1 || echo 0)" 1
kill -TERM "$runner"  # the script execs perl: the runner's pid is the perl process
wait "$runner"
check "a SIGTERM to the runner exits 143" "$?" 143
alive=0
for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  kill -0 "$sigchild" 2>/dev/null || { alive=0; break; }
  alive=1
  perl -e 'select(undef, undef, undef, 0.1)'
done
check "a SIGTERM to the runner stops the command's group" "$alive" 0
[ -z "$sigchild" ] || kill -9 "$sigchild" 2>/dev/null

# A nested run killed by an outer one's limit (3 s, so the fixture starts first) still ends its own group: its grace
# (1 s) ends before the outer SIGKILL (2 s).
printf '%s\n' '(trap "" TERM; exec sleep 30) >/dev/null 2>&1 & echo $! > "$1"; sleep 30' > "$tmp/inner.test.sh"
out=$(sh "$run" 3 sh "$run" 60 sh "$tmp/inner.test.sh" "$tmp/inner.pid" 2>&1)
check "an outer limit over a nested run exits 142" "$?" 142
inner=$(cat "$tmp/inner.pid" 2>/dev/null)
# without this, a fixture that had not started before the limit would pass the check below with nothing to kill
check "the nested fixture started before the outer limit" "$([ -n "$inner" ] && echo 1 || echo 0)" 1
alive=0
for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  kill -0 "$inner" 2>/dev/null || { alive=0; break; }
  alive=1
  perl -e 'select(undef, undef, undef, 0.1)'
done
check "a grandchild of a nested run does not survive the outer limit" "$alive" 0
[ -z "$inner" ] || kill -9 "$inner" 2>/dev/null

# 3. A real test passes under the caller's variables.
out=$(set_git_env; sh "$run" 300 sh "$here/brain-index.test.sh" 2>&1)
check "brain-index.test.sh passes under a caller's git variables" "$?" 0
case $out in *FAIL*) printf '%s\n' "$out" | grep FAIL >&2 ;; esac

[ "$failed" -eq 0 ] && echo "git-env: all passed"
exit "$failed"
