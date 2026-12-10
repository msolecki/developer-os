#!/bin/sh
# A test must not depend on the caller's git repository variables: a sandboxed worker (factory's implementer) runs
# the check with GIT_OBJECT_DIRECTORY and GIT_ALTERNATE_OBJECT_DIRECTORIES set, which sent every fixture
# repository's objects to the caller's repository and failed tests/guard.test.sh and tests/brain-index.test.sh.
# Run from anywhere: sh tests/git-env.test.sh
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
failed=0

check() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected $3, got $2" >&2; failed=1; fi
}

# An object directory that exists but belongs to no fixture, and an alternate that is not there.
mkdir -p "$tmp/objects"
out=$(env GIT_OBJECT_DIRECTORY="$tmp/objects" GIT_ALTERNATE_OBJECT_DIRECTORIES="$tmp/none" GIT_CONFIG_COUNT=1 \
  GIT_CONFIG_KEY_0=core.logAllRefUpdates GIT_CONFIG_VALUE_0=false sh "$here/brain-index.test.sh" 2>&1)
check "brain-index.test.sh passes under a caller's git object variables" "$?" 0
case $out in *FAIL*) echo "$out" | grep FAIL >&2; failed=1 ;; esac

# The check hands none of them to the tests it runs.
for v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CONFIG_COUNT; do
  grep -q -e "-u $v " "$here/../scripts/check.sh"
  check "scripts/check.sh unsets $v for the tests" "$?" 0
done

[ "$failed" -eq 0 ] && echo "git-env: all passed"
exit "$failed"
