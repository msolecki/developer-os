#!/bin/sh
# plugin/skills/docs-sync/moved_refs.py: path:line references a range of commits moved. Run from the repository root.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
M=$(pwd)/${MOVED_REFS:-plugin/skills/docs-sync/moved_refs.py}
. "$(dirname "$0")/lib.sh" || exit 1
expect() { assert_eq "moved_refs: $1" "$2" "$3"; }
r=$T/repo
mkdir -p "$r/src" "$r/docs"
git init -q "$r"
git -C "$r" config core.hooksPath /dev/null
seq 1 10 | sed 's/^/a/' > "$r/src/a.py"
seq 1 5 | sed 's/^/b/' > "$r/src/b.py"
printf '%s\n' \
  'Retry at `src/a.py:8`.' \
  'Gone at src/a.py:5 now.' \
  'Range `src/a.py:7-9`.' \
  'Untouched `src/a.py:1` before the insert.' \
  'Relative `../src/a.py:9` from docs.' \
  'Renamed `src/b.py:2`.' \
  'Edited later `src/a.py:8`.' \
  'Not a file: example.com:8080 and `missing.py:3`.' \
  'Dot-relative `./src/a.py:9` from the root.' > "$r/docs/x.md"
printf 'Latin-1 caf\351 `src/a.py:1`.\n' >> "$r/docs/x.md"
printf 'Old name `src/a.py:8`.\n' > "$r/docs/old.md"
git -C "$r" add -A
git -C "$r" commit -qm base
base=$(git -C "$r" rev-parse HEAD)

# Two lines inserted after a1, a5 deleted: a1 stays, a8 moves to 9, a9 to 10; b.py renamed with its lines.
{ echo a1; echo new1; echo new2; seq 2 4 | sed 's/^/a/'; seq 6 10 | sed 's/^/a/'; } > "$r/src/a.py"
git -C "$r" mv src/b.py src/c.py
LC_ALL=C sed 's/^Edited later `src\/a.py:8`\./Edited later `src\/a.py:9`./' "$r/docs/x.md" > "$T/x.md"
cp "$T/x.md" "$r/docs/x.md"
printf 'New doc `src/a.py:8`.\n' > "$r/docs/new.md"
git -C "$r" mv docs/old.md docs/moved.md
git -C "$r" add -A
git -C "$r" commit -qm change

want="docs/x.md:1	src/a.py:8	moved	src/a.py:9
docs/x.md:2	src/a.py:5	removed	src/a.py near line 6
docs/x.md:3	src/a.py:7-9	moved	src/a.py:8-10
docs/x.md:5	../src/a.py:9	moved	src/a.py:10
docs/x.md:6	src/b.py:2	moved	src/c.py:2
docs/x.md:9	./src/a.py:9	moved	src/a.py:10
docs/moved.md:1	src/a.py:8	moved	src/a.py:9
checked 11 references in 3 docs; 7 moved, changed or removed"
got=$(cd "$r" && python3 -I "$M" --base "$base" --head HEAD docs/x.md docs/new.md docs/moved.md)
code=$(cd "$r" && python3 -I "$M" --base "$base" --head HEAD docs/x.md docs/new.md > /dev/null; echo $?)
expect "moved, removed, range, relative, dot-relative, renamed file and doc, non-UTF-8 doc; touched and new doc lines skipped" "$want" "$got"
expect "findings exit 1" 1 "$code"

change=$(git -C "$r" rev-parse HEAD)
git -C "$r" reset -q --hard "$base"
got=$(cd "$r" && python3 -I "$M" --base "$base" --head "$change" | grep '^docs/moved.md')
expect "a doc renamed in a head that is not checked out is read under its new name" "docs/moved.md:1	src/a.py:8	moved	src/a.py:9" "$got"
sed 's/^a8$/a8 edited/' "$r/src/a.py" > "$T/a.py"
cp "$T/a.py" "$r/src/a.py"
got=$(cd "$r" && python3 -I "$M" --base "$base" docs/x.md)
want="docs/x.md:1	src/a.py:8	changed	src/a.py:8
docs/x.md:3	src/a.py:7-9	changed	src/a.py:8
docs/x.md:7	src/a.py:8	changed	src/a.py:8
checked 9 references in 1 docs; 3 moved, changed or removed"
expect "working tree head, a line rewritten in place" "$want" "$got"

