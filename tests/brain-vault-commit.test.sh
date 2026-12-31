#!/bin/sh
# plugin/skills/brain-capture/vault_commit.py: commits only the named vault paths.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
C=$(cd "$(dirname "$0")/.." && pwd)/plugin/skills/brain-capture/vault_commit.py
. "$(dirname "$0")/lib.sh" || exit 1
expect() { assert_eq "vault_commit: $1" "$2" "$3"; }
vc() { python3 -I "$C" "$@" | sed 's/^committed [0-9a-f]*$/committed/'; }
init() {
  git init -q "$1"
  git -C "$1" config core.hooksPath /dev/null
}

# The vault is a subdirectory of the repository, as in a repo/content layout.
r=$T/repo; V=$r/vault
init "$r"
mkdir -p "$V/_inbox" "$V/DEV" "$V/_archive"
printf 'old\n' > "$V/DEV/old.md"
printf '.obsidian/workspace.json\n' > "$V/.gitignore"
git -C "$r" add -A
git -C "$r" commit -q -m base

printf 'other\n' > "$r/other.txt"
git -C "$r" add other.txt
printf 'note\n' > "$V/_inbox/new-note.md"
expect "commits with something else staged" "committed" "$(vc "$V" 'brain-capture: new-note' _inbox/new-note.md)"
expect "the commit holds only the note" "vault/_inbox/new-note.md" "$(git -C "$r" show --name-only --format= HEAD)"
expect "the unrelated file stays staged" "other.txt" "$(git -C "$r" diff --cached --name-only)"

mv "$V/_inbox/new-note.md" "$V/DEV/new-note.md"
expect "a move commits" "committed" "$(vc "$V" 'brain-review: promote new-note' _inbox/new-note.md DEV/new-note.md)"
expect "both sides of the move" "D	vault/_inbox/new-note.md
A	vault/DEV/new-note.md" "$(git -C "$r" show --no-renames --name-status --format= HEAD | sort -r)"

# garden.py prints its paths with `./`; git prints them without it.
printf 'edited\n' >> "$V/DEV/new-note.md"
expect "a ./ path commits" "committed" "$(vc "$V" 'brain-garden: new-note' ./DEV/new-note.md)"
expect "only the ./ path" "vault/DEV/new-note.md" "$(git -C "$r" show --name-only --format= HEAD)"

# A move already staged (or left staged by a refused commit) commits both sides too.
mv "$V/DEV/new-note.md" "$V/_archive/new-note.md"
git -C "$r" add -A vault
expect "a staged move commits" "committed" "$(vc "$V" 'brain-review: reject new-note' DEV/new-note.md _archive/new-note.md)"
expect "both sides of the staged move" "D	vault/DEV/new-note.md
A	vault/_archive/new-note.md" "$(git -C "$r" show --no-renames --name-status --format= HEAD | sort -r)"

printf 'never tracked\n' > "$V/_archive/stray.md"
expect "an untracked source is dropped" "committed" "$(vc "$V" 'brain-review: reject stray' _inbox/stray.md _archive/stray.md)"
expect "only the destination" "vault/_archive/stray.md" "$(git -C "$r" show --name-only --format= HEAD)"

mkdir -p "$V/.obsidian"; printf '{}\n' > "$V/.obsidian/workspace.json"
expect "an ignored path is skipped" "skipped: nothing to commit" "$(vc "$V" 'brain-garden: x' .obsidian/workspace.json)"
expect "an unchanged path is skipped" "skipped: nothing to commit" "$(vc "$V" 'brain-garden: x' DEV/old.md)"
expect "the unrelated file is still staged" "other.txt" "$(git -C "$r" diff --cached --name-only)"

printf 'conflict\n' > "$V/DEV/old.md"
git -C "$r" rev-parse HEAD > "$r/.git/MERGE_HEAD"
expect "merge in progress" "skipped: a merge, rebase, cherry-pick or revert is in progress" "$(vc "$V" 'm' DEV/old.md)"
rm "$r/.git/MERGE_HEAD"
git -C "$r" checkout -q --detach
expect "detached HEAD" "skipped: detached HEAD" "$(vc "$V" 'm' DEV/old.md)"
git -C "$r" checkout -q -
mkdir -p "$T/hooks"; printf '#!/bin/sh\necho refused >&2\nexit 1\n' > "$T/hooks/pre-commit"; chmod +x "$T/hooks/pre-commit"
git -C "$r" config core.hooksPath "$T/hooks"
expect "a refused commit" "skipped: git commit: refused" "$(vc "$V" 'm' DEV/old.md)"
git -C "$r" config core.hooksPath /dev/null
git -C "$r" reset -q -- vault/DEV/old.md
mkdir -p "$T/plain"
expect "no git tree" "skipped: not a git work tree" "$(vc "$T/plain" 'm' a.md)"

# TEST-19: a real conflicted cherry-pick, revert or rebase is skipped before anything is staged, so the note keeps its
# conflict stages. A conflicted rebase also detaches HEAD, so only its marker gives this message.
busy="skipped: a merge, rebase, cherry-pick or revert is in progress"
conflicted() {   # repository: a.md changed twice on the branch, and once on `side` from the first commit
  init "$1"
  for n in one two three; do
    printf '%s\n' "$n" > "$1/a.md"; git -C "$1" add a.md; git -C "$1" commit -q -m "$n"
  done
  git -C "$1" branch -M main
  git -C "$1" checkout -q -b side HEAD~2
  printf 'side\n' > "$1/a.md"; git -C "$1" commit -q -m side -- a.md
}
left() { git -C "$1" status --porcelain -- a.md; }

