#!/bin/sh
# Tests plugin/skills/brain-garden/garden.py: exact output for supersede cycles, expiry, compiled notes, refs, links,
# orphans and stale (waiting for review) markers, with a fixed today.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
R=$(cd "$(dirname "$0")/.." && pwd)
G=$R/plugin/skills/brain-garden/garden.py
. "$(dirname "$0")/lib.sh" || exit 1
expect() { assert_eq "brain-garden: $1" "$2" "$3"; }
garden() { python3 -I "$G" "$1" 2026-10-15; }

V=$T/vault
mkdir -p "$V/_inbox" "$V/DEV" "$V/_archive" "$V/PROJECTS" "$V/templates" "$V/.obsidian" "$V/_views"
note() {   # path status created updated extra-frontmatter body
  printf -- "---\ntype: decision\nstatus: %s\ncreated: %s\nupdated: %s\nproject: shop\ntags: [x]\nsummary: \"x\"\n$5---\n\n%s\n" \
    "$2" "$3" "$4" "$6" > "$V/$1"
}
d=2026-10-14
note DEV/cdn-a.md superseded $d $d 'superseded_by: "[[cdn-b]]"\n' ''
note DEV/cdn-b.md superseded $d $d 'superseded_by: "[[CDN-A]]"\n' ''
note DEV/cdn-c.md superseded $d $d 'superseded_by: "[[cdn-a]]"\n' ''
note DEV/no-target.md superseded $d $d '' ''
note DEV/queue-sqs.md superseded $d $d 'superseded_by: "[[queue-kafka]]"\n' ''
note DEV/queue-old.md superseded $d $d 'superseded_by: "[[gone]]"\n' ''
note _inbox/old.md inbox 2026-09-01 2026-09-01 '' ''
note _inbox/past-expiry.md inbox 2026-10-10 2026-10-10 'expires: 2026-10-12\n' ''
note _inbox/fresh.md inbox $d $d 'expires: 2026-11-13\n' ''
note _inbox/bad-expiry.md inbox $d $d 'expires: soon\n' ''
note _inbox/impossible-expiry.md inbox $d $d 'expires: 2026-13-45\n' ''
note _inbox/wrong-status.md archived $d $d '' ''
note _inbox/approved.md active $d $d 'verified: 2026-10-14\n' ''
note _inbox/approved-old.md active 2026-09-01 2026-09-01 'verified: 2026-09-01\n' ''
note DEV/compiled.md active $d 2026-08-01 'sources:\n  - "[[api-coerce]]"\n  - "[[gone]]"\n' '## Links

