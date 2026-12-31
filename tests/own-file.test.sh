#!/bin/sh
# plugin/skills/implement-backlog/own_file.py: a state, report or approval file that came with the repository never
# stands for the user (SEC-29). Run from anywhere: sh tests/own-file.test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd)
F=$here/../plugin/skills/implement-backlog/own_file.py
t=$(mktemp -d) || exit 1
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/home"
export HOME="$t/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
. "$here/lib.sh" || exit 1
expect() { assert_eq "own_file: $1" "$2" "$3"; }
S=docs/plans/.devos-state.md
run() { out=$(python3 -I "$F" "$@" 2>&1); code=$?; }
# planted NAME DIR FILE: a clone of a repository that committed DIR/FILE
planted() {
  git init -q "$t/$1.src" && mkdir -p "$t/$1.src/$2" && printf 'planted\n' > "$t/$1.src/$2/$3" &&
    git -C "$t/$1.src" add -f -A && git -C "$t/$1.src" commit -qm x && git clone -q "$t/$1.src" "$t/$1" ||
    { echo "FAIL setup: $1" >&2; exit 1; }
}

git init -q "$t/own" && git -C "$t/own" commit -q --allow-empty -m init && mkdir -p "$t/own/docs/plans/approved" "$t/own/pkg"
printf 'mine\n' > "$t/own/$S"
printf 'mine\n' > "$t/own/docs/plans/approved/A-1.md"
run --in "$t/own" "$S" docs/plans/approved/A-1.md
expect "an untracked file is the user's own" "$code:$(printf '%s\n' "$out" | grep -c '^own: ')" "0:2"
printf 'docs/plans/\n' >> "$t/own/.git/info/exclude"
run --in "$t/own/pkg" "$S"
expect "an ignored one too, asked from a subdirectory" "$code:$out" "0:own: $S"
git -C "$t/own" worktree add -q -b wt "$t/wt" 2>/dev/null
mkdir -p "$t/wt/docs/plans" && printf 'mine\n' > "$t/wt/$S"
run --in "$t/wt" "$S"
expect "a linked worktree's own file counts" "$code" 0
run --in "$t/own" "$S" docs/plans/absent.md no/such/dir.md
expect "an absent file is the user's to write" "$code:$(printf '%s\n' "$out" | grep -c '^absent: ')" "0:2"

planted tracked docs/plans .devos-state.md
mkdir "$t/tracked/pkg"
run --in "$t/tracked" "$S"
expect "a tracked file does not count" "$code:$out" "1:not own: $S: git tracks it"
run --in "$t/tracked" docs/plans/absent.md "$S"
expect "one path that does not count fails the call" "$code" 1
run --in "$t/tracked/pkg" "$S"
expect "nor from a subdirectory" "$code" 1
# TEST-20: a git hook exports these for its own repository, which does not track the file.
out=$(GIT_DIR="$t/own/.git" GIT_INDEX_FILE="$t/own/.git/index" python3 -I "$F" --in "$t/tracked" "$S" 2>&1); code=$?
expect "nor when the caller's GIT_DIR names another repository" "$code:$out" "1:not own: $S: git tracks it"
git -C "$t/tracked" update-index --skip-worktree "$S"
run --in "$t/tracked" "$S"
expect "nor with skip-worktree set" "$code" 1
planted reports docs/plans/.devos-audit/2026-12-30 security.md
printf 'mine\n' > "$t/reports/docs/plans/.devos-audit/2026-12-30/perf.md"
run --in "$t/reports" docs/plans/.devos-audit/2026-12-30
expect "a directory that holds a tracked file does not count" "$code" 1

# A volume that folds names opens a committed look-alike under the usual one, and ls-files does not match it.
long_s=$(printf '\305\277')
planted file "docs/plans" ".devo${long_s}-state.md"
planted dir "docs/plan${long_s}" .devos-state.md
planted upper Docs/Plans .devos-state.md
for c in file dir upper; do
  if [ -e "$t/$c/$S" ]; then
    run --in "$t/$c" "$S"
    expect "a committed look-alike ($c) does not count" "$code" 1
  else
    echo "skip a committed look-alike ($c): this volume does not fold it"
  fi
done

git init -q "$t/link" && mkdir -p "$t/link/docs" "$t/link/x" && printf 'planted\n' > "$t/link/x/.devos-state.md" && ln -s ../x "$t/link/docs/plans"
run --in "$t/link" docs/plans/absent.md
expect "nor is an absent one behind it the user's to write" "$code" 1
run --in "$t/link" "$S"
expect "a file behind a symlink does not count" "$code:$out" "1:not own: $S: it is reached through a symlink"

# A missing file behind a folded name may lie behind a link: writing it would write into the link's target.
git init -q "$t/alike" && mkdir -p "$t/alike/docs" "$t/alike/x" && ln -s ../x "$t/alike/docs/plan${long_s}"
if [ -e "$t/alike/docs/plans" ]; then
  run --in "$t/alike" "$S"
  expect "an absent file behind a look-alike symlink is not the user's to write" "$code:$out" \
    "1:not own: $S: another name that the volume reads as this one is there"
else
  echo "skip a look-alike symlink: this volume does not fold it"
fi
run --in "$t/own" no/such/dir.md
expect "a really absent file stays absent" "$code:$out" "0:absent: no/such/dir.md"

planted inner . .devos-state.md
git init -q "$t/super.src" && git -C "$t/super.src" -c protocol.file.allow=always submodule add -q "$t/inner.src" docs/plans 2>/dev/null &&
  git -C "$t/super.src" commit -qm x && git -c protocol.file.allow=always clone -q --recurse-submodules "$t/super.src" "$t/super" 2>/dev/null
[ -f "$t/super/$S" ] || { echo "FAIL setup: submodule" >&2; exit 1; }
run --in "$t/super" "$S"
expect "a file inside a submodule does not count" "$code" 1

mkdir -p "$t/zip/docs/plans" && printf 'planted\n' > "$t/zip/$S"
run --in "$t/zip" "$S"
expect "nothing counts outside a git repository" "$code" 1
run --in "$t/own" ../own/x
expect "a path with .. is refused" "$code" 2
run
expect "no path is a usage error" "$code" 2
[ "$failed" -eq 0 ] && echo "own_file: all passed"
exit "$failed"
