#!/bin/sh
# Tests plugin/skills/session-retro/state.py against throwaway git repositories.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
T=$(cd "$T" && pwd -P)   # git prints resolved paths (/private/var on macOS)
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/plugin/skills/session-retro/state.py
. "$(dirname "$0")/lib.sh" || exit 1
expect() { assert_eq "session-retro-state: $1" "$2" "$3"; }
clean() { sed -e "s|$T|T|g" -e 's/^[0-9a-f]\{7,\} /SHA /' -e 's/  *[0-9a-f]\{7,\} / SHA /'; }
gg() { r=$1; shift; git -C "$r" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false "$@" >/dev/null 2>&1; }

git init -q --bare -b main "$T/origin.git"
git clone -q "$T/origin.git" "$T/repo" 2>/dev/null
W=$T/repo
gg "$W" checkout -q -b main
gg "$W" commit -q --allow-empty -m root
gg "$W" push -q -u origin main
gg "$W" remote set-head origin main
gg "$W" branch merged-one
gg "$W" checkout -q -b open-work
gg "$W" commit -q --allow-empty -m wip
gg "$W" checkout -q main
gg "$W" commit -q --allow-empty -m local-only
printf 'x\n' > "$W/tracked.txt"
gg "$W" add tracked.txt
gg "$W" stash push -q -m parked
printf 'y\n' > "$W/new.txt"
gg "$W" worktree add -q "$T/wt" merged-one

want="# status
?? new.txt
# unpushed
SHA local-only
# base: origin/main
# not merged into origin/main
* main
  open-work
# worktrees
T/repo SHA [main]
T/wt SHA [merged-one]
# stashes
stash@{0}: On main: parked
# merged into origin/main
+ merged-one"
expect "every section of a repository with a base" "$want" "$(python3 -I "$S" "$W" | clean)"

mkdir "$T/plain"
gg "$T/plain" init -q -b main
gg "$T/plain" commit -q --allow-empty -m root
expect "no upstream and no base" "# status
clean
# unpushed
no upstream
# base: unset
# worktrees
T/plain SHA [main]
# stashes
none" "$(python3 -I "$S" "$T/plain" | clean)"

mkdir "$T/none"
expect "outside a git repository" "not a git repository" "$(GIT_CEILING_DIRECTORIES=$T python3 -I "$S" "$T/none")"
out=$(python3 -I "$S" "$T/missing" 2>&1)
expect "a missing directory is a usage error" "2 usage: state.py [<repo dir>]" "$? $out"

gg "$W" checkout -q main
gg "$W" checkout -q -b development
printf 'Integration branch: `development`; pull requests target it.\n' > "$W/AGENTS.md"
gg "$W" add AGENTS.md
gg "$W" commit -q -m integration
gg "$W" push -q origin development
gg "$W" checkout -q -b feat-done
gg "$W" commit -q --allow-empty -m feat
gg "$W" checkout -q development
gg "$W" merge -q --no-ff feat-done -m merge-feat
gg "$W" push -q origin development
gg "$W" fetch -q origin
base=$(python3 -I "$S" "$W" | grep '^# base:')
expect "the integration branch AGENTS.md names is the base" "# base: origin/development" "$base"
python3 -I "$S" "$W" | sed -n '/^# merged into/,$p' | grep -q 'feat-done'
expect "a branch merged into the integration branch is listed as merged" "0" "$?"

# Without AGENTS.md, _Context.md names the branch; a named branch missing from origin leaves the origin/HEAD target.
rm "$W/AGENTS.md"
gg "$W" branch staging
gg "$W" push -q origin staging
gg "$W" fetch -q origin
printf 'Integration branch: `staging`\n' > "$W/_Context.md"
base=$(python3 -I "$S" "$W" | grep '^# base:')
expect "_Context.md names the base when AGENTS.md does not" "# base: origin/staging" "$base"
printf 'Integration branch: `ghost`\n' > "$W/_Context.md"
base=$(python3 -I "$S" "$W" | grep '^# base:')
expect "an integration branch absent from origin leaves the origin/HEAD base" "# base: origin/main" "$base"

# A failing git prints unknown, never the text of an empty result; no upstream stays its own case.
P=$R/plugin/skills/session-retro
fail_out=$(python3 -I -c "
import sys
sys.path.insert(0, '$P')
import state
state.git = lambda r, *a: (0, 'true') if '--is-inside-work-tree' in a else (128, 'fatal: boom\nsecond line')
print('\n'.join(state.state('.')))")
case $fail_out in *clean*|*"# unpushed
none"*) bad=1 ;; *) bad=0 ;; esac
expect "a failing git does not print clean or none" "0" "$bad"
case $fail_out in *"unknown: fatal: boom"*) u=1 ;; *) u=0 ;; esac
expect "a failing git prints unknown with the first error line" "1" "$u"
case $fail_out in *"second line"*) u=1 ;; *) u=0 ;; esac
expect "only the first error line is printed" "0" "$u"

# From a subdirectory the integration branch of the repository root still applies.
mkdir -p "$W/sub/dir"
printf 'Integration branch: `development`\n' > "$W/AGENTS.md"
base=$(python3 -I "$S" "$W/sub/dir" | grep '^# base:')
expect "a subdirectory finds the integration branch at the repository root" "# base: origin/development" "$base"

# The merged section never offers the default, the integration or a protected branch for removal.
for b in trunk master develop dev ghost; do gg "$W" branch "$b"; done
gg "$W" push -q origin trunk
gg "$W" remote set-head origin trunk
# Sorted: where git lists a branch another worktree holds differs between versions.
merged() { python3 -I "$S" "$W" | sed -n '/^# merged into/,$p' | LC_ALL=C sort; }
expect "the merged section leaves out the default, integration and protected branches" "  feat-done
  ghost
  staging
# merged into origin/development
+ merged-one" "$(merged)"
printf 'Integration branch: `ghost`\n' > "$W/AGENTS.md"
expect "a named integration branch absent from origin is left out too" "  feat-done
  staging
# merged into origin/trunk
+ merged-one" "$(merged)"

exit "$failed"
