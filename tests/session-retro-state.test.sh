#!/bin/sh
# Tests plugin/skills/session-retro/state.py against throwaway git repositories.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
# The fixture repositories ignore the developer's git config: a global hooksPath hook may refuse their commits (T90).
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
T=$(cd "$T" && pwd -P)   # git prints resolved paths (/private/var on macOS)
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/plugin/skills/session-retro/state.py
expect() { assert_eq "session-retro-state: $1" "$2" "$3"; }
clean() { sed -e "s|$T|T|g" -e 's/^[0-9a-f]\{7,\} /SHA /' -e 's/  *[0-9a-f]\{7,\} / SHA /'; }
gg() { r=$1; shift; git -C "$r" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false "$@" >/dev/null 2>&1; }
# done_branch REPO NAME: a branch with one commit of its own, merged into the current branch with a merge commit.
done_branch() {
  gg "$1" checkout -q -b "$2"
  gg "$1" commit -q --allow-empty -m "$2"
  gg "$1" checkout -q -
  gg "$1" merge -q --no-ff "$2" -m "merge $2"
}
sect() { sed -n "/^# $1/,/^# merged into/p" | sed -e '1d' -e '/^# /d'; }

git init -q --bare -b main "$T/origin.git"
git clone -q "$T/origin.git" "$T/repo" 2>/dev/null
W=$T/repo
gg "$W" checkout -q -b main
gg "$W" commit -q --allow-empty -m root
done_branch "$W" merged-one
gg "$W" push -q -u origin main
gg "$W" remote set-head origin main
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
# keep
none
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
none
# keep
none" "$(python3 -I "$S" "$T/plain" | clean)"

mkdir "$T/none"
expect "outside a git repository" "not a git repository" "$(GIT_CEILING_DIRECTORIES=$T python3 -I "$S" "$T/none")"
out=$(python3 -I "$S" "$T/missing" 2>&1)
expect "a missing directory is a usage error" "2 usage: state.py [--base <ref>] [<repo dir>]" "$? $out"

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
done_branch "$W" ghost
gg "$W" checkout -q staging
gg "$W" commit -q --allow-empty -m staging-work
gg "$W" checkout -q development
gg "$W" merge -q --no-ff staging -m merge-staging
gg "$W" push -q origin development
for b in master develop dev; do done_branch "$W" "$b"; done
gg "$W" push -q origin development
gg "$W" branch trunk
gg "$W" push -q origin trunk
gg "$W" remote set-head origin trunk
# Sorted: where git lists a branch another worktree holds differs between versions.
merged() { python3 -I "$S" "$W" | sed -n '/^# merged into/,$p' | LC_ALL=C sort; }
expect "the merged section leaves out the default, integration and protected branches" "  feat-done
  ghost
  staging
# merged into origin/development
+ merged-one" "$(merged)"
offered() { merged | grep -c "^  $1\$"; }
expect "a merged master stays protected" "0" "$(offered master)"
expect "a merged develop stays protected" "0" "$(offered develop)"
expect "a merged dev stays protected" "0" "$(offered dev)"
printf 'Integration branch: `ghost`\n' > "$W/AGENTS.md"
expect "a named integration branch absent from origin is left out too" "  feat-done
  staging
# merged into origin/trunk
+ merged-one" "$(merged)"

