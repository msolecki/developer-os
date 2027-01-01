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

# BRAIN-38: a comment or a list form of `status:`, `origin:` and `project:` reads like the plain one.
F=$T/forms
mkdir -p "$F/DEV"
form() { printf -- '---\n%b\n---\n' "$2" > "$F/DEV/$1.md"; }
form origin-comment 'status: active\norigin: external # wiki'
form origin-list 'status: active\norigin: [external]'
form origin-block 'status: active\norigin:\n  - external'
form origin-block-comment 'status: active\norigin: # from the wiki\n  # and a remark\n  - "external" # wiki'
form origin-next-line 'status: active\norigin:\n  external # wiki'
form origin-quoted-key 'status: active\n"origin": external'
form origin-spaced 'status: active\norigin : external'
form origin-unknown 'status: active\norigin: web'
form origin-empty 'status: active\norigin: ""'
form origin-none 'status: active\norigin: # none'
form origin-null 'status: active\norigin: null'
form status-comment 'status: archived # old'
form status-list 'status: ["Archived"]'
form status-block 'status:\n  - archived # old'
expect "every written form of origin is external, an unknown one too" "$F/DEV/origin-block-comment.md
$F/DEV/origin-block.md
$F/DEV/origin-comment.md
$F/DEV/origin-list.md
$F/DEV/origin-next-line.md
$F/DEV/origin-quoted-key.md
$F/DEV/origin-spaced.md
$F/DEV/origin-unknown.md" "$(python3 -I "$K" --external "$F")"
expect "an empty origin is not external" "$F/DEV/origin-empty.md
$F/DEV/origin-none.md
$F/DEV/origin-null.md" "$(python3 -I "$K" --status active --not-external "$F")"
expect "a status with a comment or as a list is that status" "$F/DEV/status-block.md
$F/DEV/status-comment.md
$F/DEV/status-list.md" "$(python3 -I "$K" --status archived "$F")"

# The hooks read the same forms: what they list, with which status and origin, for the project written in each form.
H=$T/hooks-forms
mkdir -p "$H/DEV"
hook() { printf -- '---\n%b\nsummary: "s"\n---\n' "$2" > "$H/DEV/$1.md"; }
hook comment 'status: active # ok\nproject: shop # main\norigin: external # wiki'
hook listed 'status: [active]\nproject: [shop, other] # two\norigin: [external]'
hook block 'status:\n  - inbox # to review\nproject:\n  - shop # main\norigin:\n  - web\ncreated: 2999-01-01'
hook dropped 'status: archived # old\nproject: shop'
expect "the hooks read status, origin and project like the plain form" "DEV/block.md inbox external
DEV/comment.md active external
DEV/listed.md active external" "$(python3 -I -B -c 'import sys
sys.path.insert(0, sys.argv[1] + "/plugin/hooks")
import _vault
for n in sorted(_vault.notes(sys.argv[2], "shop")[0], key=lambda n: n[2]):
    print(n[2], n[3], n[5])' "$R" "$H" 2>&1)"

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