- [[gone]]'
sed 's/^tags: \[x\]$/tags: [compiled, x]/' "$V/DEV/compiled.md" > "$T/c" && mv "$T/c" "$V/DEV/compiled.md"
note DEV/api-coerce.md active $d 2026-10-02 '' '[[compiled]]'
note DEV/refs.md active $d $d 'refs:\n  - "my-app:src/x.ts"\n  - /srv/app/x.ts\n  - "app:../up.ts"\n' ''
note DEV/refs-inline.md active $d $d 'refs: ["my-app:src/y.ts", "x:-y"]\nverified: 2026-13-1\n' ''
note DEV/stale.md active $d 2025-01-01 '' ''
note DEV/lonely.md active $d $d '' ''
note DEV/odd.md draft $d $d '' ''
note DEV/archived-here.md archived $d $d '' ''
note DEV/inbox-here.md inbox $d $d '' ''
note DEV/blank-summary.md active $d $d '' ''
sed 's/^summary: "x"$/summary: ""/' "$V/DEV/blank-summary.md" > "$T/c" && mv "$T/c" "$V/DEV/blank-summary.md"
note DEV/bad-type.md active $d $d '' ''
sed 's/^type: decision$/type: memo/' "$V/DEV/bad-type.md" > "$T/c" && mv "$T/c" "$V/DEV/bad-type.md"
printf -- '---\ntype: reference\nstatus: active\n---\n' > "$V/DEV/thin.md"
printf 'no frontmatter, links [[thin]]\n' > "$V/DEV/bare.md"
note _archive/gone.md active $d $d '' ''
note _archive/kept.md archived $d $d '' '[[nowhere-from-archive]]'
note templates/note.md '{{status}}' '' '' '' '[[template-link]]'
note .obsidian/hidden.md active $d $d '' '[[hidden-link]]'
printf '[[view-link-is-not-checked]]\n' > "$V/_views/inbox.md"
note PROJECTS/hub.md active $d $d '' '[[cdn-a]] [[cdn-b]] [[cdn-c]] [[no-target]] [[queue-sqs]] [[queue-old]] [[refs]] [[refs-inline]]
[[stale]] [[odd]] [[blank-summary]] [[bad-type]] [[archived-here]] [[inbox-here]] [[DEV/api-coerce.md|alias]] [[bare]] [[inbox#Heading]] [[ReadMe]]
[[missing]] [[diagram.png]] [[gone]] [[kept]] `[[inline-code]]`
```
[[in-fence]]
```
- [[old]] (waiting for review)
- [[Api-Coerce]] (waiting for review)
- [[vanished]] (waiting for review)'
printf '# Vault\n\n[[hub]]\n' > "$V/README.md"

expect "every check, exact output" "./DEV/archived-here.md: status: archived outside _archive/
./DEV/bad-type.md: invalid type
./DEV/bare.md: no frontmatter
./DEV/blank-summary.md: empty summary
./DEV/inbox-here.md: status: inbox outside _inbox/
./DEV/no-target.md: status: superseded without superseded_by
./DEV/odd.md: invalid status: draft
./DEV/refs-inline.md: invalid verified: 2026-13-1
./DEV/refs-inline.md: invalid refs entry: x:-y
./DEV/refs.md: refs without verified
./DEV/refs.md: invalid refs entry: /srv/app/x.ts
./DEV/refs.md: invalid refs entry: app:../up.ts
./DEV/stale.md: stale, updated 2025-01-01
./DEV/thin.md: missing created
./DEV/thin.md: missing updated
./DEV/thin.md: missing project
./DEV/thin.md: missing tags
./DEV/thin.md: missing summary
./_archive/gone.md: status: active in _archive/
./_inbox/approved-old.md: approved capture in _inbox/ since 2026-09-01 (> 7 days): file it with brain-review
./_inbox/bad-expiry.md: invalid expires: soon
./_inbox/impossible-expiry.md: invalid expires: 2026-13-45
./_inbox/old.md: in _inbox/ since 2026-09-01 (> 7 days)
./_inbox/old.md: expired 30 days after 2026-09-01
./_inbox/past-expiry.md: expired 2026-10-12
./_inbox/wrong-status.md: status: archived in _inbox/
./PROJECTS/hub.md → [[archived-here]]: links to archived note (info)
./PROJECTS/hub.md → [[missing]]: no such note
./PROJECTS/hub.md → [[gone]]: links to archived note (info)
./PROJECTS/hub.md → [[kept]]: links to archived note (info)
./PROJECTS/hub.md → [[vanished]]: no such note
./DEV/cdn-a.md: superseded_by cycle
./DEV/cdn-b.md: superseded_by cycle
./DEV/cdn-c.md: superseded_by leads into a cycle
./DEV/queue-old.md: superseded_by [[gone]]: archived note
./DEV/queue-sqs.md: superseded_by [[queue-kafka]]: no such note
./DEV/compiled.md: compiled 2026-08-01, source [[api-coerce]] updated 2026-10-02
./DEV/compiled.md: source [[gone]] is archived, refresh with brain-compile
./PROJECTS/hub.md → [[Api-Coerce]]: (waiting for review), but the note is not in _inbox/
./PROJECTS/hub.md → [[vanished]]: (waiting for review), but the note is not in _inbox/
./DEV/lonely.md: orphan
totals: notes 20, orphans 1 (5%), inbox 8" "$(garden "$V")"

cp -R "$R/plugin/vault-template" "$T/template"
expect "the vault template has no broken link, marker or frontmatter finding" "" \
  "$(garden "$T/template" | grep -E 'no such note|waiting for review|superseded_by|frontmatter|missing|invalid')"

if command -v git >/dev/null 2>&1; then
  W=$T/repo
  mkdir -p "$W/vault/DEV"
  printf 'vault/DEV/private.md\n' > "$W/.gitignore"
  git -C "$W" init -q
  printf -- '---\ntype: decision\nstatus: active\ncreated: %s\nupdated: %s\nproject: shop\ntags: [x]\nsummary: "x"\n---\n' $d $d > "$W/vault/DEV/private.md"
  cp "$W/vault/DEV/private.md" "$W/vault/DEV/shared.md"
  expect "a git-ignored note is skipped" "./DEV/shared.md: orphan
totals: notes 1, orphans 1 (100%), inbox 0" "$(garden "$W/vault")"
fi

# The fake token is assembled at run time, so no secret scanner flags this file.
loop=$(grep -F 'xargs -0 python3 -I' "$R/plugin/skills/brain-garden/SKILL.md" | sed "s#V='/path/to/vault'#V='$T/scan'#")
case $loop in *"V='$T/scan'; find "*) ;; *) echo "FAIL brain-garden: cannot extract the secret-scan command from SKILL.md" >&2; failed=1;; esac
mkdir -p "$T/scan/templates" "$T/run"
odd="$T/scan/a|b&c.md"
tok="gh""p_0123456789abcdefghijABCDEFGHIJ0123456789"
printf 'token %s\n' "$tok" > "$odd"
printf 'nothing here\n' > "$T/scan/clean.md"
printf 'token %s\n' "$tok" > "$T/scan/it's.md"
printf 'token %s\n' "$tok" > "$T/scan/\$(touch pwned).md"
printf 'token %s\n' "$tok" > "$T/scan/templates/tpl.md"
scan_out=$(cd "$T/run" && CLAUDE_PLUGIN_ROOT="$R/plugin" bash -c "$loop" 2>&1 | sed 's/^exit=123$/exit=1/' | sort)   # GNU xargs says 123, macOS 1
expect "secret-scan command: odd names are printed verbatim, clean and templates/ notes are not" "$(printf '%s\n' "$T/scan/\$(touch pwned).md: line 1: ghp_..." "$odd: line 1: ghp_..." "$T/scan/it's.md: line 1: ghp_..." "exit=1" | sort)" "$scan_out"
pwned=no; for p in "$T/run/pwned" "$T/scan/pwned" "$R/pwned"; do [ -e "$p" ] && pwned=yes; done
expect "secret-scan command: a note named \$(touch pwned) runs nothing" "no" "$pwned"

