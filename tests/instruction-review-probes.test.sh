#!/bin/sh
# Tests the history probe in plugin/skills/instruction-review/references/history.md (its ```sh block) against a
# project with hashes, dates and past-change phrasing in its briefings, a line with the provenance marker, and a doc
# outside the briefings.
# Run from the repository root: sh tests/instruction-review-probes.test.sh
command -v rg >/dev/null 2>&1 || { [ -n "${CI:-}" ] && { echo "FAIL instruction-review-probes: rg not found" >&2; exit 1; }; echo "SKIP instruction-review-probes: rg not found"; exit 0; }
ref=${ROOT:-$PWD}/plugin/skills/instruction-review/references/history.md
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
sed -n '/^```sh$/,/^```$/p' "$ref" | grep '^rg ' > "$T/probes"
probe=$(sed -n 1p "$T/probes")
mkdir -p "$T/repo/.claude/agents" "$T/repo/.claude/skills/deploy" "$T/repo/.claude/rules" "$T/repo/packages/api" "$T/repo/docs"
cat > "$T/repo/AGENTS.md" <<'MD'
# Project
- Run the fast check before each commit.
- Freeze the clock in tests (commit 08102e9).
- The history was rewritten on 2026-10-07.
- Evidence: the March incident.
- We used to deploy by hand.
- Kept on purpose (commit 1f37b4be). <!-- provenance -->
MD
printf '@AGENTS.md\n' > "$T/repo/CLAUDE.md"
printf -- '---\nname: reviewer\n---\nRead the diff; seen 2026 in a review.\n' > "$T/repo/.claude/agents/reviewer.md"
printf -- '---\nname: deploy\n---\nUntil now we skipped the tag.\nShip only from main.\n' > "$T/repo/.claude/skills/deploy/SKILL.md"
printf 'The cache no longer exists; do not use it.\n' > "$T/repo/.claude/rules/cache.md"
printf 'Dowód: commit abcdef1.\n' > "$T/repo/packages/api/AGENTS.md"
printf 'Fixed in 08102e9 on 2026-10-07.\n' > "$T/repo/docs/notes.md"
fails=0
check() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1"; printf '  got:  %s\n  want: %s\n' "$2" "$3"; fails=$((fails + 1)); fi
}
check "one probe is in the sh block" "$(wc -l < "$T/probes" | tr -d ' ')" 1
(cd "$T/repo" && sh -c "$probe") > "$T/out" 2> "$T/err"
check "probe exits 0 (a hit)" "$?" 0
check "probe writes nothing to stderr" "$(cat "$T/err")" ""
got=$(sed 's|^\./||' "$T/out" | LC_ALL=C sort | tr '\n' '|')
want=".claude/agents/reviewer.md:4:Read the diff; seen 2026 in a review.|.claude/rules/cache.md:1:The cache no longer exists; do not use it.|.claude/skills/deploy/SKILL.md:4:Until now we skipped the tag.|AGENTS.md:3:- Freeze the clock in tests (commit 08102e9).|AGENTS.md:4:- The history was rewritten on 2026-10-07.|AGENTS.md:5:- Evidence: the March incident.|AGENTS.md:6:- We used to deploy by hand.|packages/api/AGENTS.md:1:Dowód: commit abcdef1.|"
check "probe prints each candidate in the briefings, case-blind for phrases, and skips the marked line and docs/" "$got" "$want"
printf -- '- Ship from main.\n' > "$T/repo/AGENTS.md"
rm -r "$T/repo/.claude" "$T/repo/packages"
(cd "$T/repo" && sh -c "$probe") > "$T/out" 2> "$T/err"
check "clean briefings: probe exits 1 and prints nothing" "$?:$(cat "$T/out" "$T/err")" "1:"
[ "$fails" -eq 0 ] || exit 1
