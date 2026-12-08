#!/bin/sh
# plugin/skills/brain-capture/secret_scan.py: the skills' secret scan uses the guard's SECRET, defined in
# plugin/hooks/guard_core.py (T61, T12).
# Tokens are built at run time, so this file holds none for gitleaks to find.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/plugin/skills/brain-capture/secret_scan.py
failed=0
expect() {
  if [ "$3" = "$2" ]; then echo "ok   secret_scan: $1"; else printf 'FAIL secret_scan: %s: expected\n%s\ngot\n%s\n' "$1" "$2" "$3" >&2; failed=1; fi
}
scan() { printf '%s\n' "$1" | python3 -I "$2" 2>/dev/null; echo "exit=$?"; }

aws="AKIA$(printf 'ABCDEFGHIJKLMNOP')"
pw="$(printf 'pass')word = hunter2hunter"
expect "clean note" "no match
exit=0" "$(scan 'A lesson with no secret.' "$S")"
expect "key on line 2" "line 2: AKIA...
exit=1" "$(scan "first line
key $aws" "$S")"
expect "password assignment" "line 1: pass...
exit=1" "$(scan "$pw" "$S")"
expect "redacted note" "no match
exit=0" "$(scan 'password = [REDACTED]' "$S")"
expect "two hits" "line 1: AKIA...
line 3: pass...
exit=1" "$(scan "$aws
ok
$pw" "$S")"

# The pattern is guard_core.py's SECRET as the hook compiles it, read from its text rather than copied.
same=$(python3 -I -B -c 'import sys
sys.path[:0] = [sys.argv[1] + "/plugin/hooks", sys.argv[1] + "/plugin/skills/brain-capture"]
import guard_core, secret_scan
p = secret_scan.pattern()
print(p.pattern == guard_core.SECRET.pattern and p.flags == guard_core.SECRET.flags)' "$R" 2>&1)
expect "same pattern and flags as guard_core.SECRET" "True" "$same"
grep -q 'AKIA' "$S" && { echo "FAIL secret_scan: secret_scan.py holds a pattern copy" >&2; failed=1; }

# A scan that cannot load guard_core.py exits 2, never 0 or 1.
mkdir -p "$T/plugin/skills/brain-capture"
cp "$S" "$T/plugin/skills/brain-capture/"
expect "guard_core.py missing" "exit=2" "$(scan "$pw" "$T/plugin/skills/brain-capture/secret_scan.py")"
mkdir -p "$T/plugin/hooks"
printf 'import sys\n' > "$T/plugin/hooks/guard_core.py"
expect "guard_core.py without SECRET" "exit=2" "$(scan "$pw" "$T/plugin/skills/brain-capture/secret_scan.py")"
printf 'SECRET = re.compile(compute())\n' > "$T/plugin/hooks/guard_core.py"
expect "SECRET in another form" "exit=2" "$(scan "$pw" "$T/plugin/skills/brain-capture/secret_scan.py")"
# Literals over several lines, an escaped quote and a flag are read as Python reads them.
printf 'SECRET = re.compile(r"ab"\n                    r"c\\"d", re.I)\n' > "$T/plugin/hooks/guard_core.py"
expect "split literal with a flag" "line 1: ABC\"...
exit=1" "$(scan 'x ABC"D' "$T/plugin/skills/brain-capture/secret_scan.py")"

# brain-capture's step 5 runs the script, and no skill keeps a regex copy.
grep -q 'skills/brain-capture/secret_scan.py' "$R/plugin/skills/brain-capture/SKILL.md" ||
  { echo "FAIL secret_scan: brain-capture does not call secret_scan.py" >&2; failed=1; }
if grep -rl 'AKIA\[' "$R/plugin/skills" >/dev/null; then
  echo "FAIL secret_scan: a skill holds a copy of the secret pattern:" >&2; grep -rl 'AKIA\[' "$R/plugin/skills" >&2; failed=1
fi
exit $failed
