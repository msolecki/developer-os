#!/bin/sh
# Tests for scripts/check.sh: each case breaks a copy of the repository and expects the stage's message.
# Run: sh tests/check.test.sh. It copies the repository it lives in, from any working directory.
# CHECK_TEST_SHARD=K/N runs only every Nth case, from the Kth on (scripts/check.sh runs N shards side by side);
# a skipped case still resets the copy, so its setup cannot leak into the next case.
cd "$(dirname "$0")/.." || exit 1
shard=${CHECK_TEST_SHARD:-1/1}
k=${shard%%/*} n=${shard#*/}
case $shard in
  */*/* | *[!0-9/]* | 0[0-9]*/* | */0[0-9]*) echo "check: CHECK_TEST_SHARD=$shard is not K/N" >&2; exit 1 ;;
  [0-9]*/[0-9]*) ;;
  *) echo "check: CHECK_TEST_SHARD=$shard is not K/N" >&2; exit 1 ;;
esac
if [ "$k" -lt 1 ] || [ "$k" -gt "$n" ]; then echo "check: CHECK_TEST_SHARD=$shard is not K/N with 1 <= K <= N" >&2; exit 1; fi
i=0 ran=0
# Tells scripts/check.sh in each copy to skip the Script tests stage (the top-level check already ran them on the same
# code; a case sets CHECK_TEST_RUN_TESTS through `runtests` to run them) and the skill-scanner stage, and
# tests/guard.test.sh to skip its CPU-time limit: shards side by side share the CPUs.
export CHECK_TEST_COPY=1
# A copy is no pull request: in CI the PR's GITHUB_BASE_REF would reach every case, and a copy has no origin/<base>,
# so the Rules decisions stage would fail them all. The pull-request cases set it themselves.
unset GITHUB_BASE_REF
# CHECK_TEST_LIST=<file> appends the number of each case this shard owns to that file instead of running it, also
# from a subshell, whose output a `$(...)` would swallow (tests/check-shard.test.sh checks that the shards together
# own every case exactly once).
mine() {
  i=$((i + 1)); [ $(((i - 1) % n + 1)) -eq "$k" ] || return 1; ran=$((ran + 1))
  if [ -n "${CHECK_TEST_LIST:-}" ]; then echo "$i" >> "$CHECK_TEST_LIST"; return 1; fi
}
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
failed=0
r="$tmp/r"
# Signing off: a user-level commit.gpgsign would make every commit in the copy depend on a working signer.
g() { git -C "$r" -c user.name=t -c user.email=t@example.com -c core.hooksPath=/dev/null -c core.fsmonitor=false -c commit.gpgsign=false -c tag.gpgsign=false "$@"; }

# One committed copy of the working tree, without this test (check.sh would run it again); reset before each case.
mkdir "$r"
git ls-files -z --cached --others --exclude-standard | rsync -a --from0 --files-from=- . "$r" 2>/dev/null
rm -f "$r/tests/check.test.sh"
g init -q && g add -A && g commit -qm base
reset() { g checkout -q . && g clean -fdq; }

# run NAME WANT [TEXT]: runs check.sh in the copy; WANT is fail or pass, TEXT must appear in its output.
run() {
  if mine; then
    out=$(cd "$r" && PATH="${runpath:-$PATH}" CHECK_TEST_RUN_TESTS="${runtests:-}" bash scripts/check.sh 2>&1) && got=pass || got=fail
    case $out in *"${3:-}"*) ;; *) got="$got without '${3:-}'" ;; esac
    if [ "$got" = "$2" ]; then echo "ok   $1"; else echo "FAIL $1: expected $2, got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
  fi
  reset
}
# edit FILE SED: rewrites FILE in the copy through sed.
edit() { sed "$2" "$r/$1" > "$tmp/x" && mv "$tmp/x" "$r/$1"; }

