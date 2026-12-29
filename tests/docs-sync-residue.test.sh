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

lines() { (cd "$1" && sh -c "$probe" | sed 's|^\./||' | cut -d: -f1,2); }

# One copy of _Context.md per placeholder outside its comments, with every other placeholder filled, so that
# two placeholders on one line cannot cover for each other.
python3 -I - "$R/plugin/project-template/_Context.md" "$T/context" <<'PY' || exit 1
import pathlib, re, sys

source = pathlib.Path(sys.argv[1]).read_text()
text = re.sub(r"<!--.*?-->", lambda m: "\n" * m[0].count("\n"), source, flags=re.S)
found = list(re.finditer(r"<[^<>]+>", text))
for number, keep in enumerate(found):
    copy = text
    for m in reversed(found):
        if m.start() != keep.start():
            copy = copy[:m.start()] + "filled" + "\n" * m[0].count("\n") + copy[m.end():]
    case = pathlib.Path(sys.argv[2], str(number))
    case.mkdir(parents=True)
    (case / "_Context.md").write_text(copy)
    (case / "line").write_text("%d\n" % (text.count("\n", 0, keep.start()) + 1))
    (case / "placeholder").write_text(" ".join(keep[0].split()) + "\n")
PY
assert_eq "docs-sync-residue: _Context.md has placeholders" yes "$([ -d "$T/context/0" ] && echo yes)"
for case in "$T"/context/*; do
  assert_eq "docs-sync-residue: _Context.md reports $(cat "$case/placeholder")" "_Context.md:$(cat "$case/line")" "$(lines "$case")"
done

mkdir "$T/description"
sed 's/<Project name>/Shop/; /^# PLACEHOLDER-TOKENS/d' "$R/plugin/project-template/DESIGN.md" > "$T/description/DESIGN.md"
line=$(grep -n '<One line:' "$T/description/DESIGN.md" | cut -d: -f1)
assert_eq "docs-sync-residue: an unfilled DESIGN.md description is reported" "DESIGN.md:$line" "$(lines "$T/description")"
exit "$failed"
