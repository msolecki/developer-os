# Shared assertion helper for tests/*.test.sh. Not a test: the check's Hooks stages do not run it.
# Source it before any `cd`, by path: . "$(dirname "$0")/lib.sh" || exit 1
# Plain POSIX sh. A file that cannot source it stops with a non-zero exit, never runs without assertions.

failed=0

# assert_eq NAME WANT GOT: prints "ok   NAME", or FAIL with both values on stderr and sets failed=1.
# A file ends with: exit "$failed". Wrap it in a one-line alias to add a prefix or swap the order:
#   expect() { assert_eq "demo: $1" "$2" "$3"; }
assert_eq() {
  if [ "$3" = "$2" ]; then
    echo "ok   $1"
  else
    printf 'FAIL %s: expected\n%s\ngot\n%s\n' "$1" "$2" "$3" >&2
    failed=1
  fi
}

# check GOT WANT NAME: assert_eq with the value under test first, for the tests that read `check "$(command)" want "name"`.
# A file that reads "check NAME GOT WANT" keeps its own one-line alias after sourcing this (see brain-nudge.test.sh).
check() { assert_eq "$3" "$2" "$1"; }

# has HAYSTACK NEEDLE: prints yes or no, so a case can read: check "$(has "$out" text)" yes "names the text".
has() { case $1 in *"$2"*) echo yes ;; *) echo no ;; esac; }

# A caller's repository-location variables (a git hook sets GIT_DIR, a sandboxed worker GIT_OBJECT_DIRECTORY) would send a
# fixture's `git config` and objects to the caller's repository. The same list as scripts/run-scrubbed.sh.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR \
  GIT_NAMESPACE GIT_PREFIX GIT_CONFIG GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS

# A switch the developer exported (DEVELOPER_OS_PARALLEL_RULES=off) would turn correct code red: a test sets the ones it
# needs after sourcing this. tests/hook-helpers.test.sh compares the list with the hooks.
unset DEVELOPER_OS_BRAIN_INDEX DEVELOPER_OS_CAPTURE_NUDGE DEVELOPER_OS_CAPTURE_NUDGE_MIN DEVELOPER_OS_DELEGATE_RULES \
  DEVELOPER_OS_GUARD_LOG DEVELOPER_OS_NOTICES DEVELOPER_OS_PARALLEL_RULES DEVELOPER_OS_PATTERNS \
  DEVELOPER_OS_REPEAT_FAILURE