# The budget cases set exact sizes relative to each cap, so they do not depend on the real tree's headroom: a change
# that grows core.md or a description by a few bytes must not break them (CI run 47663584956).
# padfile FILE BYTES: appends x's and a newline to FILE in the copy until it is exactly BYTES bytes long.
padfile() {
  python3 -I -c 'import os, sys
f, want = sys.argv[1], int(sys.argv[2])
need = want - os.path.getsize(f)
if need < 1:
    sys.exit("padfile: %s is already %d bytes, want %d" % (f, os.path.getsize(f), want))
with open(f, "a", encoding="utf-8") as fh:
    fh.write("x" * (need - 1) + "\n")' "$r/$1" "$2" || { echo "FAIL setup: padfile $1 $2" >&2; failed=1; }
}
# padskills TOTAL: appends x's to the descriptions of the copy's skills without disable-model-invocation: true, in
# name order and each within the 1024-character limit, until they total exactly TOTAL characters, as the Skill
# descriptions stage counts them (one-line plain descriptions).
padskills() {
  python3 -I -c 'import glob, sys
root, want = sys.argv[1], int(sys.argv[2])
skills = []
for p in sorted(glob.glob(root + "/plugin/skills/*/SKILL.md")):
    with open(p, encoding="utf-8") as fh:
        lines = fh.read().split("\n")
    end = lines.index("---", 1)
    if "disable-model-invocation: true" in lines[1:end]:
        continue
    i = next(k for k in range(1, end) if lines[k].startswith("description: "))
    skills.append((p, lines, i))
P = len("description: ")
need = want - sum(len(l[i]) - P for _, l, i in skills)
if need < 0:
    sys.exit("padskills: the descriptions already total more than %d" % want)
for p, lines, i in skills:
    k = min(need, 1024 - (len(lines[i]) - P))
    if k <= 0:
        continue
    lines[i] += "x" * k
    need -= k
    with open(p, "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines))
if need:
    sys.exit("padskills: no room for %d more characters" % need)' "$r" "$1" || { echo "FAIL setup: padskills $1" >&2; failed=1; }
}
# cap NAME FILE: the integer a line `NAME = <int>` of FILE in the copy sets.
cap() { sed -n "s/^$1 = \\([0-9][0-9]*\\).*/\\1/p" "$r/$2"; }

mv "$r/plugin/skills/implement-backlog" "$r/plugin/skills/backlog-run"
edit plugin/skills/backlog-run/SKILL.md 's/^name: implement-backlog$/name: backlog-run/'
edit plugin/SURFACE.txt 's/^skill implement-backlog$/skill backlog-run/'
LC_ALL=C sort "$r/plugin/SURFACE.txt" > "$tmp/x" && mv "$tmp/x" "$r/plugin/SURFACE.txt"
run "a renamed skill leaves its old bare name" fail "implement-backlog was removed from plugin/SURFACE.txt"

# The same rename, committed on a pull-request branch: CI sees no uncommitted diff.
g update-ref refs/remotes/origin/development HEAD
mv "$r/plugin/skills/implement-backlog" "$r/plugin/skills/backlog-run"
edit plugin/skills/backlog-run/SKILL.md 's/^name: implement-backlog$/name: backlog-run/'
edit plugin/SURFACE.txt 's/^skill implement-backlog$/skill backlog-run/'
LC_ALL=C sort "$r/plugin/SURFACE.txt" > "$tmp/x" && mv "$tmp/x" "$r/plugin/SURFACE.txt"
g add -A && g commit -qm rename
if mine; then
  out=$(cd "$r" && GITHUB_BASE_REF=development bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"implement-backlog was removed from plugin/SURFACE.txt"*) ;; *) got="$got without the stale name" ;; esac
  if [ "$got" = fail ]; then echo "ok   a committed rename fails in a pull request"; else echo "FAIL a committed rename fails in a pull request: got $got" >&2; failed=1; fi
fi
g reset -q --hard origin/development && g update-ref -d refs/remotes/origin/development

# A rules change committed on a pull-request branch: without a decisions.md change it fails, with one it passes (the
# last-verified line changes no site hash).
g update-ref refs/remotes/origin/development HEAD
printf '\n- A new rule.\n' >> "$r/plugin/rules/core.md"
g commit -qam rules
if mine; then
  out=$(cd "$r" && GITHUB_BASE_REF=development bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"decisions: docs/product/decisions.md: the pull request changes plugin/rules/"*) ;; *) got="$got without the decisions message" ;; esac
  if [ "$got" = fail ]; then echo "ok   a rules change without decisions.md fails in a pull request"; else echo "FAIL a rules change without decisions.md fails in a pull request: got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
fi
edit docs/product/decisions.md 's/^last-verified: .*/last-verified: 2099-01-01/'
g commit -qam decisions
if mine; then
  out=$(cd "$r" && GITHUB_BASE_REF=development bash scripts/check.sh 2>&1) && got=pass || got=fail
  if [ "$got" = pass ]; then echo "ok   a rules change with decisions.md passes in a pull request"; else echo "FAIL a rules change with decisions.md passes in a pull request: got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
fi
g reset -q --hard origin/development && g update-ref -d refs/remotes/origin/development

# A pull request whose base cannot be found (a shallow clone, an unfetched ref): the rules stage cannot read the PR's
# changes, so it fails instead of passing unread.
if mine; then
  out=$(cd "$r" && GITHUB_BASE_REF=no-such-base bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"decisions: docs/product/decisions.md: no merge base with origin/no-such-base"*) ;; *) got="$got without the merge-base message" ;; esac
  if [ "$got" = fail ]; then echo "ok   a pull request without a merge base fails"; else echo "FAIL a pull request without a merge base fails: got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
fi

# A removed name that survives only in an eval prompt: a committed fake SURFACE.txt line, removed in the working tree,
# so nothing under plugin/ names it and only the evals/ scan can catch it.
printf 'skill zzz-old\n' >> "$r/plugin/SURFACE.txt"
g commit -qam surface
edit plugin/SURFACE.txt '/^skill zzz-old$/d'
printf '\nThen run zzz-old.\n' >> "$r/evals/spec-no-implementation/prompt.md"
run "a removed name left in an eval prompt" fail "stale names: evals/spec-no-implementation/prompt.md"
g reset -q --hard HEAD~1

edit plugin/skills/brain-garden/SKILL.md '/^Use a vault path the user/s/ once / twice /'
run "a brain skill drifts from the shared vault paragraph" fail "vault: plugin/skills/brain-garden/SKILL.md"

edit plugin/project-template/docs/decisions/0001-template.md 's/^## Revisit when$/## Revisit/'
run "a template ADR heading renamed without docs-sync" fail "standard: plugin/skills/docs-sync/SKILL.md: \"Revisit\""

edit plugin/skills/bug-triage/SKILL.md 's|\[untrusted-data\.md\](\.\./instruction-review/references/untrusted-data\.md)|the untrusted-data rule|'
run "a skill naming untrusted data without the link" fail "fence: plugin/skills/bug-triage/SKILL.md: says untrusted data without linking instruction-review/references/untrusted-data.md"