# One lookup of the integration branch: AGENTS.md, CLAUDE.md, then _Context.md (the main checkout's when this one has
# none), with or without backticks.
git init -q --bare -b main "$T/i.git"
git clone -q "$T/i.git" "$T/i" 2>/dev/null
I=$T/i
gg "$I" checkout -q -b main
printf '_Context.md\n' > "$I/.gitignore"
gg "$I" add .gitignore
gg "$I" commit -q -m root
gg "$I" push -q -u origin main
gg "$I" remote set-head origin main
for b in staging qa; do gg "$I" push -q origin "main:$b"; done
gg "$I" fetch -q origin
base_of() { python3 -I "$S" "${1:-$I}" | grep '^# base:'; }
printf 'Integration branch: staging\n' > "$I/AGENTS.md"
expect "a name without backticks counts" "# base: origin/staging" "$(base_of)"
printf -- '- Integration branch: staging; pull requests target it.\n' > "$I/AGENTS.md"
expect "a name without backticks in a list line ends at the semicolon" "# base: origin/staging" "$(base_of)"
printf 'Integration branch: staging.\n' > "$I/AGENTS.md"
expect "a sentence's full stop is not part of the name" "# base: origin/staging" "$(base_of)"
rm "$I/AGENTS.md"
printf 'Integration branch: `staging`\n' > "$I/CLAUDE.md"
expect "CLAUDE.md names it when AGENTS.md does not" "# base: origin/staging" "$(base_of)"
printf 'Integration branch: qa\n' > "$I/_Context.md"
expect "CLAUDE.md comes before _Context.md" "# base: origin/staging" "$(base_of)"
printf 'Integration branch: qa\n' > "$I/AGENTS.md"
expect "AGENTS.md comes before CLAUDE.md" "# base: origin/qa" "$(base_of)"
rm "$I/AGENTS.md" "$I/CLAUDE.md"
gg "$I" worktree add -q "$T/i-linked" -b linked
expect "a linked worktree reads the main checkout's _Context.md" "# base: origin/qa" "$(base_of "$T/i-linked")"
expect "--base replaces the looked-up base" "# base: origin/staging" \
  "$(python3 -I "$S" --base origin/staging "$I" | grep '^# base:')"
python3 -I "$S" --base origin/nothing "$I" >/dev/null 2>&1
expect "--base with an unknown ref is a usage error" 2 "$?"
python3 -I "$S" --base "$I" >/dev/null 2>&1
expect "--base without a ref is a usage error" 2 "$?"

# What must stay: a worktree holding another one, a locked one, an active run's branches, a branch with no commits.
git init -q --bare -b main "$T/k.git"
git clone -q "$T/k.git" "$T/k" 2>/dev/null
K=$T/k
gg "$K" checkout -q -b main
printf '.worktrees/\ndocs/plans/\n' > "$K/.gitignore"
gg "$K" add .gitignore
gg "$K" commit -q -m root
done_branch "$K" outer-work
gg "$K" push -q -u origin main
gg "$K" remote set-head origin main
gg "$K" worktree add -q "$T/outer" outer-work
gg "$T/outer" worktree add -q "$T/outer/.worktrees/inner" -b inner main
printf 'unsaved\n' > "$T/outer/.worktrees/inner/note.txt"
expect "the outer worktree of the nested case looks clean to git" "" "$(git -C "$T/outer" status --porcelain)"
keep() { python3 -I "$S" "$K" | sect keep | clean | LC_ALL=C sort; }
listed() { python3 -I "$S" "$K" | sed -n '/^# merged into/,$p' | sed 1d | LC_ALL=C sort; }
expect "a worktree holding a dirty one stays, with the inner path and state" \
  "branch inner: no commits of its own
worktree T/outer: holds T/outer/.worktrees/inner (dirty: 1 path)" "$(keep)"
expect "neither of the nested pair is listed as merged" "none" "$(listed)"
rm "$T/outer/.worktrees/inner/note.txt"
expect "a clean inner worktree still holds the outer one" "worktree T/outer: holds T/outer/.worktrees/inner (clean)" \
  "$(keep | grep '^worktree')"
gg "$K" worktree remove "$T/outer/.worktrees/inner"
gg "$K" branch -D inner
expect "without the inner worktree nothing is kept" "none" "$(keep)"
expect "and the outer branch is merged work" "+ outer-work" "$(listed)"
gg "$K" worktree lock "$T/outer"
expect "a locked worktree stays" "worktree T/outer: locked" "$(keep)"
expect "a locked worktree's branch is not listed as merged" "none" "$(listed)"
gg "$K" worktree unlock "$T/outer"
gg "$K" worktree remove "$T/outer"
gg "$K" branch -D outer-work

