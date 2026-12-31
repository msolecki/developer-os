#!/bin/sh
# Tests plugin/skills/brain-search/expired.py, the expiry filter of brain-search and brain-review, with a fixed today.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
R=$(cd "$(dirname "$0")/.." && pwd)
E=$R/plugin/skills/brain-search/expired.py
. "$(dirname "$0")/lib.sh" || exit 1
expect() { assert_eq "brain-expired: $1" "$2" "$3"; }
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
U="usage: expired.py <vault> [<folder>] [--expiring <days>] [<today YYYY-MM-DD>]"
out=$(python3 -I "$E" "$V" no-such-folder 2>&1)
expect "a missing folder is a usage error" "2 $U" "$? $out"
out=$(python3 -I "$E" "$V" 2026-13-45 2>&1)
expect "an impossible today is a usage error" "2 $U" "$? $out"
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

# BRAIN-38: an inbox status with a comment or as a list still expires.
S=$T/status-forms
mkdir -p "$S/_inbox"
printf -- '---\nstatus: inbox # to review\ncreated: 2026-09-01\n---\n' > "$S/_inbox/commented.md"
printf -- '---\nstatus:\n  - inbox\ncreated: 2026-09-01\n---\n' > "$S/_inbox/listed.md"
expect "a status with a comment or as a list expires like the plain one" "$S/_inbox/commented.md: expired 30 days after 2026-09-01
$S/_inbox/listed.md: expired 30 days after 2026-09-01" "$(python3 -I "$E" "$S" _inbox 2026-10-15)"

# BRAIN-26: --expiring lists only the notes not expired today that end within <days>, inclusive, soonest first.
# The window is the start notice's (today <= end <= today + 7); the file names are not in date order.
V=$T/window
mkdir -p "$V/_inbox"
note _inbox/a-day-7.md inbox 2026-10-10 2026-10-22
note _inbox/b-today.md inbox 2026-10-10 2026-10-15
note _inbox/c-by-created.md inbox 2026-09-20
note _inbox/d-long-expired.md inbox 2026-06-01
note _inbox/e-day-8.md inbox 2026-10-10 2026-10-23
note _inbox/f-yesterday.md inbox 2026-10-10 2026-10-14
note _inbox/g-approved.md active 2026-10-10 2026-10-18
want="$V/_inbox/b-today.md: expires 2026-10-15
$V/_inbox/c-by-created.md: expires 2026-10-20
$V/_inbox/a-day-7.md: expires 2026-10-22"
expect "expiring within 7 days" "$want" "$(python3 -I "$E" "$V" _inbox --expiring 7 2026-10-15 2>&1)"
expect "expiring within 0 days is today alone" "$V/_inbox/b-today.md: expires 2026-10-15" "$(python3 -I "$E" "$V" _inbox --expiring 0 2026-10-15 2>&1)"
# Without a today the window starts on the current date. The date may change before the script runs, so there is a
# note for tomorrow too; its line counts only when the date did change. A vault of its own keeps it from other cases.
clock() { python3 -I -c 'import datetime, sys; print(datetime.date.today() + datetime.timedelta(int(sys.argv[1])))' "$1"; }
now=$(clock 0)
next=$(clock 1)
window=$V
V=$T/clock
mkdir -p "$V/_inbox"
note _inbox/h-now.md inbox "$now" "$now"
note _inbox/h-next.md inbox "$next" "$next"
got=$(python3 -I "$E" "$V" _inbox --expiring 0 2>&1)
want="$V/_inbox/h-now.md: expires $now"
[ "$(clock 0)" = "$next" ] && [ "$got" = "$V/_inbox/h-next.md: expires $next" ] && want=$got
expect "--expiring without a today" "$want" "$got"
V=$window
for bad in "" x -1 1.5 123456; do
  out=$(python3 -I "$E" "$V" _inbox --expiring "$bad" 2026-10-15 2>&1)
  expect "--expiring '$bad' is a usage error" "2 $U" "$? $out"
done
out=$(python3 -I "$E" "$V" _inbox --expiring 2>&1)
expect "--expiring with no value is a usage error" "2 $U" "$? $out"

exit "$failed"