# In a Markdown table Obsidian writes the alias pipe as \|: [[folder/note\|alias]] links note, not "note\".
P=$T/pipe
mkdir -p "$P/AGENTS/cfo"
printf -- '---\ntype: reference\nstatus: active\ncreated: %s\nupdated: %s\nproject:\ntags: [x]\nsummary: "x"\n---\n' $d $d > "$P/AGENTS/cfo/profile.md"
cp "$P/AGENTS/cfo/profile.md" "$P/AGENTS/team.md"
printf '| cfo | [[cfo/profile\\|cfo]] |\n' >> "$P/AGENTS/team.md"
expect "an escaped table pipe ends the link target" "./AGENTS/team.md: orphan
totals: notes 2, orphans 1 (50%), inbox 0" "$(garden "$P")"
mkdir -p "$P/AGENTS/ceo"
cp "$P/AGENTS/cfo/profile.md" "$P/AGENTS/ceo/lead.md"
printf '| ceo | [[ceo/lead\\#Role]] |\n' >> "$P/AGENTS/team.md"
expect "an escaped heading mark ends the link target" "./AGENTS/team.md: orphan
totals: notes 3, orphans 1 (33%), inbox 0" "$(garden "$P")"

# BRAIN-19: the frontmatter block and the status are read as the hooks read them (plugin/hooks/_notes.py).
F=$T/fm
mkdir -p "$F/DEV"
printf -- '---  \ntype: decision\nstatus: Active\ncreated: %s\nupdated: %s\nproject: shop\ntags: [x]\n---\t\n' $d $d > "$F/DEV/spaced.md"
printf -- '---\ntype: decision\nstatus: active\ncreated: %s\nupdated: %s\nproject: shop\ntags: [x]\nsummary: "x"\n' $d $d > "$F/DEV/unclosed.md"
expect "a fence with trailing blanks is frontmatter; a status in another case is valid; an unclosed block is none" \
"./DEV/spaced.md: missing summary
./DEV/unclosed.md: no frontmatter" "$(garden "$F" | grep -v -e orphan -e totals)"