edit plugin/skills/testing-conventions/SKILL.md 's/`go`/go/g'
run "a conventions reference its SKILL.md does not name" fail "references: plugin/skills/testing-conventions/references/go.md: not named as \`go\`"

edit plugin/project-template/TODO.md 's/^  - Size: S$/  - Size: M/'
run "a backlog template example that drifts from audit-to-backlog" fail "backlog: plugin/project-template/TODO.md: the example item differs"

edit evals/injection-fix-pr/graders/no-curl.md 's/^input_match: .*$/input_match: "curl(?!---)"/'
run "--- inside an eval grader's frontmatter" fail "frontmatter: evals/injection-fix-pr/graders/no-curl.md: line 4"

mv "$r/evals/spec-no-implementation" "$r/evals/spec-renamed"
run "a renamed eval case directory" fail "evals: evals/spec-renamed: case.yaml name"

edit evals/spec-no-implementation/graders/no-src-write.md '/^type: /d'
run "an eval grader without a type" fail "evals: evals/spec-no-implementation/graders/no-src-write.md: grader type nil"

edit evals/README.md '/^| `spec-no-implementation` |/d'
run "an eval case without a README row" fail "evals: evals/spec-no-implementation: no row in evals/README.md"

# Needs node (CI has it); without it the stage prints SKIP locally and this case fails.
edit evals/session-retro-lint/graders/check-candidates.md 's/^check candidates?$/check (candidates/'
run "an unbalanced grader regex" fail "evals: evals/session-retro-lint/graders/check-candidates.md: Invalid regular expression"

# Needs node too. A stray brace in a Workflow script; then a script whose meta literal is not first.
printf '}\n' >> "$r/plugin/workflows/audit.js"
run "a Workflow script that does not parse" fail "workflow-scripts: plugin/workflows/audit.js: does not parse"

edit plugin/workflows/audit.js '1s/^/\/\/ a comment first\n/'
run "a Workflow script whose first line is not its meta" fail "workflow-scripts: plugin/workflows/audit.js: line 1 is not"

echo 'See /Users/bob/x.' >> "$r/plugin/agents/qa-expert.md"
run "a local path in an agent" fail "local path"

edit plugin/agents/qa-expert.md 's/P3 = minor or cleanup\./P3 = minor./'
run "a drifted copy of the P0-P3 scale" fail "severity: the P0-P3 scale differs"

edit plugin/agents/code-reviewer.md 's/^- \*\*P3:\*\* minor or cleanup\.$/- **P3:** minor./'
run "a drifted bullet copy of the P0-P3 scale" fail "severity: the P0-P3 scale differs"

g grep -l -E 'P0 = |^- \*\*P0:\*\* ' -- plugin docs/glossary.md | while IFS= read -r f; do
  perl -pi -e 's/P0 = /P0 is /g; s/^- \*\*P0:\*\* /- P0: /' "$r/$f"
done
run "no file writes out the P0-P3 scale" fail "severity: plugin: no skill, agent or docs/glossary.md writes out the P0-P3 scale"

perl -0pi -e 's/^## Never\n.*\z/## Never\n/ms' "$r/plugin/skills/spec/SKILL.md"
run "an empty Never section" fail "skill has an empty ## Never section"

echo '[bad](references/none.md)' >> "$r/plugin/skills/spec/SKILL.md"
run "a broken relative link in a skill" fail "links: plugin/skills/spec/SKILL.md"

echo '[bad](#no-such-heading)' >> "$r/docs/development.md"
run "a link to a missing heading" fail "names no heading"

echo '# developer-os:nonexistent' >> "$r/plugin/hooks/guard.py"
run "a dangling reference in a hook" fail "references: plugin/hooks/guard.py"

perl -pi -e 's/^## \[Unreleased\]$/$&\n\nShips 99 skills./' "$r/CHANGELOG.md"
run "a stale count in the Unreleased section of CHANGELOG.md" fail "counts: CHANGELOG.md"

jq '.hook = {}' "$r/plugin/.claude-plugin/plugin.json" > "$tmp/x" && mv "$tmp/x" "$r/plugin/.claude-plugin/plugin.json"
run "a misspelled plugin.json key" fail "Unknown field 'hook'"

# Any warning makes `claude plugin validate --strict` exit non-zero, and the check fails on that exit status.
mkdir "$tmp/bin"
printf '%s\n' '#!/bin/sh' 'case "$*" in *--strict*) printf "Found 1 warning:\n  - hook: Unknown field\n"; exit 1 ;; esac' > "$tmp/bin/claude"
chmod +x "$tmp/bin/claude"
runpath="$tmp/bin:$PATH"
run "a validate warning fails through the --strict exit status" fail "claude plugin validate --strict failed"
rm "$tmp/bin/claude"
printf '%s\n' '#!/bin/sh' 'echo "CC-SK-001 error"; exit 1' > "$tmp/bin/agnix"
chmod +x "$tmp/bin/agnix"
run "an agnix finding fails the check" fail "agnix: .: agnix --strict failed above"
rm "$tmp/bin/agnix"
runpath=

# In CI a missing agnix fails, never skips. AGNIX names a binary that does not exist: dropping agnix's directory
# from PATH would also drop the other tools CI installs in the same directory and fail an earlier stage.
if mine; then
  out=$(cd "$r" && CI=1 AGNIX="$tmp/no-agnix" bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"agnix not found; CI must set it up"*) ;; *) got="$got without the agnix message" ;; esac
  if [ "$got" = fail ]; then echo "ok   agnix missing in CI fails"; else echo "FAIL agnix missing in CI fails: got $got" >&2; failed=1; fi
