#!/bin/sh
# Tests plugin/skills/brain-search/note_keys.py, the status and origin filter of brain-search and brain-compile.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
R=$(cd "$(dirname "$0")/.." && pwd)
K=$R/plugin/skills/brain-search/note_keys.py
. "$(dirname "$0")/lib.sh" || exit 1
expect() { assert_eq "brain-note-keys: $1" "$2" "$3"; }
V=$T/vault
mkdir -p "$V/DEV" "$V/_archive" "$V/.trash"
printf -- '---\nstatus: active\n---\nstatus: archived\norigin: external\n' > "$V/DEV/body.md"
printf -- '---\nstatus: "Archived"\n---\n' > "$V/DEV/quoted.md"
printf -- '---\nstatus: active\norigin: external\n---\n' > "$V/DEV/external.md"
printf -- '---\nstatus: active\norigin: external\n' > "$V/DEV/unclosed.md"
printf 'no frontmatter\n' > "$V/DEV/plain.md"
printf -- '---\nstatus: archived\n---\n' > "$V/_archive/old.md"
printf -- '---\nstatus: archived\n---\n' > "$V/.trash/x.md"
printf -- '---\nstatus: archived\n---\n' > "$V/DEV/readme.txt"
printf -- '---\nstatus: archived\n' > "$V/DEV/unclosed-old.md"
printf '\357\273\277---\nstatus: archived\n---\n' > "$V/DEV/bom-old.md"
printf '\357\273\277---\nstatus: active\n---\n' > "$V/DEV/bom.md"
ln -s quoted.md "$V/DEV/link.md"

expect "status is read from the frontmatter, never the body, and in doubt a note counts as retired" "$V/DEV/bom-old.md
$V/DEV/quoted.md
$V/DEV/unclosed-old.md" "$(python3 -I "$K" --status archived,rejected "$V")"
expect "an unclosed block still counts as external" "$V/DEV/external.md
$V/DEV/unclosed.md" "$(python3 -I "$K" --external "$V")"
expect "a note the hooks read no frontmatter from is not active" "$V/DEV/body.md" "$(python3 -I "$K" --status active --not-external "$V")"
expect "a named note is read wherever it lies" "$V/_archive/old.md" \
  "$(python3 -I "$K" --status archived "$V/_archive/old.md" "$V/DEV/body.md")"
expect "-0 ends each path with a NUL" "$V/DEV/quoted.md|" "$(python3 -I "$K" -0 --status archived "$V/DEV/quoted.md" | tr '\0' '|')"

U="usage: note_keys.py [-0] [--status <status>[,<status>]] [--external | --not-external] <vault or note> ..."
out=$(python3 -I "$K" 2>&1)
expect "no argument is a usage error" "2 $U" "$? $out"
out=$(python3 -I "$K" --state active "$V" 2>&1)
expect "an unknown option is a usage error" "2 $U" "$? $out"
out=$(python3 -I "$K" --status active "$V/DEV/gone.md" "$V/DEV/body.md" 2>&1)
expect "an unreadable note fails the run after the others are read" "2 $V/DEV/gone.md: cannot read (FileNotFoundError)
$V/DEV/body.md" "$? $out"
mkdir "$V/DEV/closed" && chmod 000 "$V/DEV/closed"
out=$(python3 -I "$K" --external "$V" 2>&1 >/dev/null); rc=$?
chmod 755 "$V/DEV/closed"
if [ "$(id -u)" = 0 ]; then echo "ok   brain-note-keys: an unreadable folder: skipped as root"
else expect "an unreadable folder fails the run" "2 $V/DEV/closed: cannot read (PermissionError)" "$rc $out"; fi
exit "$failed"