root_out=$(cd "$r" && python3 -I "$M" --base "$base")
sub_out=$(cd "$r/docs" && python3 -I "$M" --base "$base")
expect "no doc arguments from a subdirectory reads the same docs as from the root" "$root_out" "$sub_out"
expect "no doc arguments from the root finds the rewritten line" "4 moved, changed or removed" "${root_out##*; }"

# a7 and a9 rewritten, a8 untouched between them: a configured inter-hunk context must not fuse the hunks.
git -C "$r" reset -q --hard "$base"
sed -e 's/^a7$/a7 edited/' -e 's/^a9$/a9 edited/' "$r/src/a.py" > "$T/a.py"
cp "$T/a.py" "$r/src/a.py"
git -C "$r" config diff.interHunkContext 5
got=$(cd "$r" && python3 -I "$M" --base "$base" docs/x.md)
git -C "$r" config --unset diff.interHunkContext
want="docs/x.md:3	src/a.py:7-9	changed	src/a.py:7
docs/x.md:5	../src/a.py:9	changed	src/a.py:9
docs/x.md:9	./src/a.py:9	changed	src/a.py:9
checked 9 references in 1 docs; 3 moved, changed or removed"
expect "diff.interHunkContext does not mark an untouched line changed" "$want" "$got"

printf '*.py diff=drop1\n' > "$r/.gitattributes"
git -C "$r" config diff.drop1.textconv "sed 1d"
got=$(cd "$r" && python3 -I "$M" --base "$base" docs/x.md)
git -C "$r" config --remove-section diff.drop1
rm "$r/.gitattributes"
expect "a textconv driver does not shift line numbers" "$want" "$got"

git -C "$r" reset -q --hard "$base"
code=$(cd "$r" && python3 -I "$M" --base "$base" > /dev/null; echo $?)
expect "nothing changed exits 0" 0 "$code"
code=$(cd "$r" && python3 -I "$M" --base --head 2> /dev/null; echo $?)
expect "missing base value exits 2" 2 "$code"
code=$(cd "$r" && python3 -I "$M" --base -x 2> /dev/null; echo $?)
expect "option-shaped base exits 2" 2 "$code"
code=$(cd "$r" && python3 -I "$M" --base no-such-ref 2> /dev/null; echo $?)
expect "unknown base exits 2" 2 "$code"

git -C "$r" rm -q src/b.py
git -C "$r" commit -qm "delete b"
got=$(cd "$r" && python3 -I "$M" --base "$base" --head HEAD | grep 'src/b.py'; echo "exit=$?")
expect "a reference into a deleted file is reported as removed" "docs/x.md:6	src/b.py:2	removed	src/b.py deleted
exit=0" "$got"
code=$(cd "$r" && python3 -I "$M" --base "$base" --head HEAD > /dev/null; echo $?)
expect "a deleted file's reference exits 1" 1 "$code"

r3=$T/repo3
mkdir -p "$r3/.github/workflows" "$r3/.claude" "$r3/docs"
git init -q "$r3"
git -C "$r3" config core.hooksPath /dev/null
seq 1 5 | sed 's/^/w/' > "$r3/.github/workflows/release.yml"
seq 1 5 | sed 's/^/s/' > "$r3/.claude/settings.json"
seq 1 5 | sed 's/^/e/' > "$r3/.env.example"
printf '%s\n' \
  'CI `.github/workflows/release.yml:3`.' \
  'Settings .claude/settings.json:2 here.' \
  'Dot-file `.env.example:4`.' \
  'Dot-relative `./.github/workflows/release.yml:4`.' \
  'From docs `../.claude/settings.json:5`.' > "$r3/docs/dot.md"
git -C "$r3" add -A -f
git -C "$r3" commit -qm base
base3=$(git -C "$r3" rev-parse HEAD)
for f in .github/workflows/release.yml .claude/settings.json .env.example; do
  { echo new; cat "$r3/$f"; } > "$T/dot.tmp"
  cp "$T/dot.tmp" "$r3/$f"