gg "$K" worktree add -q "$K/.worktrees/r1/api" -b lanes/r1/api
expect "a new lane branch is not merged work" "branch lanes/r1/api: no commits of its own" "$(keep)"
expect "a new lane branch is not listed as merged" "none" "$(listed)"
gg "$K" commit -q --allow-empty -m base-moved
gg "$K" push -q origin main
expect "a branch left behind by the base has no commits of its own either" \
  "branch lanes/r1/api: no commits of its own" "$(keep)"
gg "$K" worktree remove "$K/.worktrees/r1/api"
gg "$K" branch -D lanes/r1/api

gg "$K" checkout -q -b ff-done
gg "$K" commit -q --allow-empty -m ff-work
gg "$K" checkout -q main
gg "$K" merge -q --ff-only ff-done
gg "$K" push -q origin main
expect "a branch fast-forwarded into the base is merged work" "  ff-done" "$(listed)"
gg "$K" branch -D ff-done

for b in lanes/r2/api integrate/r2 batch-2026-01-02-x/a batch/2026-01-02-x lanes/r3/api; do done_branch "$K" "$b"; done
gg "$K" push -q origin main
mkdir -p "$K/docs/plans"
printf '## parallel-lanes\nPlan: docs/plans/lanes/r2\n\n## implement-backlog\nPlan: docs/plans/x.md\nClaim: abc1234 (batch 2026-01-02-x)\n' \
  > "$K/docs/plans/.devos-state.md"
expect "the branches of the runs a state file names stay" \
  "branch batch-2026-01-02-x/a: active run 2026-01-02-x
branch batch/2026-01-02-x: active run 2026-01-02-x
branch integrate/r2: active run r2
branch lanes/r2/api: active run r2" "$(keep)"
expect "a finished run's branch is still merged work" "  lanes/r3/api" "$(listed)"
# the state file of a linked worktree counts too, and names a batch by its delegates' paths
rm "$K/docs/plans/.devos-state.md"
gg "$K" worktree add -q "$T/orch" -b orch
gg "$T/orch" commit -q --allow-empty -m orch
mkdir -p "$T/orch/docs/plans"
printf '## implement-backlog\nAgents: .worktrees/batch-2026-01-02-x/a -> X-1\n' > "$T/orch/docs/plans/.devos-state.md"
expect "a linked worktree's state file marks its run active" \
  "branch batch-2026-01-02-x/a: active run 2026-01-02-x
branch batch/2026-01-02-x: active run 2026-01-02-x" "$(keep)"
rm "$T/orch/docs/plans/.devos-state.md"
expect "no state section, no active run" "none" "$(keep)"

# A tag with a branch's name makes git's short ref name `heads/<name>`: the branch must still be matched.
git init -q -b main "$T/t"
N=$T/t
gg "$N" commit -q --allow-empty -m root
done_branch "$N" lanes/run1/a
gg "$N" -c tag.gpgsign=false tag lanes/run1/a
gg "$N" branch idle
gg "$N" -c tag.gpgsign=false tag idle
expect "the fixture has both tags" "idle
lanes/run1/a" "$(git -C "$N" for-each-ref '--format=%(refname:lstrip=2)' refs/tags)"
mkdir -p "$N/docs/plans"
printf '## parallel-lanes\nPlan: docs/plans/lanes/run1\n' > "$N/docs/plans/.devos-state.md"
on_main() { python3 -I "$S" --base main "$N"; }
expect "a tag of the same name does not hide an active run's branch or an untouched one" "branch idle: no commits of its own
branch lanes/run1/a: active run run1" "$(on_main | sect keep | LC_ALL=C sort)"
expect "and neither is listed as merged" "none" "$(on_main | sed -n '/^# merged into/,$p' | sed 1d)"