# BRAIN-15: an unreadable created or updated is reported, not silently never-expiring or never-stale.
D=$T/dates
mkdir -p "$D/_inbox" "$D/DEV"
printf -- '---\ntype: decision\nstatus: inbox\ncreated: 2026-13-45\nupdated: %s\nproject: shop\ntags: [x]\nsummary: "x"\n---\n' $d > "$D/_inbox/bad-created.md"
printf -- '---\ntype: decision\nstatus: active\ncreated: %s\nupdated: soon\nproject: shop\ntags: [x]\nsummary: "x"\n---\n' $d > "$D/DEV/bad-updated.md"
printf -- '---\ntype: decision\nstatus: active\ncreated: %s\nupdated: 2025-01-01T09:00:00\nproject: shop\ntags: [x]\nsummary: "x"\n---\n' $d > "$D/DEV/stamped.md"
expect "an invalid created or updated is reported; a timestamp is compared as a date" "./DEV/bad-updated.md: invalid updated: soon
./DEV/stamped.md: stale, updated 2025-01-01
./_inbox/bad-created.md: invalid created: 2026-13-45" "$(garden "$D" | grep -v -e orphan -e totals)"

# BRAIN-38: status and origin are read as the hooks read them; an origin other than `external` is reported.
O=$T/forms
mkdir -p "$O/DEV"
form() { printf -- '---\ntype: decision\n%b\ncreated: %s\nupdated: %s\nproject: shop\ntags: [x]\nsummary: "x"\n---\n' "$2" $d $d > "$O/DEV/$1.md"; }
form commented 'status: active # ok\norigin: external # wiki'
form listed 'status: [active]\norigin: [external]'
form block 'status:\n  - active\norigin:\n  - external'
form empty 'status: active\norigin: # none'
form unknown 'status: active\norigin: web # page'
expect "a comment or a list reads like the plain form; an unknown origin is invalid" \
"./DEV/unknown.md: invalid origin: web" "$(garden "$O" | grep -v -e orphan -e totals)"

# R-22: a dot in the name is no attachment; only a known attachment extension is skipped.
L=$T/dots
mkdir -p "$L/DEV"
printf -- '---\ntype: decision\nstatus: active\ncreated: %s\nupdated: %s\nproject: shop\ntags: [x]\nsummary: "x"\n---\n\n[[v1.2-notes]] [[diagram.PNG]] [[spec.pdf]] [[a.b.png]]\n' $d $d > "$L/DEV/hub.md"
expect "a broken link with a dot is reported; an attachment is not" "./DEV/hub.md → [[v1.2-notes]]: no such note" "$(garden "$L" | grep -v -e orphan -e totals)"

# BRAIN-25: sources are compared with `compiled:`, so a later `updated` on the compiled note (a promotion) hides
# no source change; without a readable `compiled:` they are compared with `updated`.
C=$T/compiled
mkdir -p "$C/DEV"
comp() {   # name updated extra-frontmatter
  printf -- "---\ntype: knowledge\nstatus: active\ncreated: 2026-12-01\nupdated: %s\nproject: shop\ntags: [compiled]\nsummary: \"x\"\n$3sources:\n  - \"[[source]]\"\n---\n" \
    "$2" > "$C/DEV/$1.md"
}
printf -- '---\ntype: decision\nstatus: active\ncreated: 2026-12-01\nupdated: 2026-12-05\nproject: shop\ntags: [x]\nsummary: "x"\n---\n' > "$C/DEV/source.md"
comp promoted 2026-12-10 'compiled: 2026-12-01\n'
comp current 2026-12-01 'compiled: 2026-12-05\n'
comp legacy 2026-12-01 ''
comp legacy-newer 2026-12-10 ''
comp unreadable 2026-12-01 'compiled: 2026-13-45\n'
expect "a source updated after compiled: is reported even when the compiled note is newer" \
"./DEV/unreadable.md: invalid compiled: 2026-13-45
./DEV/legacy.md: compiled 2026-12-01, source [[source]] updated 2026-12-05
./DEV/promoted.md: compiled 2026-12-01, source [[source]] updated 2026-12-05
./DEV/unreadable.md: compiled 2026-12-01, source [[source]] updated 2026-12-05" "$(garden "$C" | grep -v -e orphan -e totals)"