conflicted "$T/pick"
git -C "$T/pick" cherry-pick main >/dev/null 2>&1
expect "a conflicted cherry-pick: fixture" "UU a.md" "$(left "$T/pick")"
expect "a conflicted cherry-pick is skipped" "$busy" "$(vc "$T/pick" 'm' a.md)"
expect "a conflicted cherry-pick: nothing staged" "UU a.md" "$(left "$T/pick")"

conflicted "$T/revert"
git -C "$T/revert" checkout -q main
git -C "$T/revert" revert --no-edit HEAD~1 >/dev/null 2>&1
expect "a conflicted revert: fixture" "UU a.md" "$(left "$T/revert")"
expect "a conflicted revert is skipped" "$busy" "$(vc "$T/revert" 'm' a.md)"
expect "a conflicted revert: nothing staged" "UU a.md" "$(left "$T/revert")"

for backend in merge apply; do   # .git/rebase-merge and .git/rebase-apply
  conflicted "$T/rebase-$backend"
  git -C "$T/rebase-$backend" rebase "--$backend" main >/dev/null 2>&1
  expect "a conflicted rebase ($backend): fixture" "UU a.md" "$(left "$T/rebase-$backend")"
  expect "a conflicted rebase ($backend) is skipped" "$busy" "$(vc "$T/rebase-$backend" 'm' a.md)"
  expect "a conflicted rebase ($backend): nothing staged" "UU a.md" "$(left "$T/rebase-$backend")"
done

# A fresh repository with no commit yet.
init "$T/fresh"; printf 'n\n' > "$T/fresh/a.md"
expect "first commit" "committed" "$(vc "$T/fresh" 'brain-capture: a' a.md)"

# SCRIPT-11: git quotes `"` and `\` in a listed name, which must not read as another path.
for n in 'DEV/a"b.md' 'DEV/c\d.md'; do
  printf 'q\n' > "$T/fresh/a.md"; mkdir -p "$T/fresh/DEV"; printf 'n\n' > "$T/fresh/$n"
  expect "a new note named $n commits" "committed" "$(vc "$T/fresh" 'brain-capture: odd' "$n" 2>&1)"
  printf 'edit\n' >> "$T/fresh/$n"
  expect "an edit of $n commits" "committed" "$(vc "$T/fresh" 'brain-garden: odd' "$n" 2>&1)"
done

python3 -I "$C" "$V" 'm' ../escape.md 2>/dev/null; expect "a .. path is refused" "2" "$?"
python3 -I "$C" relative 'm' a.md 2>/dev/null; expect "a relative vault is refused" "2" "$?"
# A path naming the whole vault, a directory or git's own files would commit every pending change.
printf 'staged\n' > "$V/DEV/staged.md"; git -C "$r" add vault/DEV/staged.md; printf 'loose\n' > "$V/DEV/loose.md"
head=$(git -C "$r" rev-parse HEAD)
for p in . ./ DEV DEV/ DEV/. ./DEV '' .git/config DEV/../.git; do
  python3 -I "$C" "$V" 'm' "$p" 2>/dev/null; expect "the path '$p' is refused" "2" "$?"
done
mkdir -p "$V/gone"; printf 'g\n' > "$V/gone/a.md"; git -C "$r" add vault/gone/a.md; git -C "$r" commit -q -m gone -- vault/gone/a.md
rm -r "$V/gone"; head=$(git -C "$r" rev-parse HEAD)
python3 -I "$C" "$V" 'm' gone 2>/dev/null; expect "a directory deleted on disk is refused" "2" "$?"
init "$T/top"; printf 'n\n' > "$T/top/a.md"
python3 -I "$C" "$T/top" 'm' .git/HEAD 2>/dev/null; expect "a path under .git is refused" "2" "$?"
expect "nothing was committed" "$head" "$(git -C "$r" rev-parse HEAD)"

# BRAIN-21: a hook that never ends, or no git at all, ends as `skipped:`, never a hang or a traceback.
printf 'slow\n' > "$V/DEV/slow.md"
# The hook writes nowhere: holding git's pipes, one that was not killed would keep vault_commit.py waiting until it ended.
mkdir -p "$T/slowhooks"; printf '#!/bin/sh\nexec >/dev/null 2>&1\necho $$ > "%s/hookpid"\nsleep 30 &\necho $! > "%s/sleeppid"\nwait\n' "$T" "$T" > "$T/slowhooks/pre-commit"
chmod +x "$T/slowhooks/pre-commit"
git -C "$r" config core.hooksPath "$T/slowhooks"
py=$(command -v python3)
hang=$("$py" -I -c '
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vault_commit", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
m.COMMIT_TIMEOUT = 1
sys.exit(m.main(sys.argv[2:]))' "$C" "$V" 'm' DEV/slow.md 2>&1)
expect "a hanging commit hook ends as skipped" "skipped: git commit timed out after 1s" "$hang"
expect "a timed-out commit leaves no index.lock" "absent" "$([ -e "$r/.git/index.lock" ] && echo "present: $r/.git/index.lock" || echo absent)"
# kill -0 finds a killed orphan until the system reaps it, so ask for up to 2 s; one that was not killed sleeps for 30.
for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  alive=none
  for f in hookpid sleeppid; do kill -0 "$(cat "$T/$f")" 2>/dev/null && alive="$f alive"; done
  [ "$alive" = none ] && break
  perl -e 'select(undef, undef, undef, 0.1)'
done
expect "the hook's processes are gone" "none" "$alive"
git -C "$r" config core.hooksPath /dev/null
expect "a normal commit follows" "committed" "$(vc "$V" 'after timeout' DEV/slow.md)"
expect "no git on PATH ends as skipped" "skipped: cannot run git: [Errno 2] No such file or directory: 'git'" "$(PATH=/nonexistent "$py" -I "$C" "$V" 'm' DEV/slow.md 2>&1)"

exit "$failed"