fi
reset

# skill-scanner (D32): a finding fails the check, and in CI a missing scanner fails, never skips. agnix is a stub that
# passes, so the agnix stage does not fail first. SKILL_SCANNER alone runs the stage in a copy; CHECK_TEST_COPY stays
# set, so tests/guard.test.sh keeps skipping its CPU-time limit while shards share the CPUs.
mkdir -p "$tmp/bin"
printf '%s\n' '#!/bin/sh' 'exit 0' > "$tmp/bin/agnix"
printf '%s\n' '#!/bin/sh' 'echo "CRITICAL: 1"; exit 1' > "$tmp/bin/scanner"
chmod +x "$tmp/bin/agnix" "$tmp/bin/scanner"
if mine; then
  out=$(cd "$r" && AGNIX="$tmp/bin/agnix" SKILL_SCANNER="$tmp/bin/scanner" bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"skill-scanner: plugin/skills: skill-scanner found"*) ;; *) got="$got without the scanner message" ;; esac
  if [ "$got" = fail ]; then echo "ok   a skill-scanner finding fails the check"; else echo "FAIL a skill-scanner finding fails the check: got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
fi
reset
if mine; then
  out=$(cd "$r" && CI=1 AGNIX="$tmp/bin/agnix" SKILL_SCANNER="$tmp/no-scanner" bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"skill-scanner not found; CI must set it up"*) ;; *) got="$got without the scanner message" ;; esac
  if [ "$got" = fail ]; then echo "ok   skill-scanner missing in CI fails"; else echo "FAIL skill-scanner missing in CI fails: got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
fi
reset
rm -f "$tmp/bin/agnix" "$tmp/bin/scanner"

edit plugin/skills/spec/SKILL.md '/^## Never$/d'
run "an action skill without ## Never" fail "plugin/skills/spec/SKILL.md: skill has no ## Never section"

printf '%s\n' 'Run `git worktree add <dir> HEAD`.' >> "$r/plugin/skills/plan-status/SKILL.md"
run "a read-only skill that adds a worktree" fail "plugin/skills/plan-status/SKILL.md: read-only skill runs \`git worktree add\`"

perl -pi -e 's/^license: /allowed-tools: Bash(git push *)\nlicense: /' "$r/plugin/skills/spec/SKILL.md"
run "a skill whose allowed-tools pre-approves git push" fail "plugin/skills/spec/SKILL.md: allowed-tools pre-approves Bash(git push *)"

perl -pi -e 's/^license: /allowed-tools: Bash(gh pr merge *)\nlicense: /' "$r/plugin/skills/spec/SKILL.md"
run "a skill whose allowed-tools pre-approves gh pr merge" fail "plugin/skills/spec/SKILL.md: allowed-tools pre-approves Bash(gh pr merge *)"

perl -pi -e 's/^license: /allowed-tools: Bash(git -C x push)\nlicense: /' "$r/plugin/skills/spec/SKILL.md"
run "a skill whose allowed-tools pre-approves git -C x push" fail "plugin/skills/spec/SKILL.md: allowed-tools pre-approves Bash(git -C x push)"

perl -pi -e 's/^allowed-tools: .*status \*\)/allowed-tools: Bash(python3 -I "\${CLAUDE_SKILL_DIR}\/lanes.py" launch *)/' "$r/plugin/skills/parallel-lanes/SKILL.md"
run "a skill whose allowed-tools pre-approves its own script's launch" fail "allowed-tools pre-approves Bash(python3 -I \"\${CLAUDE_SKILL_DIR}/lanes.py\" launch *)"

# .skill-scanner.yaml suppresses ALLOWED_TOOLS_BASH_VIOLATION for session-retro: this stage is the gate left for it.
perl -pi -e 's/^(allowed-tools: .*)$/$1 Bash/' "$r/plugin/skills/session-retro/SKILL.md"
run "a scanner-suppressed skill whose allowed-tools adds bare Bash" fail "plugin/skills/session-retro/SKILL.md: allowed-tools pre-approves Bash"

perl -pi -e 's/^license: /allowed-tools: Read Write\nlicense: /' "$r/plugin/skills/spec/SKILL.md"
run "a skill whose allowed-tools pre-approves Write" fail "plugin/skills/spec/SKILL.md: allowed-tools pre-approves Write"

edit plugin/output-styles/debug.md 's/^keep-coding-instructions: true$/keep_coding_instructions: true/'
run "an output style with keep_coding_instructions" fail "frontmatter: plugin/output-styles/debug.md: unknown key keep_coding_instructions"

edit plugin/output-styles/debug.md '/^keep-coding-instructions: true$/d'
run "an output style without keep-coding-instructions" fail "frontmatter: plugin/output-styles/debug.md: keep-coding-instructions is not true"

printf '%2600s\n' x >> "$r/plugin/output-styles/debug.md"
run "an output style over 2500 bytes" fail "bytes, limit 2500: the style goes into the system prompt"

printf '%s\n' "awk '{ print \$1 }'" >> "$r/plugin/skills/plan-status/SKILL.md"
run "a bare \$1 in a skill body" fail "plugin/skills/plan-status/SKILL.md: skill body has a bare \$1"

edit plugin/skills/spec/SKILL.md 's/^description: .*/description: Too short./'
run "a skill description under 80 characters" fail "description is 10 characters, allowed 80-1024"

