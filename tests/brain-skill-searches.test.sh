#!/bin/sh
# Runs the rg searches read from the brain skills' shipped SKILL.md files on a temporary vault: they must read
# frontmatter as the hooks do (plugin/hooks/_notes.py).
command -v rg >/dev/null 2>&1 || { [ -n "${CI:-}" ] && { echo "FAIL brain-skill-searches: rg not found" >&2; exit 1; }; echo "SKIP brain-skill-searches: rg not found"; exit 0; }
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/plugin/skills
. "$(dirname "$0")/lib.sh" || exit 1
export CLAUDE_PLUGIN_ROOT="$R/plugin"   # the searches call scripts of the plugin
expect() { assert_eq "brain-skill-searches: $1" "$2" "$3"; }
# run COMMAND VAULT: the command with the vault in place of the placeholder; prints the file names, sorted.
run() {
  cmd=$(printf '%s\n' "$1" | sed "s#'/path/to/vault'#'$2'#g")
  bash -c "$cmd" 2>&1 | sed "s#^$2/##" | LC_ALL=C sort
}

# brain-project-refresh step 2: the hub search finds `project:` in every form the hooks accept.
V=$T/hubs
mkdir -p "$V/PROJECTS" "$V/_archive"
hub() { printf -- '---\ntype: project\n%b---\n' "$2" > "$V/PROJECTS/$1.md"; }
hub inline 'project: my-app\n'
hub flow 'project: [other, "my-app"]\n'
hub single "project: 'my-app'\n"
hub flow-single "project: ['my-app']\n"
hub block 'project:\n  - other\n  - my-app\n'
hub block-quoted 'project:\n- "my-app"\n'
hub block-single "project:\n  - 'my-app'\n"
printf -- '---\r\ntype: project\r\nproject:\r\n  - my-app\r\n---\r\n' > "$V/PROJECTS/crlf.md"
hub longer 'project: my-app-2\n'
hub block-longer 'project:\n  - my-app-2\n  - the-my-app\n'
hub next-key 'project: other\ntags:\n  - my-app\n'
hub tags-only 'project:\ntags:\n  - my-app\n'
printf -- '---\ntype: decision\nproject: my-app\n---\n' > "$V/PROJECTS/not-a-hub.md"
printf -- '---\ntype: project\nproject: my-app\n---\n' > "$V/_archive/old.md"
refresh=$(grep -F '| xargs -0 -r rg -l ' "$S/brain-project-refresh/SKILL.md")
expect "the hub search finds inline, list, quoted and block forms" "PROJECTS/block-quoted.md
PROJECTS/block-single.md
PROJECTS/block.md
PROJECTS/crlf.md
PROJECTS/flow-single.md
PROJECTS/flow.md
PROJECTS/inline.md
PROJECTS/single.md" "$(run "V='/path/to/vault'; slug='my-app'
$refresh" "$V")"

# Status in quotes or another case is read as the hooks read it.
W=$T/status
mkdir -p "$W/DEV" "$W/_inbox"
st() { printf -- '---\nstatus: %s\n---\nrelease\n' "$2" > "$W/DEV/$1.md"; }
st plain archived
st double '"archived"'
st upper Archived
st single "'ARCHIVED'"
st legacy rejected
st active active
st active-quoted '"Active"'
st waiting inbox
search=$(grep "^V='/path/to/vault'; python3 .*--status" "$S/brain-search/SKILL.md")
expect "brain-search lists every archived or rejected note to drop" "DEV/double.md
DEV/legacy.md
DEV/plain.md
DEV/single.md
DEV/upper.md" "$(run "$search" "$W")"
compile=$(sed -n "/^V='\/path\/to\/vault'\$/,/^\`\`\`\$/p" "$S/brain-compile/SKILL.md" | sed '$d')
expect "brain-compile takes a quoted or capitalized active status as a source" "DEV/active-quoted.md
DEV/active.md" "$(run "$compile" "$W")"
# BRAIN-34: a key shown in a note's body is not its frontmatter.
B=$T/body
mkdir -p "$B/DEV"
printf -- '---\nstatus: active\n---\nrelease\n\nstatus: archived\n' > "$B/DEV/shows-archived.md"
printf -- '---\nstatus: inbox\n---\nrelease\n\nstatus: active\n' > "$B/DEV/shows-active.md"
expect "brain-search drops no note for a status shown in its body" "" "$(run "$search" "$B")"
expect "brain-compile reads the status of the frontmatter only" "DEV/shows-archived.md" "$(run "$compile" "$B")"
# `origin: external` is read as the hooks read it: any case, quoted or not; any other non-empty value counts as it.
X=$T/origin
mkdir -p "$X/DEV" "$X/_inbox"
ext() { printf -- '---\nstatus: active\n%b---\nrelease\n' "$2" > "$X/DEV/$1.md"; }
ext plain 'origin: external\n'
ext quoted 'origin: "External"\n'
ext single "origin: 'external'  \n"
ext own 'origin:\n'
ext other 'origin: external-review\n'
ext absent ''
printf -- '---\r\nstatus: active\r\norigin: external\r\n---\r\nrelease\r\n' > "$X/DEV/crlf.md"
ext body 'other: x\n---\norigin: external\n'
printf -- '---\nstatus: active\norigin: external\nrelease\n' > "$X/DEV/unclosed.md"
expect "brain-compile takes no origin: external note as a source" "DEV/absent.md
DEV/body.md
DEV/own.md" "$(run "$compile" "$X")"
external=$(grep "^V='/path/to/vault'; python3 .*--external" "$S/brain-search/SKILL.md")
expect "brain-search lists every origin: external note, also one with an unclosed block" "DEV/crlf.md
DEV/other.md
DEV/plain.md
DEV/quoted.md
DEV/single.md
DEV/unclosed.md" "$(run "$external" "$X")"

# BRAIN-41: a tag list need not be indented; the closing fence and a list in the body are no tags.
C=$T/compiled
mkdir -p "$C/DEV"
printf -- '---\nstatus: active\ntags:\n- release\n- compiled\n---\nrelease\n' > "$C/DEV/column-0.md"
printf -- '---\nstatus: active\ntags:\n- release\n---\n- a compiled binary\nrelease\n' > "$C/DEV/body-list.md"
expect "brain-compile leaves out a compiled note whose tag list is not indented" "DEV/body-list.md" "$(run "$compile" "$C")"

listing=$(grep "^V='/path/to/vault'; rg -N " "$S/brain-review/SKILL.md")
Y=$T/listing
mkdir -p "$Y/_inbox"
printf -- '---\nstatus: inbox\norigin: external\nrefs: ["my-app:a.ts"]\n---\nrelease\n' > "$Y/_inbox/web.md"
expect "brain-review's paged listing shows status, origin and refs" '_inbox/web.md:origin: external
_inbox/web.md:refs: ["my-app:a.ts"]
_inbox/web.md:status: inbox' "$(run "$listing" "$Y")"

setup=$(sed -n 's/.*that the template did not ship: `\(rg [^`]*\)`.*/\1/p' "$S/brain-setup/SKILL.md")
expect "brain-setup counts a quoted or capitalized active status as promoted" "DEV/active-quoted.md
DEV/active.md" "$(run "V='/path/to/vault'; $setup" "$W")"
# BRAIN-36: the count reads the frontmatter only.
expect "brain-setup counts no status shown in a note's body" "DEV/shows-archived.md" "$(run "V='/path/to/vault'; $setup" "$B")"

# BRAIN-36: a CLAUDE_CONFIG_DIR inside the repository (a project's `env` block can set it) is no config directory.
line=$(grep '^C=\$CLAUDE_CONFIG_DIR;' "$S/brain-setup/SKILL.md" | LC_ALL=C sort -u)
expect "brain-setup and brain-import-memory set C with one line" "$line" \
  "$(grep '^C=\$CLAUDE_CONFIG_DIR;' "$S/brain-import-memory/SKILL.md" | LC_ALL=C sort -u)"
git init -q "$T/proj"
mkdir -p "$T/proj/cfg" "$T/proj/sub" "$T/outside" "$T/plain/cfg"
ln -s "$T/proj/cfg" "$T/link-in"
# config DIR VALUE: the C the skills' line gives in DIR with CLAUDE_CONFIG_DIR=VALUE
config() { (cd "$1" && HOME=$T/home CLAUDE_CONFIG_DIR=$2 bash -c "$line"'; printf "%s\n" "$C"'); }
D=$T/home/.claude
for v in "$T/proj/cfg" "$T/link-in" ../cfg "$T/proj"; do
  expect "CLAUDE_CONFIG_DIR=$v inside the repository is ignored" "$D" "$(config "$T/proj/sub" "$v")"
done
expect "a CLAUDE_CONFIG_DIR outside the repository is kept" "$T/outside" "$(config "$T/proj" "$T/outside")"
expect "outside a repository the CLAUDE_CONFIG_DIR is kept" "$T/plain/cfg" "$(config "$T/plain" "$T/plain/cfg")"
expect "an unset or empty CLAUDE_CONFIG_DIR is ~/.claude" "$D" "$(config "$T/proj" '')"

exit "$failed"