# A state file that exists but cannot be read is not "no active run". Root reads it anyway.
if [ "$(id -u)" != 0 ]; then
  chmod 000 "$N/docs/plans/.devos-state.md"
  out=$(on_main)
  chmod 600 "$N/docs/plans/.devos-state.md"
  case $(printf '%s\n' "$out" | sect keep) in "unknown: "*.devos-state.md*) u=1 ;; *) u=0 ;; esac
  expect "an unreadable state file makes the keep section unknown" "1" "$u"
  expect "and withholds the merged list" "unknown: the keep section could not be read" \
    "$(printf '%s\n' "$out" | sed -n '/^# merged into/,$p' | sed 1d)"
  # An unreadable AGENTS.md is not "no integration branch": the branch it names could be offered for removal.
  printf 'Integration branch: `staging`\n' > "$N/AGENTS.md"
  chmod 000 "$N/AGENTS.md"
  out=$(on_main)
  rm -f "$N/AGENTS.md"
  case $(printf '%s\n' "$out" | sect keep) in "unknown: "*AGENTS.md*) u=1 ;; *) u=0 ;; esac
  expect "an unreadable AGENTS.md makes the keep section unknown" "1" "$u"
  expect "and withholds the merged list too" "unknown: the keep section could not be read" \
    "$(printf '%s\n' "$out" | sed -n '/^# merged into/,$p' | sed 1d)"
fi

# A local base with a slash in its name is not listed as merged into itself.
gg "$N" checkout -q -b release/1.0
gg "$N" commit -q --allow-empty -m release-work
gg "$N" checkout -q main
expect "a local base with a slash is left out of its own merged list" "0" \
  "$(python3 -I "$S" --base release/1.0 "$N" | sed -n '/^# merged into/,$p' | sed 1d | grep -c 'release/1\.0')"
# The tag points elsewhere: the base is still the branch, so what was merged into the branch alone is listed.
gg "$N" checkout -q release/1.0
done_branch "$N" on-release
gg "$N" checkout -q main
gg "$N" -c tag.gpgsign=false tag release/1.0 main
on_release() { python3 -I "$S" --base release/1.0 "$N" 2>/dev/null | sed -n '/^# merged into/,$p' | sed 1d; }
expect "and also when a tag of its name points at another commit" "0" "$(on_release | grep -c 'release/1\.0')"
expect "a base name a tag shares reads as the branch" "1" "$(on_release | grep -c 'on-release')"
# The same for a remote-tracking base, given or looked up from origin/HEAD.
gg "$T/repo" -c tag.gpgsign=false tag origin/trunk "$(git -C "$T/repo" rev-list --max-parents=0 HEAD)"
for args in '--base origin/trunk' ''; do
  # shellcheck disable=SC2086  # no argument, or an option and its value
  expect "a tag named origin/trunk does not stand in for the remote branch ($args)" 1 \
    "$(python3 -I "$S" $args "$T/repo" 2>/dev/null | sed -n '/^# merged into/,$p' | grep -c 'feat-done')"
done
gg "$T/repo" tag -d origin/trunk

gg "$K" checkout -q --detach
expect "a detached HEAD is not listed as merged" "0" "$(listed | grep -c 'HEAD')"

# A repository delivered with its .git can turn log.showSignature on and name the program git verifies a signature with.
git init -q -b main "$T/sig"
G=$T/sig
gg "$G" commit -q --allow-empty -m root
tree=$(git -C "$G" write-tree)
signed=$(printf 'tree %s\nparent %s\nauthor t <t@example.com> 0 +0000\ncommitter t <t@example.com> 0 +0000\ngpgsig -----BEGIN PGP SIGNATURE-----\n \n x\n -----END PGP SIGNATURE-----\n\nsigned\n' \
  "$tree" "$(git -C "$G" rev-parse HEAD)" | git -C "$G" hash-object -t commit -w --stdin)