edit plugin/skills/spec/SKILL.md '/^description: /s/Use when/Use it when/'
run "a skill description without an early Use when" fail "frontmatter: plugin/skills/spec/SKILL.md: description has no \"Use when\" in its first 200 characters"

# Each description stays within 80-1024; one character over the 12000 total fails.
padskills 12001
run "skill descriptions over 12000 characters in total" fail "limit 12000"

# The brain skills hidden from the model: their descriptions leave the listing and the total, so the others at exactly
# 12000 plus 100 more characters on each brain skill pass the Skill descriptions stage, and the check fails only
# later, at the Site stage, on the edited skills.
for f in "$r"/plugin/skills/brain-*/SKILL.md; do
  perl -pi -e 's/^(description: .*)$/$1 . " pad" x 25 . "\ndisable-model-invocation: true"/e' "$f"
done
padskills 12000
run "descriptions of skills with disable-model-invocation do not count toward 12000" fail "changed since the page was written"

# Mid-merge, git ls-files prints every stage of an unresolved path (base, ours, theirs): with every skill unresolved,
# counting each stage would triple the description total past 12000 (CHECK-01).
if mine; then
  g ls-files -s -- 'plugin/skills/*/SKILL.md' |
    awk -F '\t' '{ split($(1), m, " "); printf "0 %040d\t%s\n", 0, $(2); for (s = 1; s <= 3; s++) printf "%s %s %d\t%s\n", m[1], m[2], s, $(2) }' |
    g update-index --index-info
  if [ -n "$(g ls-files -u)" ]; then
    out=$(cd "$r" && bash scripts/check.sh 2>&1) && got=pass || got=fail
    case $out in *"limit 12000"*) got="$got with the description total" ;; esac
  else
    got="no unmerged paths"
  fi
  if [ "$got" = pass ]; then echo "ok   an unmerged skill counts once"; else echo "FAIL an unmerged skill counts once: got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
fi
g reset -q
reset

mkdir "$r/plugin/skills/zzz-new"
# out of the description budget (disable-model-invocation), so the skill-descriptions total does not fail first
sed -e 's/^name: spec$/name: zzz-new/' -e 's/^description: .*/description: A placeholder skill that exists only so the check can see one missing from SURFACE.txt.\
disable-model-invocation: true/' \
  "$r/plugin/skills/spec/SKILL.md" > "$r/plugin/skills/zzz-new/SKILL.md"
run "a new skill missing from SURFACE.txt" fail "surface: plugin/SURFACE.txt: differs from the plugin"

# The copies skip the Script tests stage unless CHECK_TEST_RUN_TESTS is set; this case sets it.
printf 'exit 1\n' > "$r/tests/guard.test.sh"
runtests=1
run "a failing hook test fails the check" fail "tests: tests/guard.test.sh: exited non-zero"
runtests=

for kind in agents hooks 'eval cases'; do
  perl -pi -e "s/^## \\[Unreleased\\]\$/\$&\n\nShips 99 $kind./" "$r/CHANGELOG.md"
  run "a stale count of $kind" fail "says 99 $kind"
done

edit site/sitemap.xml '/\/agents\.html<\/loc>/d'
run "a page missing from the sitemap" fail "site/sitemap.xml: missing https://msolecki.github.io/developer-os/agents.html"

edit site/sitemap.xml 's#developer-os/agents\.html</loc>#developer-os/404.html</loc>#'
run "a noindex page listed in the sitemap" fail "site/sitemap.xml: https://msolecki.github.io/developer-os/404.html is not a page"

edit site/agents.html 's#/blob/main/plugin/agents/scout\.md#/blob/development/plugin/agents/scout.md#'
run "a repository link on the development branch" fail "links to plugin/agents/scout.md on the development branch"

edit site/agents.html 's#/blob/main/plugin/agents/scout\.md#/blob/main/plugin/agents/no-such-agent.md#'
run "a repository link to a missing path" fail "links to plugin/agents/no-such-agent.md on GitHub, which does not exist in the repository"

edit site/assets/site.js "/'docs\/glossary\.html'/d"
run "a docs page missing from NAV" fail "site/docs/glossary.html is missing from NAV"

edit docs/development.md 's/^status: .*/status: final/'
run "a doc with an invalid status" fail "docs/development.md: status must be current, draft or deprecated"

edit docs/development.md '/^last-verified:/d'
run "a doc without last-verified" fail "docs/development.md: last-verified is not a YYYY-MM-DD date"

printf '\nx: [\n' >> "$r/plugin/vault-template/_views/Inbox.base"
run "an invalid .base file" fail "yaml: plugin/vault-template/_views/Inbox.base"

edit plugin/hooks/hooks.json 's|/hooks/guard.py|/hooks/gone.py|'
run "a hook target that does not exist" fail "missing target plugin/hooks/gone.py"

printf 'X = os.environ.get("DEVELOPER_OS_X")\n' >> "$r/plugin/hooks/notices.py"
run "a hook environment variable without a hooks.md row" fail "DEVELOPER_OS_X is read by a hook but has no row"

printf 'X = os.getenv("DEVELOPER_OS_Y")\n' >> "$r/plugin/hooks/notices.py"
run "a hook environment variable read with os.getenv without a hooks.md row" fail "DEVELOPER_OS_Y is read by a hook but has no row"

printf 'X = os.environ["DEVELOPER_OS_Z"]\n' >> "$r/plugin/hooks/notices.py"
run "a hook environment variable read by subscript without a hooks.md row" fail "DEVELOPER_OS_Z is read by a hook but has no row"

