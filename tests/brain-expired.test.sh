#!/bin/sh
# Tests plugin/skills/brain-search/expired.py, the expiry filter of brain-search and brain-review, with a fixed today.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
R=$(cd "$(dirname "$0")/.." && pwd)
E=$R/plugin/skills/brain-search/expired.py
failed=0
expect() {
  if [ "$3" = "$2" ]; then echo "ok   brain-expired: $1"; else printf 'FAIL brain-expired: %s: expected\n%s\ngot\n%s\n' "$1" "$2" "$3" >&2; failed=1; fi
}
V=$T/vault
mkdir -p "$V/_inbox" "$V/DEV" "$V/_archive" "$V/templates" "$V/.trash"
note() {   # path status created [expires]
  { printf -- '---\nstatus: "%s"\ncreated: %s\n' "$2" "$3"; [ -z "$4" ] || printf 'expires: %s\n' "$4"; printf -- '---\n\nbody\n'; } > "$V/$1"
}
note _inbox/by-created.md inbox 2026-09-14
note _inbox/day-30.md inbox 2026-09-15
note _inbox/by-expires.md inbox 2026-10-10 2026-10-14
note _inbox/expires-today.md inbox 2026-10-10 2026-10-15
note _inbox/later-expires.md inbox 2026-08-01 2026-11-01
# An expires: that is no date, or an impossible one, is invalid: the note falls back to created + 30, as in garden.py.
note _inbox/never.md inbox 2026-09-01 never
note _inbox/impossible.md inbox 2026-09-02 2026-13-45
note _inbox/promoted.md active 2026-01-01
note DEV/stray.md inbox 2026-01-01
note _archive/old.md inbox 2026-01-01
note templates/t.md inbox 2026-01-01
note .trash/x.md inbox 2026-01-01
printf 'status: inbox\ncreated: 2026-01-01\n' > "$V/_inbox/no-frontmatter.md"
printf -- '---\r\nstatus: inbox\r\ncreated: 2026-01-02\r\n---\r\n' > "$V/_inbox/crlf.md"

expect "the whole vault" "$V/DEV/stray.md: expired 30 days after 2026-01-01
$V/_inbox/by-created.md: expired 30 days after 2026-09-14
$V/_inbox/by-expires.md: expired 2026-10-14
$V/_inbox/crlf.md: expired 30 days after 2026-01-02
$V/_inbox/impossible.md: expired 30 days after 2026-09-02
$V/_inbox/never.md: expired 30 days after 2026-09-01" "$(python3 -I "$E" "$V" 2026-10-15)"
expect "one folder" "$V/_inbox/by-created.md: expired 30 days after 2026-09-14
$V/_inbox/by-expires.md: expired 2026-10-14
$V/_inbox/crlf.md: expired 30 days after 2026-01-02
$V/_inbox/impossible.md: expired 30 days after 2026-09-02
$V/_inbox/never.md: expired 30 days after 2026-09-01" "$(python3 -I "$E" "$V" _inbox 2026-10-15)"
out=$(python3 -I "$E" "$V" no-such-folder 2>&1)
expect "a missing folder is a usage error" "2 usage: expired.py <vault> [<folder>] [<today YYYY-MM-DD>]" "$? $out"
out=$(python3 -I "$E" "$V" 2026-13-45 2>&1)
expect "an impossible today is a usage error" "2 usage: expired.py <vault> [<folder>] [<today YYYY-MM-DD>]" "$? $out"
expect "today defaults to the current date" "" "$(python3 -I "$E" "$V" 2>&1 | grep -v ': expired ')"

# ARCH-01: one reading of `expires:` for brain-search and brain-garden (a trailing comment is no reason to call it invalid).
C=$T/commented
mkdir -p "$C/_inbox"
printf -- '---\nstatus: inbox\ncreated: 2026-09-01\nexpires: 2026-10-14 # extended\n---\n' > "$C/_inbox/commented.md"
printf -- '---\ntype: decision\nstatus: inbox\ncreated: 2026-09-01\nupdated: 2026-09-01\nproject: shop\ntags: [x]\nsummary: "x"\nexpires: 2026-10-14 # extended\n---\n' > "$C/_inbox/garden.md"
printf -- '---\nstatus: inbox\ncreated: 2026-09-01T09:00:00\n---\n' > "$C/_inbox/stamp.md"
printf -- '---\nstatus: inbox\ncreated: 2026-09-01x\n---\n' > "$C/_inbox/glued.md"
expect "a date with a trailing comment or a time is valid; one with text glued on is not" "$C/_inbox/commented.md: expired 2026-10-14
$C/_inbox/garden.md: expired 2026-10-14
$C/_inbox/stamp.md: expired 30 days after 2026-09-01" "$(python3 -I "$E" "$C" _inbox 2026-10-15)"
expect "brain-garden reads it the same way" "0 1" "$(python3 -I "$R/plugin/skills/brain-garden/garden.py" "$C" 2026-10-15 | grep -c 'invalid expires') $(python3 -I "$R/plugin/skills/brain-garden/garden.py" "$C" 2026-10-15 | grep -c 'garden.md: expired 2026-10-14')"

# BRAIN-19: the status is read in lower case and a fence may end in blanks, as the hooks read them.
H=$T/hooks-read
mkdir -p "$H/_inbox"
printf -- '---  \nstatus: Inbox\ncreated: 2026-09-01\n---\t\n' > "$H/_inbox/upper.md"
expect "a status in another case and a fence with trailing blanks are read as the hooks read them" "$H/_inbox/upper.md: expired 30 days after 2026-09-01" "$(python3 -I "$E" "$H" _inbox 2026-10-15)"

exit "$failed"
