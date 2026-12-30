#!/bin/sh
# plugin/skills/implement-backlog/worktree_hooks.py: names the git hooks a linked worktree silently lacks (issue 261).
# Run from anywhere: sh tests/worktree-hooks.test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd)
H=${WORKTREE_HOOKS:-$here/../plugin/skills/implement-backlog/worktree_hooks.py}
t=$(mktemp -d) || exit 1
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/home"
export HOME="$t/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
. "$here/lib.sh" || exit 1
expect() { assert_eq "worktree_hooks: $1" "$2" "$3"; }

run() { out=$(python3 -I "$H" "$@" 2>&1); code=$?; }
hook() { mkdir -p "$(dirname "$1")"; printf '#!/bin/sh\necho gate-ran\nexit 1\n' > "$1"; chmod +x "$1"; }
repo() { # repo NAME: a repository with one commit and a linked worktree NAME-wt
  git init -q "$t/$1" && git -C "$t/$1" commit -q --allow-empty -m init &&
    git -C "$t/$1" worktree add -q -b wt "$t/$1-wt" 2>/dev/null || { echo "FAIL setup: $1" >&2; exit 1; }
}

# The issue's repository: a relative, git-ignored core.hooksPath that only the main checkout holds.
repo rel
git init -q --bare "$t/remote"
git -C "$t/rel" remote add origin "$t/remote"
printf '.hooks/\n' > "$t/rel/.git/info/exclude"
git -C "$t/rel" config core.hooksPath .hooks
hook "$t/rel/.hooks/pre-push"
hook "$t/rel/.hooks/commit-msg"
printf 'x\n' > "$t/rel/.hooks/pre-commit"  # not executable: git runs it nowhere
hook "$t/rel/.hooks/helper"                # no git hook name
expect "setup: the main checkout's push is refused" 1 "$(git -C "$t/rel" push -q origin HEAD:refs/heads/a >/dev/null 2>&1; echo $?)"
expect "setup: git skips the hook in the worktree without a word" "0 " \
  "$(o=$(git -C "$t/rel-wt" push -q origin wt 2>&1); echo "$? $o")"

run "$t/rel-wt"
expect "missing hooks exit 1" 1 "$code"
expect "the missing hooks are named, helpers and non-executable files are not" yes "$(has "$out" "missing: commit-msg, pre-push (")"
run "$t/rel-wt" pre-push
expect "a named missing hook exits 1" 1 "$code"
expect "only the named hook is reported" yes "$(has "$out" "missing: pre-push (")"
run "$t/rel-wt" pre-commit
expect "a named hook the main checkout does not run either exits 0" 0 "$code"
mkdir -p "$t/rel-wt/sub"
run "$t/rel-wt/sub" pre-push
expect "a subdirectory is read as its worktree" 1 "$code"
run "$t/rel"
expect "the main checkout has its own hooks" 0 "$code"

hook "$t/rel-wt/.hooks/pre-push"
run "$t/rel-wt" pre-push
expect "an installed hook exits 0" 0 "$code"
chmod -x "$t/rel-wt/.hooks/pre-push"
run "$t/rel-wt" pre-push
expect "an installed hook that is not executable is missing" 1 "$code"

# husky v9: .husky/_ holds a shim for every hook, which exits 0 when the project wrote no .husky/<hook>.
repo husky
git -C "$t/husky" config core.hooksPath .husky/_
hook "$t/husky/.husky/_/pre-push"
hook "$t/husky/.husky/_/pre-commit"
printf 'x\n' > "$t/husky/.husky/_/h"
mkdir -p "$t/husky-wt/.husky"
printf 'pnpm test\n' > "$t/husky-wt/.husky/pre-push"
run "$t/husky-wt"
expect "husky: only the hooks the project wrote are missing" "1 yes" "$code $(has "$out" "missing: pre-push (")"
hook "$t/husky-wt/.husky/_/pre-push"
hook "$t/husky-wt/.husky/_/pre-commit"
printf 'x\n' > "$t/husky-wt/.husky/_/h"
run "$t/husky-wt"
expect "husky: installed shims exit 0" 0 "$code"
printf 'pnpm lint\n' > "$t/husky/.husky/pre-commit"
run "$t/husky-wt"
expect "husky: a hook only the main checkout wrote is missing, its shim runs nothing here" "1 yes" \
  "$code $(has "$out" "missing: pre-commit (")"
repo under
git -C "$t/under" config core.hooksPath tools/_
hook "$t/under/tools/_/pre-push"
run "$t/under-wt"
expect "a hooks directory named _ without husky's h holds plain hooks" 1 "$code"

# Layouts where git lists the git directory, not the working tree, as the main checkout.
git init -q "$t/super" && git -C "$t/super" -c protocol.file.allow=always submodule --quiet add "$t/rel" sub 2>/dev/null &&
  git -C "$t/super/sub" worktree add -q -b wt "$t/sub-wt" 2>/dev/null || { echo "FAIL setup: submodule" >&2; exit 1; }
git -C "$t/super/sub" config core.hooksPath .hooks
hook "$t/super/sub/.hooks/pre-push"
run "$t/sub-wt"
expect "a submodule's worktree: the missing hook is named" "1 yes" "$code $(has "$out" "missing: pre-push (")"
git init -q --separate-git-dir "$t/sep.git" "$t/sep" && git -C "$t/sep" commit -q --allow-empty -m init &&
  git -C "$t/sep" worktree add -q -b wt "$t/sep-wt" 2>/dev/null || { echo "FAIL setup: separate" >&2; exit 1; }
run "$t/sep-wt"
expect "a separate git directory's shared hooks exit 0" 0 "$code"
git -C "$t/sep" config core.hooksPath .hooks
hook "$t/sep/.hooks/pre-push"
run "$t/sep-wt"
expect "a separate git directory hides the main checkout: exit 2" 2 "$code"
run "$t/sep"
expect "a separate git directory's main checkout has its own hooks" 0 "$code"

# Hooks every worktree shares.
repo plain
hook "$t/plain/.git/hooks/pre-push"
run "$t/plain-wt"
expect "the default hooks directory is shared: exit 0" 0 "$code"
git -C "$t/plain" config core.hooksPath "$t/plain/.git/hooks"
run "$t/plain-wt"
expect "an absolute core.hooksPath is shared: exit 0" 0 "$code"
git -C "$t/plain" config core.hooksPath /dev/null
run "$t/plain-wt"
expect "hooks turned off everywhere: exit 0" 0 "$code"

# A caller's GIT_DIR must not answer for another repository.
out=$(GIT_DIR="$t/plain/.git" python3 -I "$H" "$t/rel-wt" pre-push 2>&1); code=$?
expect "a GIT_DIR in the environment is ignored" 1 "$code"

# "Cannot tell" is never a pass.
mkdir "$t/none"
run "$t/none"
expect "outside git exits 2" 2 "$code"
run "$t/missing"
expect "a missing directory exits 2" 2 "$code"
run "$t/rel-wt" pre-psuh
expect "an unknown hook name exits 2" 2 "$code"
run
expect "no argument exits 2" 2 "$code"
git clone -q --bare "$t/plain" "$t/bare"
git -C "$t/bare" worktree add -q "$t/bare-wt" 2>/dev/null || { echo "FAIL setup: bare" >&2; exit 1; }
run "$t/bare-wt"
expect "a bare repository's shared hooks exit 0" 0 "$code"
git -C "$t/bare" config core.hooksPath .husky/_
run "$t/bare-wt"
expect "a bare repository has no main checkout to compare: exit 2" 2 "$code"
exit "$failed"
