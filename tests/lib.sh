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
