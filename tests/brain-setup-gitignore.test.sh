#!/bin/sh
# plugin/skills/brain-setup: step 2b's .gitignore merge never alters an existing line (BRAIN-28).
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
R=$(cd "$(dirname "$0")/.." && pwd)
. "$(dirname "$0")/lib.sh" || exit 1
expect() { assert_eq "brain-setup gitignore: $1" "$2" "$3"; }

# The skill's own `if` block, run as it is written there.
awk '/^if \[ -e "\$V\/\.git" \]/ { p = 1 } p { print } p && /^fi$/ { exit }' "$R/plugin/skills/brain-setup/SKILL.md" > "$T/merge.sh"
expect "block found in SKILL.md" "fi" "$(tail -n 1 "$T/merge.sh")"
rules=$(grep -v -e '^#' -e '^$' "$R/plugin/vault-template/.gitignore")
merge() { V="$T/$1" TPL="$R/plugin/vault-template" sh "$T/merge.sh"; }

mkdir "$T/open" "$T/closed" "$T/empty" "$T/fresh" "$T/fresh/.git"
printf 'secret-notes/' > "$T/open/.gitignore"
printf 'secret-notes/\n' > "$T/closed/.gitignore"
: > "$T/empty/.gitignore"

for c in open closed; do
  merge "$c"
  expect "$c last line: existing line intact" "secret-notes/
$rules" "$(cat "$T/$c/.gitignore")"
done
for c in empty fresh; do
  merge "$c"
  expect "$c .gitignore: only the template rules" "$rules" "$(cat "$T/$c/.gitignore")"
done
for c in open closed empty fresh; do
  cp "$T/$c/.gitignore" "$T/before"
  merge "$c"
  expect "$c: a second run adds nothing" "same" "$(cmp -s "$T/before" "$T/$c/.gitignore" && echo same || echo changed)"
done
exit "$failed"