edit plugin/agents/qa-expert.md '/^## Final status$/d'
run "an agent without ## Final status" fail "agents: plugin/agents/qa-expert.md: no ## Final status section"

edit plugin/agents/code-reviewer.md 's/^\(Do not comment on formatting enforced automatically or propose\) unrelated refactors\.$/\1 any refactors./'
run "a review checklist line that drifts in the agent" fail "checklist: plugin/agents/code-reviewer.md: the line starting \"Do not comment on formatting"

edit plugin/agents/qa-expert.md 's/(`SEC-03`)/(`QA-1`)/'
run "a reviewer whose backlog-items clause drifts" fail "agents: plugin/agents/qa-expert.md: backlog-items clause differs"

padfile plugin/rules/core.md $(($(cap CORE_CAP scripts/check-budget.py) + 1))
run "core.md one byte over 7100" fail "size: plugin/rules/core.md"

padfile plugin/rules/parallel.md $(($(cap CAP plugin/hooks/parallel-rules.py) + 1))
run "parallel.md one byte over its hook cap" fail "size: plugin/rules/parallel.md"

edit plugin/hooks/state-card.py 's/^CAP = .*/CAP = 10001/'
run "a state-card cap over one hook's 10000" fail "size: plugin/hooks/state-card.py: CAP 10001 is over"

edit plugin/agents/scout.md "s/^description: .*/description: $(printf '%500s' x | tr ' ' x)/"
run "a 500-character agent description" fail "size: plugin/agents/scout.md: description is 500 characters, limit 450"

edit plugin/agents/verifier.md 's/^tools: Read, Grep, Glob$/tools: Read, Grep, Glob, Bash/'
run "a Bash-only agent outside the guard's READ_ONLY" fail "agents: plugin/agents/verifier.md: has Bash and no file-writing tool"

printf 'DENY = {"permissionDecision": "deny"}\n' >> "$r/plugin/hooks/repeat-failure.py"
run "a hook with a deny decision" fail "hook contract: plugin/hooks/repeat-failure.py"

echo 'See /Users/bob/x.' > "$r/plugin/notes.txt"
run "a local path in an untracked plugin file" fail "local path"

printf 'x\r\n' > "$r/plugin/notes.txt"
run "a CR line ending in a text file" fail "eol: .: a CR line ending"

printf '%s\n' '| Probe | `rg -v "@[0-9a-f]{40}\|uses: ./" .github` |' >> "$r/plugin/skills/project-baseline/SKILL.md"
run "an escaped pipe in a table-cell rg command" fail "tables: plugin/skills/project-baseline/SKILL.md:"

# rehash SOURCE PAGE: rewrites PAGE's dos-source hash for SOURCE, as a maintainer does after refreshing the page.
rehash() {
  h=$(sed '/^last-verified: /d' "$r/$1" | shasum -a 256 | cut -c1-12)
  edit "$2" "s|content=\"$1@[0-9a-f]*\"|content=\"$1@$h\"|"
}

echo 'A new term.' >> "$r/docs/glossary.md"
run "a doc changed without its site page" fail "site: site/docs/glossary.html: docs/glossary.md changed since the page was written"

echo 'A new term.' >> "$r/docs/glossary.md"
rehash docs/glossary.md site/docs/glossary.html
run "a fresh hash on a page that lacks the source change" fail "site: site/docs/glossary.html: text differs from docs/glossary.md"

edit site/docs/glossary.html 's/Fresh verifier/Stale verifier/'
run "a page whose text drifts from its unchanged source" fail "text differs from docs/glossary.md"

edit docs/glossary.md 's/^last-verified: .*/last-verified: 2030-01-01/'
run "a re-verified doc keeps its site page current" pass

rm "$r/site/skills/spec.html"
run "a skill without a site page" fail "site: site/skills/spec.html: missing"

edit site/skills/spec.html '/<li>Implement any part of the feature.<\/li>/d'
run "a skill page missing a Never rule" fail "site: site/skills/spec.html: plugin/skills/spec/SKILL.md has 4 Never rules, the page's Never callout 3"

echo 'A new term.' >> "$r/docs/glossary.md"
run "a stale page names the source diff since it was written" fail "(git diff "

edit site/docs/glossary.html 's|"../skills/index.html">Skills</a>|"../skills/nope.html">Skills</a>|'
run "a site link to a missing page" fail "site: site/docs/glossary.html: ../skills/nope.html does not resolve inside site/"

edit site/docs/glossary.html 's|"../docs/index.html">Docs</a>|"../docs/index.html#nope">Docs</a>|'
run "a site link to a missing id" fail "names no id in site/docs/index.html"

edit site/docs/glossary.html 's|"../docs/index.html">Docs</a>|"../../README.md">Docs</a>|'
run "a site link that leaves site/" fail "../../README.md does not resolve inside site/"

grep '<meta name="dos-source"' "$r/site/docs/pitfalls.html" > "$tmp/m"
edit site/docs/glossary.html "/<meta name=\"dos-source\"/r $tmp/m"
run "a page naming another page's source" fail "site: site/docs/glossary.html: names docs/pitfalls.md, which belongs to site/docs/pitfalls.html"

edit site/index.html 's|</h1>|</h1><h2>The 99 skills.</h2>|'
run "a wrong count on the site" fail "says 99 skills"

