#!/bin/sh
# Tests scripts/check-hooks.py, which the Hook contract stage of scripts/check.sh runs on plugin/hooks (D6): no deny
# or block decision, no exit status 2, and a fail-open __main__ wrapper in every script hooks.json runs.
# Run from the repository root: sh tests/check-hooks.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
H="$T/plugin/hooks"
mkdir -p "$H"
script=$(cd "$(dirname "$0")/.." && pwd)/scripts/check-hooks.py
printf '{"hooks": {"Stop": [{"hooks": [{"type": "command", "command": "python3 \\"${CLAUDE_PLUGIN_ROOT}/hooks/x.py\\""}]}]}}\n' > "$H/hooks.json"
wrapper='

if __name__ == "__main__":
    try:
        code = main()
    except Exception:
        code = 0
    sys.exit(code)'

# expect NAME WANT(pass|fail) TEXT SOURCE [FILE]: writes SOURCE to FILE (x.py, the hook hooks.json runs) and runs the script.
expect() {
  rm -f "$H"/*.py
  printf '%s\n' "$4" > "$H/${5:-x.py}"
  out=$(python3 "$script" "$T" 2>&1) && got=pass || got=fail
  case $out in *"$3"*) ;; *) got="$got without '$3'" ;; esac
  if [ "$got" = "$2" ]; then echo "ok   check-hooks: $1"; else echo "FAIL check-hooks: $1: expected $2, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
}

expect "an ask with additionalContext and a wrapper passes" pass "" 'import json, sys
def main():
    print(json.dumps({"hookSpecificOutput": {"permissionDecision": "ask"}}))
    return 0'"$wrapper"
expect "a deny decision fails" fail "x.py:3: a deny or block decision" 'import json, sys
def main():
    print(json.dumps({"hookSpecificOutput": {"permissionDecision": "deny"}}))
    return 0'"$wrapper"
expect "a block decision in JSON text fails" fail "a deny or block decision" 'import sys
def main():
    sys.stdout.write("{\"decision\": \"block\", \"reason\": \"x\"}")
    return 0'"$wrapper"
expect "sys.exit(2) fails" fail "x.py:3: exit status 2" 'import sys
def main():
    sys.exit(2)'"$wrapper"
expect "raise SystemExit(2) fails" fail "x.py:3: raise SystemExit(2)" 'import sys
def main():
    raise SystemExit(2)'"$wrapper"
expect "raise SystemExit with a non-literal status fails" fail "x.py:4: raise SystemExit" 'import sys
def main():
    code = 2
    raise SystemExit(code)'"$wrapper"
expect "raise SystemExit(0) and a bare SystemExit pass" pass "" 'import sys
def main():
    if sys.argv:
        raise SystemExit(0)
    raise SystemExit'"$wrapper"
expect "main returning 2 fails" fail "main() returns 2" 'import sys
def main():
    return 2'"$wrapper"
expect "a hook without the __main__ wrapper fails" fail "fails open" 'import sys
def main():
    return 0
main()'
expect "a wrapper that re-raises fails" fail "fails open" 'import sys
def main():
    return 0
if __name__ == "__main__":
    try:
        main()
    except Exception:
        raise'
expect "a wrapper that catches only OSError fails" fail "fails open" 'import sys
def main():
    return 0
if __name__ == "__main__":
    try:
        main()
    except OSError:
        pass'
expect "a helper module hooks.json does not run needs no wrapper" pass "" 'def helper():
    return 1' _helper.py
expect "a deny in a helper module fails" fail "_helper.py:2: a deny or block decision" 'def helper():
    return "deny"' _helper.py
expect "the word deny inside prose passes" pass "" '"""Answers ask, never "deny"."""
import sys
def main():
    return 0'"$wrapper"
# The user id comes from _devos.uid() alone, so every hook handles a platform without one the same way.
expect "os.getuid in a hook fails" fail "x.py:3: os.getuid outside _devos.py" 'import os, sys
def main():
    return os.getuid()'"$wrapper"
expect "getattr(os, getuid) in a hook fails" fail "x.py:3: os.getuid outside _devos.py" 'import os, sys
def main():
    return getattr(os, "getuid", None)'"$wrapper"
expect "os.getuid in _devos.py passes" pass "" 'import os
def uid():
    return os.getuid()' _devos.py
expect "the word getuid inside prose passes" pass "" '"""Never calls os.getuid directly."""
import sys
def main():
    return 0'"$wrapper"

# Skill scripts (plugin/skills/**/*.py) follow the user-id rule alone, through their `_uid.py`.
sexpect() {
  rm -rf "$T/plugin/skills"; mkdir -p "$T/plugin/skills/s/sub"
  printf '%s\n' "$4" > "$T/plugin/skills/s/${5:-sub/x.py}"
  out=$(python3 "$script" "$T" 2>&1) && got=pass || got=fail
  case $out in *"$3"*) ;; *) got="$got without '$3'" ;; esac
  if [ "$got" = "$2" ]; then echo "ok   check-hooks: $1"; else echo "FAIL check-hooks: $1: expected $2, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
}
printf 'import sys\ndef main():\n    return 0%s\n' "$wrapper" > "$H/x.py"
sexpect "os.getuid in a skill script fails" fail "x.py:3: os.getuid outside _devos.py and _uid.py" 'import os
def f():
    return os.getuid()'
sexpect "getattr(os, getuid) in a nested skill script fails" fail "os.getuid outside" 'import os
def f():
    return getattr(os, "getuid", None)'
sexpect "os.getuid in a skill's _uid.py passes" pass "" 'import os
def uid():
    return getattr(os, "getuid", lambda: None)()' _uid.py
sexpect "a skill script with the word block and no wrapper passes" pass "" 'def f():
    return "block"'
rm -rf "$T/plugin/skills" "$H/x.py"

# A hooks.json whose commands name no hooks/*.py: the wrapper check would otherwise run on nothing and pass.
cp "$H/hooks.json" "$H/hooks.json.keep"
printf '{"hooks": {"Stop": [{"hooks": [{"type": "command", "command": "python3 hooks/x.py"}]}]}}\n' > "$H/hooks.json"
expect "a hooks.json naming no hook script fails" fail "names no \${CLAUDE_PLUGIN_ROOT}/hooks/*.py" 'import sys
def main():
    return 0'"$wrapper"
mv "$H/hooks.json.keep" "$H/hooks.json"

[ "$failed" -eq 0 ] && echo "check-hooks: all passed"
exit "$failed"
