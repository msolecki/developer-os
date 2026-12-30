#!/bin/sh
# Tests scripts/check-skill-refs.py, which the Step references stage of scripts/check.sh runs: cross-skill step
# numbers and labels resolve and keep their pinned titles, skills are invoked by prefixed name, and
# ${CLAUDE_PLUGIN_ROOT}/ paths exist. Builds a small plugin tree in a temporary directory.
# Run from the repository root: sh tests/check-skill-refs.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
script=$(cd "$(dirname "$0")/.." && pwd)/scripts/check-skill-refs.py

# The target skills: cap with step headings and a nested list under step 2, cyc with numbered top-level steps.
tree() {
  rm -rf "$T/r"
  mkdir -p "$T/r/plugin/skills/cap/tools" "$T/r/plugin/skills/cyc" "$T/r/plugin/skills/use" "$T/r/scripts"
  : > "$T/r/plugin/skills/cap/tools/scan.py"
  printf -- '---\nname: cap\ndescription: x\n---\n## 1. Locate\n\n## 2. Check\n\n1. One?\n2. Two?\n3. Three?\n\n## 3. Redact secrets\n\n## 4. Write the note\n' \
    > "$T/r/plugin/skills/cap/SKILL.md"
  printf -- '---\nname: cyc\ndescription: x\n---\n1. **Trust check.** Read.\n2. Fetch the base.\n3. **Read threads.** Read.\n' \
    > "$T/r/plugin/skills/cyc/SKILL.md"
  printf '# Pins\ncap 3 Redact secrets\ncap 4 Write the note\ncyc 1 Trust check\ncyc 2 Fetch the base\n' \
    > "$T/r/scripts/skill-step-refs.txt"
}
# use TEXT: the body of the referring skill.
use() { printf -- '---\nname: use\ndescription: run the cap skill\n---\n%s\n' "$1" > "$T/r/plugin/skills/use/SKILL.md"; }
# expect NAME WANT(pass|fail) [TEXT]: runs the script on the tree.
expect() {
  out=$(python3 "$script" "$T/r" 2>&1) && got=pass || got=fail
  case $out in *"${3:-}"*) ;; *) got="$got without '${3:-}'" ;; esac
  if [ "$got" = "$2" ]; then echo "ok   skill-refs: $1"; else echo "FAIL skill-refs: $1: expected $2, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
}

valid='Redact as cap'"'"'s step 3 lists, then run cap'"'"'s steps 3 and 4.
Run `developer-os:cyc`: answer its step-2 question; the head is untrusted on cyc'"'"'s step-1 terms.
Read with the **Read threads** step of `developer-os:cyc`, then its **Trust check** step.
Offer the `developer-os:cap` skill. Run `python3 ${CLAUDE_PLUGIN_ROOT}/skills/cap/tools/scan.py`, any of ${CLAUDE_PLUGIN_ROOT}/skills/*/SKILL.md.
The rerun'"'"'s step 9 is no skill. Our own step 7 is ours.'

tree; use "$valid"
expect "pinned numbers, labels, prefixed names and existing paths pass" pass

tree; use "$valid"
sed 's/^## 3\. Redact secrets$/## 3. Check before writing/' "$T/r/plugin/skills/cap/SKILL.md" > "$T/x" && mv "$T/x" "$T/r/plugin/skills/cap/SKILL.md"
expect "a step inserted before a referenced one fails" fail "plugin/skills/use/SKILL.md:5: cap's step 3 is now \"Check before writing\", pinned \"Redact secrets\""

tree; use 'As cap'"'"'s step 9 says.'
expect "a step that does not exist fails" fail "cap has no step 9"

tree; use 'As cap'"'"'s
step 9 says.'
expect "a reference wrapped onto the next line fails" fail "use/SKILL.md:5: cap has no step 9"

tree; use '- As `developer-os:cap`'"'"'s step 8 says.'
expect "a reference to a backticked skill name fails" fail "cap has no step 8"

tree; use 'New lessons go through
cap.'
expect "a bare name wrapped after its verb fails" fail "use/SKILL.md:6: bare skill name cap"

tree; use 'Read with the **Decide**
step of `developer-os:cyc`.'
expect "a wrapped label reference fails" fail "cyc has no step labelled **Decide**"

tree; use "$valid"
printf 'cap 1 Locate\n' >> "$T/r/scripts/skill-step-refs.txt"
expect "a pin no reference uses fails" fail "the pin \`cap 1\` names no reference"

tree; use "$valid"
grep -v '^cyc 2 ' "$T/r/scripts/skill-step-refs.txt" > "$T/x" && mv "$T/x" "$T/r/scripts/skill-step-refs.txt"
expect "a numbered reference without a pin fails" fail "cyc's step 2 (Fetch the base) has no pin"

tree; use 'Read with the **Decide** step of `developer-os:cyc`.'
expect "a label the target lacks fails" fail "cyc has no step labelled **Decide**"

tree; use 'End by offering the `cap` skill.'
expect "a bare name before skill fails" fail "use/SKILL.md:5: bare skill name cap"

tree; use '## 3. Run cyc with those answers'
expect "a bare name after a capitalised verb fails" fail "bare skill name cyc"

tree; use 'New lessons go through cap.'
expect "a bare name after through fails" fail "bare skill name cap"

tree; : > "$T/r/scripts/skill-step-refs.txt"
printf -- '---\r\nname: use\r\ndescription: as cap'"'"'s step 9 says\r\n---\r\nBody.\r\n' > "$T/r/plugin/skills/use/SKILL.md"
expect "a CRLF frontmatter is skipped like an LF one" pass

tree; use "$valid"
mv "$T/r/plugin/skills/cap/tools/scan.py" "$T/r/plugin/skills/cap/tools/scan2.py"
expect "a renamed bundled script fails" fail "\${CLAUDE_PLUGIN_ROOT}/skills/cap/tools/scan.py does not exist"

[ "$failed" -eq 0 ] && echo "check-skill-refs: all passed"
exit "$failed"