# A retired source is reported whether it moved to _archive/ or only says `status: archived`, also from `sources:` alone.
A=$T/retired
mkdir -p "$A/DEV" "$A/_archive"
printf -- '---\ntype: decision\nstatus: archived\ncreated: 2026-12-01\nupdated: 2026-12-05\nproject: shop\ntags: [x]\nsummary: "x"\n---\n' > "$A/_archive/moved.md"
cp "$A/_archive/moved.md" "$A/DEV/in-place.md"
printf -- '---\ntype: knowledge\nstatus: active\ncreated: 2026-12-01\nupdated: 2026-12-10\ncompiled: 2026-12-10\nproject: shop\ntags: [compiled]\nsummary: "x"\nsources:\n  - "[[moved]]"\n  - "[[in-place]]"\n---\n' > "$A/DEV/summary.md"
expect "a compiled note whose source was archived is reported" \
"./DEV/in-place.md: status: archived outside _archive/
./DEV/summary.md: source [[moved]] is archived, refresh with brain-compile
./DEV/summary.md: source [[in-place]] is archived, refresh with brain-compile" "$(garden "$A" | grep -v -e orphan -e totals)"
# brain-compile never refreshes a retired compiled note, so the garden does not ask for it.
sed 's/^status: active$/status: superseded\nsuperseded_by: "[[summary]]"/' "$A/DEV/summary.md" > "$A/DEV/replaced.md"
sed 's/^status: active$/status: "Archived"/' "$A/DEV/summary.md" > "$A/DEV/shelved.md"
expect "a superseded or archived compiled note is not reported as out of date" "" "$(garden "$A" | grep -E '(replaced|shelved)\.md: (source|compiled)')"

# SCRIPT-09: a fence indented inside a list item hides its links like one at the start of the line.
I=$T/indented
mkdir -p "$I/DEV"
printf -- '---\ntype: decision\nstatus: active\ncreated: %s\nupdated: %s\nproject: shop\ntags: [x]\nsummary: "x"\n---\n\n- step:\n\n  ```bash\n  [[ -z x ]]\n  ```\n\n\t~~~\n\t[[in-tab-fence]]\n\t~~~\n\n[[after-fences]]\n' $d $d > "$I/DEV/hub.md"
expect "an indented fence hides its links, and a link after it is still read" \
"./DEV/hub.md → [[after-fences]]: no such note" "$(garden "$I" | grep -v -e orphan -e totals)"

# SCRIPT-12: backticks closed on their own line are inline code, not a fence; a fence with an info string still is one.
K=$T/inline-fence
mkdir -p "$K/DEV"
printf -- '---\ntype: decision\nstatus: active\ncreated: %s\nupdated: %s\nproject: shop\ntags: [x]\nsummary: "x"\n---\n\n- s:\n  ```x``` text\n\n[[after-inline]]\n\n```bash title="x"\n[[in-fence]]\n```\n\n~~~ `x`\n[[in-tilde]]\n~~~\n' $d $d > "$K/DEV/hub.md"
expect "a link after inline triple backticks is checked" \
"./DEV/hub.md → [[after-inline]]: no such note" "$(garden "$K" | grep -v -e orphan -e totals)"

# BRAIN-29: a superseded note left in _inbox/ has its superseded_by checked like one in a topic folder.
U=$T/inbox-superseded
mkdir -p "$U/_inbox"
printf -- '---\ntype: decision\nstatus: superseded\ncreated: %s\nupdated: %s\nproject: shop\ntags: [x]\nsummary: "x"\nsuperseded_by: "[[nope]]"\n---\n' $d $d > "$U/_inbox/a.md"
printf -- '---\ntype: decision\nstatus: superseded\ncreated: %s\nupdated: %s\nproject: shop\ntags: [x]\nsummary: "x"\n---\n' $d $d > "$U/_inbox/b.md"
expect "superseded_by is checked for a note in _inbox/" \
"./_inbox/a.md: status: superseded in _inbox/
./_inbox/b.md: status: superseded in _inbox/
./_inbox/b.md: status: superseded without superseded_by
./_inbox/a.md: superseded_by [[nope]]: no such note" "$(garden "$U" | grep -v -e orphan -e totals)"