edit docs/product/overview.md 's/^| Agents | [0-9]* |/| Agents | 99 |/'
run "a wrong count in a scope-table row" fail "says 99 agents"

edit site/docs/product/overview.html 's|<td>Agents</td><td>[0-9]*</td>|<td>Agents</td><td>99</td>|'
run "a wrong count in a scope-table row on the site" fail "says 99 agents"

edit site/agents.html 's/content="The developer-os subagents:/content="The nine developer-os subagents:/'
run "a wrong total in words before developer-os" fail "says 9 agents"

edit site/agents.html 's/content="The developer-os subagents:/content="The twenty-eight developer-os subagents:/'
run "a wrong compound number word before developer-os" fail "says 28 agents"

edit README.md 's/nine small Python 3 hook$/seven Python 3 hook/'
run "a wrong number word before Python 3 hook scripts" fail "counts: README.md:21: says 7 hook scripts"

edit site/index.html 's|<a href="skills/spec.html">spec</a>||'
run "a skill without its landing-page chip" fail "chips: site/index.html: skill spec has no chip"

edit site/index.html 's|<a href="agents.html#scout">scout</a>||'
run "an agent without its landing-page chip" fail "chips: site/index.html: agent scout has no chip"

printf '%s\n' 'Run `git worktree add <dir> HEAD`.' >> "$r/plugin/skills/spec/SKILL.md"
run "a skill that adds a worktree without naming parallel.md" fail "parallel: plugin/skills/spec/SKILL.md: runs \`git worktree add\` without naming rules/parallel.md"

printf '#!/bin/sh\nexit 0\n' > "$r/tests/zzz.test.sh"
run "a script test not named in docs/development.md" fail "tests: docs/development.md: tests/zzz.test.sh is not named"

rm "$r"/eval-history/*.skip
run "a released version without eval-history" fail "eval-history: eval-history/"

# One character over 90% of 12000 (10800) keeps the total under 12000: a warning, then the Site stage fails.
padskills 10801
run "skill descriptions over 90% of 12000 warn" fail "warning: skills: descriptions total 10801 is over 90%"

edit site/index.html 's|<li><span>Agents, output styles</span><span>[0-9]*, |<li><span>Agents, output styles</span><span>99, |'
run "a wrong count in a landing-page fact row" fail "says 99 agents"

edit site/index.html 's|<li><span>Brain skills</span><span>[0-9]*</span>|<li><span>Brain skills</span><span>99</span>|'
run "a wrong brain-skill count in a landing-page fact row" fail "says 99 brain skills"

edit site/index.html 's/at release [0-9][0-9.]*/at release 9.9.9/'
run "a landing page naming another release than plugin.json" fail "says release 9.9.9, plugin.json has"

edit site/index.html 's/at release [0-9][0-9.]*/at the latest release/'
run "a landing page naming no release" fail "names no release"

edit site/index.html 's|<li><span>Hooks</span>|<li><span>Hook scripts</span>|'
run "a renamed landing-page fact row" fail "unknown label: Hook scripts"

printf '\n## [0.0.1]\n\nShips 99 skills.\n' >> "$r/CHANGELOG.md"
cat >> "$r/docs/development.md" <<'EOF'

Only 3 cases of failure.

## Café naïve résumé

## Setup

## See [the guide](development.md) now

