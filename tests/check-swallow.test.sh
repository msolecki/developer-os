#!/bin/sh
# Tests scripts/check-swallow.py, which the Silent handlers stage of scripts/check.sh runs on every plugin/*.py (D6):
# an except handler whose body only passes says why in a comment.
# Run from the repository root: sh tests/check-swallow.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
script=$(cd "$(dirname "$0")/.." && pwd)/scripts/check-swallow.py

# expect NAME WANT(pass|fail) TEXT SOURCE: writes SOURCE to x.py and runs the script on it.
expect() {
  printf '%s\n' "$4" > "$T/x.py"
  out=$(python3 "$script" "$T/x.py" 2>&1) && got=pass || got=fail
  case $out in *"$3"*) ;; *) got="$got without '$3'" ;; esac
  if [ "$got" = "$2" ]; then echo "ok   check-swallow: $1"; else echo "FAIL check-swallow: $1: expected $2, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
}

expect "a silent handler without a comment fails" fail "x.py:3: an except handler that only passes" 'try:
    f()
except OSError:
    pass'
expect "a handler whose body is ... fails" fail "x.py:3:" 'try:
    f()
except OSError:
    ...'
expect "a bare except that passes fails" fail "x.py:3:" 'try:
    f()
except:
    pass'
expect "a comment after pass passes" pass "" 'try:
    f()
except OSError:
    pass  # a missing file means no state yet'
expect "a comment on the except line passes" pass "" 'try:
    f()
except OSError:  # a missing file means no state yet
    pass'
expect "a comment line inside the body passes" pass "" 'try:
    f()
except OSError:
    # a missing file means no state yet
    pass'
expect "a comment above the try does not count" fail "x.py:4:" '# reads the state
try:
    f()
except OSError:
    pass'
expect "a handler that does something passes" pass "" 'try:
    f()
except OSError:
    x = 0'
expect "a nested silent handler fails" fail "x.py:7:" 'def g():
    try:
        f()
    except Exception:
        try:
            h()
        except Exception:
            pass'
expect "a file that does not parse fails" fail "does not parse" 'def ('

out=$(python3 "$script" 2>&1) && got=pass || got=fail
if [ "$got" = fail ]; then echo "ok   check-swallow: no file to scan fails"; else echo "FAIL check-swallow: no file to scan passed" >&2; failed=1; fi

[ "$failed" -eq 0 ] && echo "check-swallow: all passed"
exit "$failed"
