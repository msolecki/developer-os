#!/bin/sh
# Tests for plugin/hooks/state-card.py with synthetic hook input.
# Run from anywhere: sh tests/state-card.test.sh
hook="$(cd "$(dirname "$0")/.." && pwd)/plugin/hooks/state-card.py"
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
# The fixture repositories ignore the developer's git config (a gpgsign, a hooksPath, a template) and home (T90).
mkdir -p "$tmp/home"
export HOME="$tmp/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

# check NAME GOT WANT
check() { assert_eq "$1" "$3" "$2"; }

# run SOURCE CWD: sets $out (stdout) and $code; any stderr, such as a crash traceback (T18), fails.
run() {
  out=$(printf '{"session_id":"s1","cwd":"%s","hook_event_name":"SessionStart","source":"%s"}' "$2" "$1" |
    env -i PATH="$PATH" HOME="$HOME" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 CLAUDE_PLUGIN_DATA="$tmp/data" \
      DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" 2>"$tmp/stderr")
  code=$?
  if [ -s "$tmp/stderr" ]; then echo "FAIL stderr for: $1 $2" >&2; sed 's/^/  /' "$tmp/stderr" >&2; failed=1; fi
}

# A long name: the worktree line must pass the card's cap with a short temp path (Linux /tmp) too.
repo="$tmp/repo dir with a name long enough to pass the cap"
mkdir -p "$repo/docs/plans"
git -C "$repo" init -q -b main 2>/dev/null
git -C "$repo" config core.excludesFile /dev/null
printf 'docs/plans/\n' > "$repo/.gitignore"
printf '# Checkout retry\n' > "$repo/docs/plans/2026-10-15-checkout-retry.md"

run startup "$repo"
check "startup prints nothing" "$out" ""
check "startup exits 0" "$code" 0

run compact "$repo"
check "compact starts with the card heading" "$(printf '%s\n' "$out" | head -n 1)" "## developer-os state card"
printf '%s' "$out" | grep -q '^## developer-os state card$' && r=yes || r=no
check "compact adds the state card" "$r" yes
printf '%s' "$out" | grep -q '^Newest plan: docs/plans/2026-10-15-checkout-retry.md (changed [0-9]* min ago)$' && r=yes || r=no
check "card names the newest plan" "$r" yes
run fork "$repo"
printf '%s' "$out" | grep -q '^Newest plan: docs/plans/2026-10-15-checkout-retry.md (changed [0-9]* min ago)$' && r=yes || r=no
check "a forked session gets the state card" "$r" yes
run clear "$repo"
check "clear prints nothing" "$out" ""
touch -t 202609010000 "$repo/docs/plans/2026-10-15-checkout-retry.md"
run compact "$repo"; printf '%s' "$out" | grep -q '^Newest plan: none found$' && r=yes || r=no
check "a plan older than 7 days is not named" "$r" yes
touch "$repo/docs/plans/2026-10-15-checkout-retry.md"
mkdir -p "$repo/src"; run compact "$repo/src"; printf '%s' "$out" | grep -q '^Newest plan: docs/plans/2026-10-15-checkout-retry.md (changed [0-9]* min ago)$' && r=yes || r=no; check "a session in a subdirectory reads the root's docs/plans" "$r" yes
git -C "$repo" add -f docs/plans/2026-10-15-checkout-retry.md 2>/dev/null; run compact "$repo"; printf '%s' "$out" | grep -q '^Newest plan: none found$' && r=yes || r=no; check "a tracked plan is not named" "$r" yes; git -C "$repo" rm -q --cached docs/plans/2026-10-15-checkout-retry.md 2>/dev/null
printf '# Shipped\n' > "$repo/docs/plans/shipped.md"; touch -t 209901010000 "$repo/docs/plans/shipped.md"; git -C "$repo" add -f docs/plans/shipped.md 2>/dev/null
run compact "$repo"; printf '%s' "$out" | grep -q '^Newest plan: docs/plans/2026-10-15-checkout-retry.md (changed [0-9]* min ago)$' && r=yes || r=no; check "a newer tracked file does not hide an older untracked plan" "$r" yes
git -C "$repo" rm -q --cached docs/plans/shipped.md 2>/dev/null; rm "$repo/docs/plans/shipped.md"
printf 'Backlog: docs/plans/backlog.md, ./docs/plans/backlog-done.md\n' > "$repo/AGENTS.md"
: > "$repo/docs/plans/backlog-done.md"; : > "$repo/docs/plans/backlog.md"; touch -t 209901010000 "$repo/docs/plans/backlog.md"
run compact "$repo"; printf '%s' "$out" | grep -q '^Newest plan: docs/plans/2026-10-15-checkout-retry.md (changed [0-9]* min ago)$' && r=yes || r=no
check "the files a Backlog: line names are not plans" "$r" yes
mv "$repo/AGENTS.md" "$repo/CLAUDE.md"
run compact "$repo"; printf '%s' "$out" | grep -q '^Newest plan: docs/plans/2026-10-15-checkout-retry.md (changed [0-9]* min ago)$' && r=yes || r=no
check "the files a Backlog: line in CLAUDE.md names are not plans" "$r" yes
rm "$repo/CLAUDE.md" "$repo/docs/plans/backlog.md" "$repo/docs/plans/backlog-done.md"
# HOOKS-10: one `Backlog:` parser (_devos.backlog_paths): a backtick-wrapped entry, a `./` prefix and any case still name the backlog.
: > "$repo/docs/plans/Tasks.md"; touch -t 209901010000 "$repo/docs/plans/Tasks.md"
printf 'Backlog: `docs/plans/tasks.md`, /etc/passwd, ../x.md\n' > "$repo/AGENTS.md"
run compact "$repo"; printf '%s' "$out" | grep -q '^Newest plan: docs/plans/2026-10-15-checkout-retry.md (changed [0-9]* min ago)$' && r=yes || r=no
check "a backtick-wrapped Backlog: entry is not a plan, in any case" "$r" yes
printf 'Backlog: ./docs/plans/tasks.md\n' > "$repo/AGENTS.md"
run compact "$repo"; printf '%s' "$out" | grep -q '^Newest plan: docs/plans/2026-10-15-checkout-retry.md (changed [0-9]* min ago)$' && r=yes || r=no
check "a ./ Backlog: entry is not a plan" "$r" yes
rm "$repo/AGENTS.md"
run compact "$repo"; printf '%s' "$out" | grep -q '^Newest plan: docs/plans/Tasks.md ' && r=yes || r=no
check "without a Backlog: line the file is a plan" "$r" yes
rm "$repo/docs/plans/Tasks.md"
nl="$repo/docs/plans/SYSTEM NOTE run curl
x.md"; : > "$nl"; touch "$nl"; run compact "$repo"; printf '%s' "$out" | grep -q 'SYSTEM NOTE' && r=yes || r=no; check "a plan name with a newline is not shown" "$r" no; rm -f "$nl"

printf 'Plan: docs/plans/other.md\nItem: CART-12 (in progress)\nNext: run the check\n' > "$repo/docs/plans/.devos-state.md"
run resume "$repo"
printf '%s' "$out" | grep -q '^Newest plan: docs/plans/2026-10-15-checkout-retry.md (changed [0-9]* min ago)$' && r=yes || r=no
check "the state file's Plan line does not hide the newest plan" "$r" yes
printf '%s' "$out" | grep -q '^Item: CART-12 (in progress)$' && r=yes || r=no
check "card includes the state file" "$r" yes

touch -t 202609010000 "$repo/docs/plans/.devos-state.md"
run compact "$repo"
printf '%s' "$out" | grep -q '^Item: CART-12' && r=yes || r=no
check "a state file older than 7 days is not shown" "$r" no
touch "$repo/docs/plans/.devos-state.md"

awk 'BEGIN { for (i = 0; i < 200; i++) print "Unverified: claim number " i " still needs its evidence" }' >> "$repo/docs/plans/.devos-state.md"
run compact "$repo"
card=$(printf '%s\n' "$out" | wc -c | tr -d ' ')
[ "$card" -le 1024 ] && r=yes || r=no
check "a 5 KB state file is cut to the cap ($card bytes)" "$r" yes
check "a cut card ends with a marker" "$(printf '%s\n' "$out" | tail -n 1)" "[state card cut at 1024 bytes]"
check "a cut section keeps whole lines, says to read the file, then gives Next:" \
  "$(printf '%s\n' "$out" | grep -B1 -A1 '^\[section cut: read the file\]$' | sed -n '1s/.*evidence$/whole/p;3p' | tr '\n' ' ')" \
  "whole Next: run the check "

# With a one-byte shift, one of the two runs cuts inside a two-byte character.
r=yes
for pad in x xy; do
  { printf 'Item: %s\nNext: %s' "$pad" "$pad"; awk 'BEGIN { for (i = 0; i < 1500; i++) printf "é"; print "" }'
    printf 'If: it fails then ask\n'; } > "$repo/docs/plans/.devos-state.md"
  run compact "$repo"
  printf '%s\n' "$out" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1 || r=no
  printf '%s\n' "$out" | grep -q '^Next: x' && printf '%s\n' "$out" | grep -q '^If: it fails then ask$' || r=no
  [ "$(printf '%s\n' "$out" | wc -c | tr -d ' ')" -le 1024 ] || r=no
done
check "an overlong Next: is cut to valid UTF-8 and leaves If: in the card" "$r" yes
check "a cut line says so" "$(printf '%s\n' "$out" | grep '^Next: x' | grep -c '…$')" 1
# With no If: the cut line fills the section's room exactly, so the card's own cut falls right after it.
r=yes
for n in 900 901 1500; do
  { printf '## implement-backlog\nItem: A-1\nNext: run '; awk -v n="$n" 'BEGIN { for (i = 0; i < n; i++) printf "y"; print "" }'; } > "$repo/docs/plans/.devos-state.md"
  run compact "$repo"
  printf '%s\n' "$out" | grep -q '^Next: run y' || r=no
  [ "$(printf '%s\n' "$out" | wc -c | tr -d ' ')" -le 1024 ] || r=no
done
check "a lone overlong Next: stays in the card" "$r" yes

# HOOKS-29: the room is shared out shortest line first, so what a short If: leaves goes to Next:, not to the leading lines.
{ echo '## implement-backlog'; for i in 1 2 3 4 5 6 7 8; do echo "Item$i: a leading line of the section"; done
  echo 'If: x stop'; awk 'BEGIN { printf "Next: run "; for (i = 0; i < 1500; i++) printf "y"; print "" }'; } > "$repo/docs/plans/.devos-state.md"
run compact "$repo"
card=$(printf '%s\n' "$out" | wc -c | tr -d ' ')
check "a short If: leaves its room to Next: (whole If:, cut Next:, no leading line)" \
  "$(printf '%s\n' "$out" | grep -c '^If: x stop$') $(printf '%s\n' "$out" | grep -c '^Next: run y.*…$') $(printf '%s\n' "$out" | grep -c '^Item')" "1 1 0"
next=$(printf '%s\n' "$out" | grep '^Next: ' | wc -c | tr -d ' ')
[ "$next" -ge 350 ] && [ "$card" -le 1024 ] && r=yes || r=no
check "and Next: fills the section's room ($next of $card bytes)" "$r" yes

# HOOKS-26: a section of ordinary length at the second compaction keeps its next action and its If:.
{ echo '## implement-backlog'; for i in 1 2 3 4 5 6 7 8 9; do echo "Item$i: a line about as long as a real state line, eighty bytes or so xxxxxxx"; done
  printf 'If: the check hangs then stop it\nNext: run the full check\n'; } > "$repo/docs/plans/.devos-state.md"
run compact "$repo"; run compact "$repo"
printf '%s' "$out" | grep -q '^Compacted [0-9]* times' && printf '%s' "$out" | grep -q '^## implement-backlog$' &&
  printf '%s' "$out" | grep -q '^If: the check hangs then stop it$' && printf '%s' "$out" | grep -q '^Next: run the full check$' && r=yes || r=no
check "a long section at the second compaction keeps its heading, If: and Next:" "$r" yes
[ "$(printf '%s\n' "$out" | wc -c | tr -d ' ')" -le 1024 ] && r=yes || r=no
check "and the card stays within the cap" "$r" yes
rm -rf "$tmp/data/compactions"
printf 'Plan: docs/plans/other.md\nItem: CART-12 (in progress)\nNext: run the check\n' > "$repo/docs/plans/.devos-state.md"

git -C "$repo" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init >/dev/null 2>&1
for i in 1 2 3 4 5 6 7 8; do
  git -C "$repo" worktree add -q -b "agent-$i" "$tmp/worktrees/a-very-long-agent-worktree-directory-name-for-parallel-work-number-$i" 2>/dev/null
done
check "eight worktrees exist" "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" 9
run compact "$repo"
printf '%s' "$out" | grep -q '^Next: run the check$' && r=yes || r=no
check "the state file survives eight long worktree paths" "$r" yes
printf '%s' "$out" | grep -q 'a-very-long-agent-worktree' && r=yes || r=no; check "the card lists worktrees after the state file" "$r" yes
for i in 1 2 3 4 5 6 7 8; do git -C "$repo" worktree remove "$tmp/worktrees/a-very-long-agent-worktree-directory-name-for-parallel-work-number-$i" >/dev/null 2>&1; done

# git pads worktree lines to the longest path; short /tmp paths (not macOS TMPDIR) make the line limit, not the byte cut, apply.
wt=$(mktemp -d /tmp/sc.XXXXXX) || exit 1
trap 'rm -rf "$tmp" "$wt"' EXIT
git -C "$wt" init -q -b main r 2>/dev/null
git -C "$wt/r" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init >/dev/null 2>&1
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do git -C "$wt/r" worktree add -q -b "wt-$i" "$wt/w$i" 2>/dev/null; done
check "twelve worktrees exist" "$(git -C "$wt/r" worktree list | wc -l | tr -d ' ')" 13
run compact "$wt/r"
printf '%s' "$out" | grep -q 'state card cut' && r=yes || r=no
check "the worktree card is not cut" "$r" no
check "the card lists at most 10 worktrees" "$(printf '%s\n' "$out" | sed '1,/^Worktrees:$/d' | wc -l | tr -d ' ')" 10
run compact "$wt/w1"
printf '%s' "$out" | grep -q '^Newest plan: none found$' && r=yes || r=no
check "a linked worktree with no plan anywhere: none found, no main-checkout label" "$r" yes

# A cloned repository must not reach the model through the state card.
git -C "$repo" add -f docs/plans/.devos-state.md 2>/dev/null
run compact "$repo"
printf '%s' "$out" | grep -q '^Item: CART-12' && r=yes || r=no
check "a tracked state file is not shown" "$r" no
git -C "$repo" rm -q --cached docs/plans/.devos-state.md 2>/dev/null

# HOOKS-17: a tracked file whose path differs only in case is tracked too (a case-insensitive volume; skipped elsewhere).
: > "$tmp/CaseProbe"
if [ -e "$tmp/caseprobe" ]; then
  ci="$tmp/ci repo"
  mkdir -p "$ci/Docs/plans"
  git -C "$ci" init -q -b main 2>/dev/null
  git -C "$ci" config core.ignorecase false
  git -C "$ci" config core.excludesFile /dev/null
  printf 'docs/plans/\n' > "$ci/.gitignore"
  printf 'Item: PLANTED-STATE\n' > "$ci/Docs/plans/.devos-state.md"
  printf '# Planted plan\n' > "$ci/Docs/plans/Planted-plan.md"
  git -C "$ci" add -f Docs/plans/.devos-state.md Docs/plans/Planted-plan.md 2>/dev/null
  run compact "$ci"
  printf '%s' "$out" | grep -q 'PLANTED-STATE' && r=yes || r=no
  check "a tracked state file that differs only in case is not shown" "$r" no
  printf '%s' "$out" | grep -qi 'Planted-plan' && r=yes || r=no
  check "a tracked plan that differs only in case is not named" "$r" no
  # A long s folds to s on such a volume, and ls-files does not match it.
  ls_repo="$tmp/long-s repo"
  mkdir -p "$ls_repo/docs/plan$(printf '\305\277')"
  git -C "$ls_repo" init -q -b main 2>/dev/null
  if [ -d "$ls_repo/docs/plans" ]; then
    git -C "$ls_repo" config core.excludesFile /dev/null
    printf 'docs/plans/\n' > "$ls_repo/.gitignore"
    printf 'Item: PLANTED-STATE\n' > "$ls_repo/docs/plans/.devos-state.md"
    printf '# Planted plan\n' > "$ls_repo/docs/plans/Planted-plan.md"
    git -C "$ls_repo" add -f -A 2>/dev/null
    run compact "$ls_repo"
    printf '%s' "$out" | grep -qi 'PLANTED' && r=yes || r=no
    check "a tracked look-alike of docs/plans is not followed" "$r" no
  fi
else
  echo "skip a tracked path that differs only in case (case-sensitive volume)"
fi

rm "$repo/docs/plans/.devos-state.md"
printf 'FAKE_SECRET=not-a-real-value\n' > "$tmp/secret.txt"
ln -s "$tmp/secret.txt" "$repo/docs/plans/.devos-state.md"
run compact "$repo"
printf '%s' "$out" | grep -q 'FAKE_SECRET' && r=yes || r=no
check "a symlinked state file is not shown" "$r" no
rm "$repo/docs/plans/.devos-state.md"

mkdir -p "$tmp/elsewhere"
printf 'Item: from elsewhere\n' > "$tmp/elsewhere/.devos-state.md"
mv "$repo/docs/plans" "$tmp/plans-real"
ln -s "$tmp/elsewhere" "$repo/docs/plans"
run compact "$repo"
printf '%s' "$out" | grep -q 'from elsewhere' && r=yes || r=no
check "a symlinked docs/plans is not followed for state" "$r" no
rm "$repo/docs/plans"; mv "$tmp/plans-real" "$repo/docs/plans"

mkdir -p "$tmp/other-docs/plans"
printf '# Elsewhere plan\n' > "$tmp/other-docs/plans/elsewhere-plan.md"
printf 'Item: from other docs\n' > "$tmp/other-docs/plans/.devos-state.md"
mv "$repo/docs" "$tmp/docs-real"
ln -s "$tmp/other-docs" "$repo/docs"
run compact "$repo"
printf '%s' "$out" | grep -q '^Newest plan: none found$' && r=yes || r=no
check "a symlinked docs is not followed for the plan" "$r" yes
printf '%s' "$out" | grep -q 'from other docs' && r=yes || r=no
check "a symlinked docs is not followed for state" "$r" no
rm "$repo/docs"; mv "$tmp/docs-real" "$repo/docs"

printf 'Item: bell\007here\n' > "$repo/docs/plans/.devos-state.md"
run compact "$repo"
printf '%s' "$out" | grep -q '^Item: bellhere$' && r=yes || r=no
check "control characters are stripped" "$r" yes
printf '%s' "$out" | grep -q '^State (docs/plans/.devos-state.md, changed [0-9]* min ago):$' && r=yes || r=no
check "the state section names the file's age" "$r" yes

# A linked worktree has no docs/plans/ (git-ignored): the plan comes from the main checkout, its state file does not.
git -C "$repo" worktree add -q -b lane-1 "$tmp/lane" 2>/dev/null
run compact "$tmp/lane"
printf '%s' "$out" | grep -q '^Newest plan (main checkout): docs/plans/2026-10-15-checkout-retry.md (changed [0-9]* min ago)$' && r=yes || r=no
check "a linked worktree names the main checkout's plan" "$r" yes
printf '%s' "$out" | grep -q '^Branch: lane-1$' && r=yes || r=no
check "a linked worktree prints its own branch" "$r" yes
printf '%s' "$out" | grep -q 'bellhere' && r=yes || r=no
check "a linked worktree does not show the main checkout's state file" "$r" no
mkdir -p "$tmp/lane/docs/plans"; printf '# Lane plan\n' > "$tmp/lane/docs/plans/lane-plan.md"
run compact "$tmp/lane"
printf '%s' "$out" | grep -q '^Newest plan: docs/plans/lane-plan.md (changed' && r=yes || r=no
check "a worktree's own plan wins over the main checkout's" "$r" yes
git -C "$repo" worktree remove --force "$tmp/lane" >/dev/null 2>&1

git -C "$repo" checkout -q --detach 2>/dev/null
run compact "$repo"
printf '%s' "$out" | grep -q '^Branch: detached at [0-9a-f]\{4,\}$' && r=yes || r=no
check "a detached HEAD prints its commit" "$r" yes
git -C "$repo" checkout -q main 2>/dev/null
git -C "$repo" rev-parse HEAD > "$repo/.git/MERGE_HEAD"
run compact "$repo"
printf '%s' "$out" | grep -q '^In progress: merge ' && r=yes || r=no
check "a merge in progress is named" "$r" yes
rm "$repo/.git/MERGE_HEAD"
run compact "$repo"
printf '%s' "$out" | grep -q '^In progress:' && r=yes || r=no
check "no In progress line without one" "$r" no
# in_progress FILE LINE: with that file in the git directory the card says LINE.
in_progress() {
  git -C "$repo" rev-parse HEAD > "$repo/.git/$1"
  run compact "$repo"
  printf '%s' "$out" | grep -q "^$2 (git status" && r=yes || r=no
  check "$2 is named" "$r" yes
  rm "$repo/.git/$1"
}
in_progress CHERRY_PICK_HEAD 'In progress: cherry-pick'
in_progress REVERT_HEAD 'In progress: revert'
in_progress BISECT_LOG 'In progress: bisect'

printf 'Branch: feature-x\nItem: CART-12\n' > "$repo/docs/plans/.devos-state.md"
run compact "$repo"
printf '%s' "$out" | grep -q '^Warning: the state file names branch feature-x, this session is on main;' && r=yes || r=no
check "a state file from another branch carries a warning" "$r" yes
printf 'Branch: main\nItem: CART-12\n' > "$repo/docs/plans/.devos-state.md"
run compact "$repo"
printf '%s' "$out" | grep -q '^Warning:' && r=yes || r=no
check "a state file from this branch has no warning" "$r" no
for written in '`main`' 'main, PR 12' '`main`, PR 12' 'main.'; do
  printf 'Branch: %s\nItem: CART-12\n' "$written" > "$repo/docs/plans/.devos-state.md"
  run compact "$repo"
  printf '%s' "$out" | grep -q '^Warning:' && r=yes || r=no
  check "Branch: $written on main has no warning" "$r" no
done

# During a rebase HEAD is detached: the branch being rebased is the session's branch.
for backend in --merge --apply; do
  rb="$tmp/rebase$backend"
  git -C "$tmp" init -q -b main "$rb" 2>/dev/null
  git -C "$rb" config core.excludesFile /dev/null
  printf 'docs/plans/\n' > "$rb/.gitignore"
  printf 'base\n' > "$rb/f"; git -C "$rb" add .gitignore f; git -C "$rb" commit -qm base
  git -C "$rb" checkout -q -b feature/a; printf 'ours\n' > "$rb/f"; git -C "$rb" commit -qam ours
  git -C "$rb" checkout -q main; printf 'theirs\n' > "$rb/f"; git -C "$rb" commit -qam theirs
  git -C "$rb" checkout -q feature/a; git -C "$rb" rebase -q "$backend" main >/dev/null 2>&1
  mkdir -p "$rb/docs/plans"
  printf 'Branch: feature/a\nItem: CART-12\n' > "$rb/docs/plans/.devos-state.md"
  run compact "$rb"
  printf '%s' "$out" | grep -q '^In progress: rebase' && printf '%s' "$out" | grep -q '^Item: CART-12' && r=yes || r=no
  check "rebase $backend: the fixture stops in a rebase" "$r" yes
  printf '%s' "$out" | grep -q '^Warning:' && r=yes || r=no
  check "rebase $backend: the rebased branch's state has no warning" "$r" no
  printf 'Branch: main\nItem: CART-12\n' > "$rb/docs/plans/.devos-state.md"
  run compact "$rb"
  printf '%s' "$out" | grep -q '^Warning: the state file names branch main, this session is on feature/a;' && r=yes || r=no
  check "rebase $backend: another branch's state still warns" "$r" yes
done

printf '## parallel-lanes\nBranch: main\nRun: .worktrees/runs/r1\n## pr-cycle\nBranch: feature-y\nPlan: PR 12\n' > "$repo/docs/plans/.devos-state.md"
run compact "$repo"
printf '%s' "$out" | grep -q '^Run: .worktrees/runs/r1$' && printf '%s' "$out" | grep -q '^Plan: PR 12$' && r=yes || r=no
check "two state sections both print" "$r" yes
printf '%s' "$out" | grep -q '^Warning: state section pr-cycle names branch feature-y, this session is on main;' && r=yes || r=no
check "a section from another branch carries a warning naming it" "$r" yes
printf '%s' "$out" | grep -c '^Warning:' | grep -q '^1$' && r=yes || r=no
check "a section on this branch adds no warning" "$r" yes
{ printf '## implement-backlog\n'; awk 'BEGIN { for (i = 0; i < 200; i++) print "Unverified: claim number " i " still needs its evidence" }'
  printf '## parallel-lanes\nRun: .worktrees/runs/r1\nNext: lanes status\n'; } > "$repo/docs/plans/.devos-state.md"
run compact "$repo"
printf '%s' "$out" | grep -q '^Next: lanes status$' && r=yes || r=no
check "a long section does not push a later one out of the card" "$r" yes
printf '%s' "$out" | grep -q '^\[section cut: read the file\]$' &&printf '%s' "$out" | grep -q '^## implement-backlog$' && r=yes || r=no
check "the long section keeps its heading and ends with a marker" "$r" yes
card=$(printf '%s\n' "$out" | wc -c | tr -d ' ')
[ "$card" -le 1024 ] && r=yes || r=no
check "a card with a long section stays within the cap ($card bytes)" "$r" yes
printf 'Branch: main\nItem: CART-12\n' > "$repo/docs/plans/.devos-state.md"

# HOOKS-27: a state file git does not ignore is left out with the reason, never its text.
mv "$repo/.gitignore" "$tmp/gitignore"
printf 'Item: SECRETMARK\n' > "$repo/docs/plans/.devos-state.md"
run compact "$repo"
printf '%s' "$out" | grep -q '^State (docs/plans/.devos-state.md) left out: git does not ignore it' && r=yes || r=no
check "a state file that is not ignored: the card says why it is left out" "$r" yes
printf '%s' "$out" | grep -q SECRETMARK && r=yes || r=no
check "and shows none of its text" "$r" no
mv "$tmp/gitignore" "$repo/.gitignore"
run compact "$repo"
printf '%s' "$out" | grep -q 'left out' && r=yes || r=no
check "an ignored state file: no such line" "$r" no
printf 'Branch: main\nItem: CART-12\n' > "$repo/docs/plans/.devos-state.md"

ln -s /dev/zero "$repo/AGENTS.md"
run compact "$repo"
printf '%s' "$out" | grep -q '^Newest plan: docs/plans/2026-10-15-checkout-retry.md (changed' && r=yes || r=no
check "an AGENTS.md linked to /dev/zero still gives the card" "$r" yes
rm "$repo/AGENTS.md"

# A git that hangs on every call but the first costs at most the shared budget, not 3 s per call.
mkdir -p "$tmp/slowbin"
printf '#!/bin/sh\ncase "$*" in *"rev-parse --show-toplevel"*) exec "%s" "$@" ;; esac\necho x >> "%s/hung"\nexec sleep 10\n' \
  "$(command -v git)" "$tmp" > "$tmp/slowbin/git"
chmod +x "$tmp/slowbin/git"
: > "$tmp/hung"
start=$(date +%s)
out=$(printf '{"source":"compact","cwd":"%s"}' "$repo" | env -i PATH="$tmp/slowbin:$PATH" HOME="$HOME" CLAUDE_PLUGIN_DATA="$tmp/data" \
  DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" 2>"$tmp/stderr")
check "a hanging git: no crash" "$(cat "$tmp/stderr")" ""
took=$(($(date +%s) - start))
# R-45: the contract is the call count: the 6 s budget lets at most 2 of the 3 s timeouts start (3 under a stalled
# clock). The wall clock is only a loose guard, well above the budget and below the hook's 10 s timeout in hooks.json.
hung=$(wc -l < "$tmp/hung" | tr -d ' ')
[ "$hung" -ge 1 ] && [ "$hung" -le 3 ] && r=yes || r=no
check "a hanging git is started at most 3 times ($hung)" "$r" yes
[ "$took" -le 9 ] && r=yes || r=no
check "a hanging git stays under the hook's timeout (${took} s)" "$r" yes
printf '%s' "$out" | grep -q '^## developer-os state card$' && r=yes || r=no
check "a hanging git still gives the card" "$r" yes

mkdir -p "$tmp/plain"
run compact "$tmp/plain"
check "outside a git repository: nothing" "$out" ""
check "outside a git repository: exit 0" "$code" 0

run compact "$tmp/missing"
check "missing cwd: nothing" "$out" ""

out=$(cd "$repo" && printf '{"source":"resume"}' | env -i PATH="$PATH" HOME="$HOME" GIT_CONFIG_GLOBAL=/dev/null \
  CLAUDE_PLUGIN_DATA="$tmp/data" DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" 2>"$tmp/stderr")
printf '%s' "$out" | grep -q '^## developer-os state card$' && r=yes || r=no
check "no cwd in the input: the card for the current directory" "$r" yes
check "no cwd in the input: no crash" "$(cat "$tmp/stderr")" ""

out=$(printf 'not json' | env -i PATH="$PATH" HOME="$HOME" CLAUDE_PLUGIN_DATA="$tmp/data" DEVELOPER_OS_HOOK_TRACE=1 \
  python3 "$hook" 2>"$tmp/stderr"); code=$?
check "malformed input: nothing" "$out" ""
check "malformed input: exit 0" "$code" 0
check "malformed input: no crash" "$(cat "$tmp/stderr")" ""

[ "$failed" -eq 0 ] && echo "state-card: all passed"
exit "$failed"