# BRAIN-33: an active note updated after the day it was verified is listed, with its refs to check again.
M=$T/marked
mkdir -p "$M/DEV" "$M/_inbox"
marked() {   # path status verified extra-frontmatter
  printf -- '---\ntype: decision\nstatus: %s\ncreated: 2026-09-01\nupdated: 2026-10-10\nproject: shop\ntags: [x]\nsummary: "x"\nverified: %s\n%b---\n' \
    "$2" "$3" "$4" > "$M/$1"
}
marked DEV/with-refs.md active 2026-10-01 'refs:\n  - "shop:src/a.ts"\n  - "shop:src/b.ts"\n'
marked DEV/no-refs.md active 2026-10-01 ''
marked DEV/same-day.md active 2026-10-10 ''
marked DEV/replaced.md superseded 2026-10-01 'superseded_by: "[[no-refs]]"\n'
marked _inbox/capture.md active 2026-10-09 ''
expect "a note changed since it was verified is listed with its refs" \
"./DEV/no-refs.md: changed since verified 2026-10-01
./DEV/with-refs.md: changed since verified 2026-10-01, re-check: shop:src/a.ts, shop:src/b.ts
./_inbox/capture.md: changed since verified 2026-10-09" "$(garden "$M" | grep -v -e orphan -e totals -e 'approved capture')"

# SCRIPT-11: a note that cannot be read is named, stays a link target, and the run goes on. Root reads any file.
E=$T/unreadable
mkdir -p "$E/DEV"
printf 'x\n' > "$E/DEV/locked.md"
printf -- '---\ntype: decision\nstatus: active\ncreated: %s\nupdated: %s\nproject: shop\ntags: [x]\nsummary: "x"\n---\n[[locked]]\n' $d $d > "$E/DEV/reader.md"
chmod 000 "$E/DEV/locked.md"
if [ ! -r "$E/DEV/locked.md" ]; then
  out=$(garden "$E" 2>&1)
  expect "an unreadable note is reported and the run goes on" "0 ./DEV/locked.md: cannot read (PermissionError)
./DEV/reader.md: orphan
totals: notes 1, orphans 1 (100%), inbox 0" "$? $out"
fi

# BRAIN-34: garden.py and the hooks judge a refs entry by one rule.
N=$T/refs-rule
mkdir -p "$N/DEV"
refs='app:app/[...slug]/page.tsx app:a..b/c app:src/a:b.ts app:../up.ts app:src/../../up.ts app:src/.. app:/etc/x app:-x app:$x'
{
  printf -- '---\ntype: decision\nstatus: active\ncreated: %s\nupdated: %s\nproject: app\ntags: [x]\nsummary: "x"\nverified: %s\nrefs:\n' $d $d $d
  printf '%s\n' "$refs" | tr ' ' '\n' | sed 's/.*/  - "&"/'
  printf -- '---\n'
} > "$N/DEV/refs.md"
expect "a ref with three dots in a segment is valid; one that leaves the repository is not" \
"./DEV/refs.md: invalid refs entry: app:../up.ts
./DEV/refs.md: invalid refs entry: app:src/../../up.ts
./DEV/refs.md: invalid refs entry: app:src/..
./DEV/refs.md: invalid refs entry: app:/etc/x
./DEV/refs.md: invalid refs entry: app:-x
./DEV/refs.md: invalid refs entry: app:\$x" "$(garden "$N" | grep -v -e orphan -e totals)"
expect "the hooks accept the same entries" "a..b/c app/[...slug]/page.tsx src/a:b.ts" \
  "$(python3 -I -B -c 'import sys
sys.path.insert(0, sys.argv[1] + "/plugin/hooks")
import _notes, _vault
meta = _notes.frontmatter(open(sys.argv[2]).read())
print(*sorted(_vault.refset(meta["refs"], "app")))' "$R" "$N/DEV/refs.md" 2>&1)"

out=$(python3 -I "$G" "$V" yesterday 2>&1)
expect "a bad date is a usage error" "2 usage: garden.py <vault> [<today YYYY-MM-DD>]" "$? $out"
out=$(python3 -I "$G" "$V" 2026-13-45 2>&1)
expect "an impossible date is a usage error" "2 usage: garden.py <vault> [<today YYYY-MM-DD>]" "$? $out"

exit "$failed"