done
want="docs/dot.md:1	.github/workflows/release.yml:3	moved	.github/workflows/release.yml:4
docs/dot.md:2	.claude/settings.json:2	moved	.claude/settings.json:3
docs/dot.md:3	.env.example:4	moved	.env.example:5
docs/dot.md:4	./.github/workflows/release.yml:4	moved	.github/workflows/release.yml:5
docs/dot.md:5	../.claude/settings.json:5	moved	.claude/settings.json:6
checked 5 references in 1 docs; 5 moved, changed or removed"
got=$(cd "$r3" && python3 -I "$M" --base "$base3" docs/dot.md)
expect "references into dot-directories and dot-files are checked" "$want" "$got"

# A truncated or unusual --name-status listing: never exit 1 (findings) for a parse failure; C and T are understood.
# A stand-in git answers the listing from $FAKE_STATUS and passes every other call to the real git.
real_git=$(command -v git)
mkdir -p "$T/fakebin"
printf '#!/bin/sh\nfor a in "$@"; do\n  if [ "$a" = --name-status ] && [ -n "$FAKE_STATUS" ]; then printf "$FAKE_STATUS"; exit 0; fi\ndone\nexec "%s" "$@"\n' "$real_git" > "$T/fakebin/git"
chmod +x "$T/fakebin/git"
git -C "$r" reset -q --hard "$base"
git -C "$r" mv src/b.py src/c.py
git -C "$r" commit -qm "rename b"
out=$(cd "$r" && PATH="$T/fakebin:$PATH" FAKE_STATUS='R100\0src/b.py' python3 -I "$M" --base "$base" --head HEAD docs/x.md 2>&1 >/dev/null; echo "exit=$?")
case $out in "moved_refs: "*"exit=2") out=ok ;; esac
expect "a truncated listing exits 2 with a message, not 1" ok "$out"
got=$(cd "$r" && PATH="$T/fakebin:$PATH" FAKE_STATUS='C100\0src/a.py\0src/zzz\0R100\0src/b.py\0src/c.py\0' python3 -I "$M" --base "$base" --head HEAD docs/x.md | grep 'src/b.py')
expect "a C entry takes three fields, the rename after it is still read" "docs/x.md:6	src/b.py:2	moved	src/c.py:2" "$got"
got=$(cd "$r" && PATH="$T/fakebin:$PATH" FAKE_STATUS='T\0src/a.py\0R100\0src/b.py\0src/c.py\0' python3 -I "$M" --base "$base" --head HEAD docs/x.md | grep 'src/b.py')
expect "a T entry takes two fields, the rename after it is still read" "docs/x.md:6	src/b.py:2	moved	src/c.py:2" "$got"

# A range is checked in full up to 500 lines past its start; a longer one counts as its first line alone.
r2=$T/repo2
mkdir -p "$r2/src" "$r2/docs"
git init -q "$r2"
git -C "$r2" config core.hooksPath /dev/null
seq 1 10 | sed 's/^/a/' > "$r2/src/a.py"
printf '%s\n' \
  'Huge `src/a.py:1-100000`.' \
  'Edge `src/a.py:1-501`.' \
  'Over `src/a.py:1-502`.' \
  'Outside `../../etc/hosts.conf:3`.' > "$r2/docs/cap.md"
printf 'Outside doc `src/a.py:1`.\n' > "$T/outside.md"
git -C "$r2" add -A
git -C "$r2" commit -qm base
base2=$(git -C "$r2" rev-parse HEAD)
{ echo new1; echo new2; cat "$r2/src/a.py"; } > "$T/a2.py"
cp "$T/a2.py" "$r2/src/a.py"
want="docs/cap.md:1	src/a.py:1-100000	moved	src/a.py:3
docs/cap.md:2	src/a.py:1-501	moved	src/a.py:3-503
docs/cap.md:3	src/a.py:1-502	moved	src/a.py:3
checked 3 references in 1 docs; 3 moved, changed or removed"
got=$(cd "$r2" && python3 -I "$M" --base "$base2" docs/cap.md)
expect "a range past MAX_RANGE is checked as its first line, 501 is not; a reference out of the repository is not counted" "$want" "$got"
got=$(cd "$r2" && python3 -I "$M" --base "$base2" ../outside.md)
expect "a doc outside the repository is skipped, not read" "checked 0 references in 1 docs; 0 moved, changed or removed" "$got"
exit $failed