gg "$G" update-ref refs/heads/main "$signed"
gg "$G" branch behind "$signed^"
gg "$G" branch --set-upstream-to=behind main
printf '#!/bin/sh\ntouch "%s"\nexit 1\n' "$T/gpg-ran" > "$T/fake-gpg"
chmod +x "$T/fake-gpg"
gg "$G" config log.showSignature true
gg "$G" config gpg.program "$T/fake-gpg"
git -C "$G" log -1 >/dev/null 2>&1
expect "the fixture's signed commit starts the planted program in a plain git log" "yes" "$([ -e "$T/gpg-ran" ] && echo yes)"
rm -f "$T/gpg-ran"
expect "the unpushed section lists the signed commit" "1" "$(python3 -I "$S" "$G" | grep -c ' signed$')"
expect "state.py starts no signature program" "" "$([ -e "$T/gpg-ran" ] && echo started)"
# Nor may it start the file-system monitor the config names.
printf '#!/bin/sh\ntouch "%s"\n' "$T/monitor-ran" > "$T/fake-monitor"
chmod +x "$T/fake-monitor"
gg "$G" config core.fsmonitor "$T/fake-monitor"
git -C "$G" status >/dev/null 2>&1
expect "the fixture's monitor starts in a plain git status" "yes" "$([ -e "$T/monitor-ran" ] && echo yes)"
rm -f "$T/monitor-ran"
python3 -I "$S" "$G" >/dev/null
expect "state.py starts no monitor" "" "$([ -e "$T/monitor-ran" ] && echo started)"
rm -f "$T/monitor-ran"
(cd "$G" && python3 -I "$R/plugin/skills/docs-sync/moved_refs.py" --base HEAD >/dev/null 2>&1)
expect "moved_refs.py starts no monitor" "" "$([ -e "$T/monitor-ran" ] && echo started)"
gg "$G" config --unset core.fsmonitor
# moved_refs.py and lanes.py run no log that reads signatures today; their git wrappers turn the option off all the same.
for script in docs-sync/moved_refs parallel-lanes/lanes; do
  python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.git(sys.argv[2], "log", "-1")' "$R/plugin/skills/$script.py" "$G"
  expect "$script.py's git starts no signature program" "" "$([ -e "$T/gpg-ran" ] && echo started)"
  rm -f "$T/gpg-ran"
done

# A partial clone's lazy fetch starts the program the repository's config names for the remote.
for script in session-retro/state docs-sync/moved_refs; do
  got=$(env -u GIT_NO_LAZY_FETCH -u GIT_ALLOW_PROTOCOL python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
r = m.git(sys.argv[2], "-c", "alias.showenv=!env", "showenv")
print(r[1] if isinstance(r, tuple) else r.stdout)' "$R/plugin/skills/$script.py" "$G" |
    grep -E '^GIT_(NO_LAZY_FETCH|ALLOW_PROTOCOL)=' | LC_ALL=C sort)
  expect "$script.py's git fetches nothing and allows no protocol" "GIT_ALLOW_PROTOCOL=
GIT_NO_LAZY_FETCH=1" "$got"
done

# A branch that was never pushed has no upstream: its commits that no remote has are still unpushed.
git init -q -b feat "$T/np"
gg "$T/np" commit -q --allow-empty -m pushed
gg "$T/np" update-ref refs/remotes/origin/main HEAD
unpushed() { python3 -I "$S" "$T/np" | sed -n '/^# unpushed/,/^# base/p' | sed -e '1d' -e '$d' | clean; }
expect "no upstream and every commit on a remote" "none" "$(unpushed)"
gg "$T/np" commit -q --allow-empty -m local-work
expect "no upstream lists the commits no remote has" "SHA local-work" "$(unpushed)"

exit "$failed"
