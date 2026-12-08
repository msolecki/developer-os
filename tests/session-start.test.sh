#!/bin/sh
# Tests the first SessionStart command in plugin/hooks/hooks.json (the core rules) as shipped: it prints core.md,
# and adds a warning when no working python3 3.8 or later is on PATH, since every other hook then cannot run.
# Run from anywhere: sh tests/session-start.test.sh
here=$(cd "$(dirname "$0")" && pwd)
root=$here/../plugin
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
failed=0

check() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected $3, got $2" >&2; failed=1; fi
}

cmd=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["hooks"]["SessionStart"][0]["hooks"][0]["command"])' "$root/hooks/hooks.json")
check "the command starts with the core rules cat" "${cmd%%&&*}" 'cat "${CLAUDE_PLUGIN_ROOT}/rules/core.md" '

# run BIN: runs the command with only BIN on PATH; sets $out and $code.
run() {
  out=$(env -i PATH="$1" CLAUDE_PLUGIN_ROOT="$root" /bin/sh -c "$cmd" 2>/dev/null)
  code=$?
}
cat_bin=$(command -v cat)
mkdir -p "$tmp/nopy" "$tmp/py" "$tmp/oldpy" "$tmp/badpy"
ln -s "$cat_bin" "$tmp/nopy/cat"
for d in py oldpy badpy; do ln -s "$cat_bin" "$tmp/$d/cat"; done
ln -s "$(command -v python3)" "$tmp/py/python3"
printf '#!/bin/sh\nexit 1\n' > "$tmp/oldpy/python3" && chmod +x "$tmp/oldpy/python3"
printf '#!/bin/sh\nexit 9009\n' > "$tmp/badpy/python3" && chmod +x "$tmp/badpy/python3"
core=$(cat "$root/rules/core.md")

run "$tmp/py"
check "with python3: exit 0" "$code" 0
check "with python3: exactly the core rules" "$out" "$core"

run "$tmp/nopy"
check "without python3: exit 0" "$code" 0
check "without python3: the core rules still print" "$(printf '%s\n' "$out" | head -n "$(printf '%s\n' "$core" | wc -l)")" "$core"
check "without python3: one warning line names setup-check" "$(printf '%s\n' "$out" | grep -c 'python3 .*setup-check')" 1

run "$tmp/oldpy"
check "a python3 that fails (too old) warns" "$(printf '%s\n' "$out" | grep -c 'python3 .*setup-check')" 1
run "$tmp/badpy"
check "a python3 stub that cannot run warns" "$(printf '%s\n' "$out" | grep -c 'python3 .*setup-check')" 1

# Without the rules file the command fails as before, and adds no warning.
mkdir -p "$tmp/fake/rules"
out=$(env -i PATH="$tmp/nopy" CLAUDE_PLUGIN_ROOT="$tmp/fake" /bin/sh -c "$cmd" 2>/dev/null); code=$?
check "missing core.md: non-zero exit" "$([ "$code" -ne 0 ] && echo yes)" yes

[ "$failed" -eq 0 ] && echo PASS || { echo "FAIL"; exit 1; }
