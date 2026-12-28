#!/bin/sh
# Runs the template residue probe of plugin/skills/docs-sync/SKILL.md over filled copies of the project template.
# Run from the repository root: sh tests/docs-sync-residue.test.sh
command -v rg >/dev/null 2>&1 || { [ -n "${CI:-}" ] && { echo "FAIL docs-sync-residue: rg not found" >&2; exit 1; }; echo "SKIP docs-sync-residue: rg not found"; exit 0; }
R=${ROOT:-$PWD}
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
probe=$(sed -n 's/^- Template residue .*`\(rg -n -F [^`]*\)`.*/\1/p' "$R/plugin/skills/docs-sync/SKILL.md")
assert_eq "docs-sync-residue: the probe is found in the skill" yes "$([ -n "$probe" ] && echo yes)"
hits() { (cd "$1" && sh -c "$probe" | sed 's|^\./||; s|:.*||' | LC_ALL=C sort -u); }

# A DESIGN.md whose name and description are filled still holds the template's sample tokens.
mkdir "$T/design"
sed 's/<Project name>/Shop/; s/<One line:[^>]*>/A web shop./' "$R/plugin/project-template/DESIGN.md" > "$T/design/DESIGN.md"
assert_eq "docs-sync-residue: sample design tokens are reported" DESIGN.md "$(hits "$T/design")"
grep -v '^# PLACEHOLDER-TOKENS' "$T/design/DESIGN.md" > "$T/DESIGN.md"
cp "$T/DESIGN.md" "$T/design/DESIGN.md"
assert_eq "docs-sync-residue: replaced tokens without the marker line are clean" "" "$(hits "$T/design")"

# The instructions of an AGENTS.md whose own placeholders are filled are not residue.
mkdir "$T/agents"
sed 's/<Project name>/Shop/; s/<lint, types and tests[^>]*>/make check/; s/<the whole test suite[^>]*>/make test/' \
  "$R/plugin/project-template/AGENTS.md" > "$T/agents/AGENTS.md"
assert_eq "docs-sync-residue: a filled AGENTS.md is clean" "" "$(hits "$T/agents")"
exit "$failed"