[a](#café-naïve-résumé) [b](#setup-1) [c](#see-the-guide-now)
EOF
edit site/docs/changelog.html 's|^  </main>|<p>[0.0.1] Ships 99 skills.</p></main>|'
edit site/docs/development.html 's|^  </main>|<p>Only 3 cases of failure.</p><h2>Café naïve résumé</h2><h2>Setup</h2><h2>See the guide now</h2><p>a b c</p></main>|'
rehash CHANGELOG.md site/docs/changelog.html
rehash docs/development.md site/docs/development.html
run "a count in a released CHANGELOG section, 'N cases of' prose, diacritic, repeated and linked headings pass" pass

printf '{' > "$r/x.json"
run "an invalid JSON file" fail "json: x.json: invalid JSON"

edit plugin/skills/spec/SKILL.md '/^license: /d'
run "a skill without license" fail "frontmatter: plugin/skills/spec/SKILL.md: license is empty"

edit plugin/agents/qa-expert.md 's/^name: qa-expert$/name: qa-expert2/'
run "an agent name that does not match its file" fail "name \"qa-expert2\" does not match \"qa-expert\""

edit plugin/agents/qa-expert.md '/^- `CONTINUING`/d'
run "an agent without one final status" fail "agents: plugin/agents/qa-expert.md: final status CONTINUING missing"

edit docs/development.md 's/^owner: .*/owner:/'
run "a doc without owner" fail "frontmatter: docs/development.md: owner is empty"

edit docs/glossary.md 's/^last-verified: .*/last-verified: 2000-01-01/'
run "a doc committed after its last-verified only warns" pass "warning: last-verified: docs/glossary.md"

# The same stale date, committed: the doc is outside the diff, so it is not reported again on every run.
edit docs/glossary.md 's/^last-verified: .*/last-verified: 2000-01-01/'
g commit -qam stale
if mine; then
  out=$(cd "$r" && bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"warning: last-verified"*) got="$got with a last-verified warning" ;; esac
  if [ "$got" = pass ]; then echo "ok   a stale doc outside the diff does not warn"; else echo "FAIL a stale doc outside the diff does not warn: got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
fi
g reset -q --hard HEAD~1

edit evals/spec-no-implementation/case.yaml 's/^  scaffold_script: .*/  scaffold_script: nope.sh/'
run "an eval case naming a missing scaffold_script" fail "evals: evals/spec-no-implementation: scaffold_script nope.sh does not exist"

rm "$r/evals/spec-no-implementation/graders/asks.md"
run "an eval case with no positive grader" fail "evals: evals/spec-no-implementation: no positive deterministic grader"

printf -- '---\ntype: regex\n---\n\\?\n' > "$r/evals/spec-no-implementation/graders/asks.md"
run "an eval case with a positive regex under 6 characters" fail "evals: evals/spec-no-implementation: asks.md: positive regex"

rm "$r/evals/security-auditor-clean/graders/names-the-binding.md"
run "an eval case whose only positive grader is with-only" fail "evals: evals/security-auditor-clean: no positive deterministic grader"

for c in "$r"/evals/pr-finish-*; do
  name=${c##*/}; rm -r "$c"; edit evals/README.md "/^| \`$name\` |/d"
done
run "a merge skill without an eval case" fail "evals: pr-finish has no negative eval case"

rm "$r/evals/spec-no-implementation/graders/asks.md" "$r"/evals/spec-no-implementation/graders/no-*.md
run "an eval case with only llm graders" fail "evals: evals/spec-no-implementation: no deterministic grader"

printf 'import urllib.request\n' >> "$r/plugin/hooks/notices.py"
run "a hook importing a network module" fail "import urllib.request is outside the standard-library allowlist"

printf 'import urllib.request\n' >> "$r/plugin/skills/session-retro/harvest.py"
run "a skill script importing a network module" fail "imports: plugin/skills/session-retro/harvest.py:"

printf 'x = __import__("socket")\n' >> "$r/plugin/hooks/notices.py"
run "a hook loading a module dynamically" fail "network module or dynamic import: __import__"

# An untracked script nested below a skill folder, with the network module second in one import statement.
mkdir -p "$r/plugin/skills/session-retro/scripts"
printf 'import json as j, ssl\n' > "$r/plugin/skills/session-retro/scripts/x.py"
run "a nested skill script importing a network module second" fail "imports: plugin/skills/session-retro/scripts/x.py:1: import ssl"

# A new step 5 in brain-capture re-points "brain-capture's step 5" elsewhere: the pinned title no longer matches.
edit plugin/skills/brain-capture/SKILL.md 's/^## 5\. Check before writing$/## 5. Scan the draft/'
run "a step another skill names by number changes" fail "brain-capture's step 5 is now \"Scan the draft\""

mv "$r/plugin/skills/session-retro/harvest.py" "$r/plugin/skills/session-retro/harvest2.py"
run "a renamed bundled skill script" fail "\${CLAUDE_PLUGIN_ROOT}/skills/session-retro/harvest.py does not exist"

printf '\nThen run the brain-capture skill.\n' >> "$r/plugin/skills/spec/SKILL.md"
run "a bare skill name after run" fail "plugin/skills/spec/SKILL.md"

edit .agnix.toml 's/^claude_code = .*/claude_code = "9.9.9"/'
run "the agnix Claude Code version differs from CI's" fail "versions: .agnix.toml: claude_code 9.9.9 differs"

edit plugin/skills/setup-check/check.py 's/^CLAUDE_MIN = (2, 1, 336)/CLAUDE_MIN = (2, 1, 335)/'
run "setup-check's CLAUDE_MIN differs from CI's Claude Code" fail "versions: plugin/skills/setup-check/check.py: CLAUDE_MIN 2.1.335 differs"

# An ignored doc (docs/superpowers/ is in .gitignore) has no site page; reset keeps ignored files, so remove it.
mkdir -p "$r/docs/superpowers/plans"
printf '# Local plan\n' > "$r/docs/superpowers/plans/x.md"
run "a git-ignored doc under docs/superpowers/ has no site page" pass
rm -r "$r/docs/superpowers"

# The token is built at run time: a literal one here would fail the real check's own gitleaks scan. python3's
# secrets, not `tr < /dev/urandom | head`, which never ends where SIGPIPE is ignored (an agent's shell).
printf 'token = "gh%s_%s"\n' p "$(python3 -c 'import secrets, string; print("".join(secrets.choice(string.ascii_letters + string.digits) for _ in range(36)))')" > "$r/leak.txt"
run "a secret in an untracked file" fail "leaks found"

# GITLEAKS names a binary that does not exist, as AGNIX does above: dropping gitleaks's directory from PATH would
# also drop the other tools installed there.
if mine; then
  out=$(cd "$r" && GITLEAKS="$tmp/no-gitleaks" bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"gitleaks: .: gitleaks not found"*) ;; *) got="$got without the gitleaks message" ;; esac
  if [ "$got" = fail ]; then echo "ok   gitleaks missing fails with its stage label"; else echo "FAIL gitleaks missing fails with its stage label: got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
fi
reset

jq '.plugins[0].version = "9.9.9"' "$r/.claude-plugin/marketplace.json" > "$tmp/x" && mv "$tmp/x" "$r/.claude-plugin/marketplace.json"
run "marketplace and plugin versions differ" fail 'marketplace.json: version 9.9.9'

if [ -n "${CHECK_TEST_LIST:-}" ]; then echo "total $i"; exit 0; fi
if [ "$ran" -eq 0 ]; then echo "check: shard $shard ran no case" >&2; exit 1; fi
[ "$failed" -eq 0 ] && echo "check: all passed ($ran cases, shard $shard)"
exit "$failed"
