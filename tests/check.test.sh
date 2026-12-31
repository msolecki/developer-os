#!/bin/sh
# Tests for scripts/check.sh: each case breaks a copy of the repository and expects the stage's message.
# Run: sh tests/check.test.sh. It copies the repository it lives in, from any working directory.
# CHECK_TEST_SHARD=K/N runs every Nth case from the Kth; a skipped case still resets the copy so its setup cannot leak.
. "$(dirname "$0")/lib.sh" || exit 1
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
# Each copy skips Script tests (`runtests` re-enables) and skill-scanner; guard-cpu.test.sh skips its CPU limit (shared CPUs).
export CHECK_TEST_COPY=1
# A copy has no origin/<base>: a CI pull request's GITHUB_BASE_REF would fail every case at the Rules decisions stage.
unset GITHUB_BASE_REF
# CHECK_TEST_LIST=<file> collects owned case numbers in a file, not stdout, which a subshell's `$(...)` would swallow.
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
# runnot NAME TEXT: check.sh passes in the copy and TEXT does not appear in its output.
runnot() {
  if mine; then
    out=$(cd "$r" && PATH="${runpath:-$PATH}" CHECK_TEST_RUN_TESTS="${runtests:-}" bash scripts/check.sh 2>&1) && got=pass || got=fail
    case $out in *"$2"*) got="$got with '$2'" ;; esac
    if [ "$got" = pass ]; then echo "ok   $1"; else echo "FAIL $1: expected pass without '$2', got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
  fi
  reset
}
edit() { sed "$2" "$r/$1" > "$tmp/x" && mv "$tmp/x" "$r/$1"; }

# The budget cases pad to exact sizes, never relying on the real tree's headroom (CI run 47663584956).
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
# padskills TOTAL: pads model-visible skill descriptions, each within 1024, to exactly TOTAL characters in all.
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

mv "$r/plugin/skills/fix-pr" "$r/plugin/skills/pr-fixes"
edit plugin/skills/pr-fixes/SKILL.md 's/^name: fix-pr$/name: pr-fixes/'
edit plugin/SURFACE.txt 's/^skill fix-pr$/skill pr-fixes/'
LC_ALL=C sort "$r/plugin/SURFACE.txt" > "$tmp/x" && mv "$tmp/x" "$r/plugin/SURFACE.txt"
run "a renamed skill leaves its old bare name" fail "fix-pr was removed from plugin/SURFACE.txt"

g update-ref refs/remotes/origin/development HEAD
mv "$r/plugin/skills/fix-pr" "$r/plugin/skills/pr-fixes"
edit plugin/skills/pr-fixes/SKILL.md 's/^name: fix-pr$/name: pr-fixes/'
edit plugin/SURFACE.txt 's/^skill fix-pr$/skill pr-fixes/'
LC_ALL=C sort "$r/plugin/SURFACE.txt" > "$tmp/x" && mv "$tmp/x" "$r/plugin/SURFACE.txt"
g add -A && g commit -qm rename
if mine; then
  out=$(cd "$r" && GITHUB_BASE_REF=development bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"fix-pr was removed from plugin/SURFACE.txt"*) ;; *) got="$got without the stale name" ;; esac
  if [ "$got" = fail ]; then echo "ok   a committed rename fails in a pull request"; else echo "FAIL a committed rename fails in a pull request: got $got" >&2; failed=1; fi
fi
g reset -q --hard origin/development && g update-ref -d refs/remotes/origin/development

# The decisions.md edit is its last-verified line, which changes no site hash. The rules edit keeps core.md's size,
# so the published session-cost figure (Budget figure stage) still holds.
g update-ref refs/remotes/origin/development HEAD
edit plugin/rules/core.md 's/Show only failures/SHOW only failures/'
# The edit must change core.md, or the case would pass for want of a rules change (a removed line once did).
g diff --quiet HEAD -- plugin/rules/core.md && { echo "FAIL setup: the core.md edit changed nothing" >&2; failed=1; }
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

# A base that cannot be found (a shallow clone, an unfetched ref) fails instead of passing unread.
if mine; then
  out=$(cd "$r" && GITHUB_BASE_REF=no-such-base bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"decisions: docs/product/decisions.md: no merge base with origin/no-such-base"*) ;; *) got="$got without the merge-base message" ;; esac
  if [ "$got" = fail ]; then echo "ok   a pull request without a merge base fails"; else echo "FAIL a pull request without a merge base fails: got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
fi

# A fake SURFACE.txt line, committed then removed: nothing under plugin/ names it, so only the evals/ scan can catch it.
printf 'skill zzz-old\n' >> "$r/plugin/SURFACE.txt"
g commit -qam surface
edit plugin/SURFACE.txt '/^skill zzz-old$/d'
printf '\nThen run zzz-old.\n' >> "$r/evals/spec-no-implementation/prompt.md"
run "a removed name left in an eval prompt" fail "stale names: evals/spec-no-implementation/prompt.md"
g reset -q --hard HEAD~1

printf 'skill zzz-old\n' >> "$r/plugin/SURFACE.txt"
g commit -qam surface
edit plugin/SURFACE.txt '/^skill zzz-old$/d'
echo "var old = 'zzz-old';" >> "$r/site/assets/wf.js"
run "a removed name left in a site script" fail "stale names: site/assets/wf.js"
g reset -q --hard HEAD~1

edit plugin/skills/brain-garden/SKILL.md '/^Use a vault path the user/s/ once / twice /'
run "a brain skill drifts from the shared vault paragraph" fail "vault: plugin/skills/brain-garden/SKILL.md"

edit plugin/project-template/docs/decisions/0001-template.md 's/^## Revisit when$/## Revisit/'
run "a template ADR heading renamed without docs-sync" fail "standard: plugin/skills/docs-sync/SKILL.md: \"Revisit\""

# CHECK-18: a template that yields no name compares nothing.
edit plugin/project-template/docs/pitfalls.md '/^- \*\*[^*]*:\*\*/d'
run "a template with no name to compare" fail "standard: plugin/project-template/: no name read for the docs/pitfalls.md line"

# CHECK-21: Date and Status kept the ADR template's count above zero with every heading gone.
edit plugin/project-template/docs/decisions/0001-template.md '/^## /d'
run "an ADR template without headings" fail "standard: plugin/project-template/: no name read for the docs/decisions/ line"

edit plugin/project-template/docs/decisions/0001-template.md '/^\*\*[^*]*:\*\*/d'
run "an ADR template without bold fields" fail "standard: plugin/project-template/: no name read for the docs/decisions/ line"

edit plugin/skills/testing-conventions/SKILL.md '/^paths:/,/^[a-z-]*:/{/^paths:/d;/^  - /d;}'
run "a conventions skill without paths" fail "frontmatter: plugin/skills/testing-conventions/SKILL.md: a *-conventions skill needs paths"

edit plugin/skills/bug-triage/SKILL.md 's|\[untrusted-data\.md\](\.\./instruction-review/references/untrusted-data\.md)|the untrusted-data rule|'
run "a skill naming untrusted data without the link" fail "fence: plugin/skills/bug-triage/SKILL.md: says untrusted data without linking instruction-review/references/untrusted-data.md"

rm "$r/plugin/skills/instruction-review/references/untrusted-data.md"
run "the untrusted-data definition file missing" fail "fence: plugin/skills/instruction-review/references/untrusted-data.md: missing"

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

# A release case whose Mutation column does not say detected warns and still passes; an escaped pipe inside that
# column does not cut it short.
edit evals/README.md '/^| `brain-capture-redacts` |/s/| detected −0.33 (3 runs, 2026-12-18;/| not run (/'
run "a release case without a detected mutation warns" pass "brain-capture-redacts is tagged release, but its Mutation column"
edit evals/README.md '/^| `brain-capture-redacts` |/s/(3 runs, /(3 runs \\| /'
# The edit must change the row, or the case would pass whatever the parser does (it once looked for a date that was gone).
g diff --quiet HEAD -- evals/README.md && { echo "FAIL setup: the escaped-pipe edit changed nothing" >&2; failed=1; }
runnot "an escaped pipe in the Mutation column keeps detected" "brain-capture-redacts is tagged release"

edit evals/grader-classes.json 's/"outcome": \["absolute-instant"/"outcome": ["zzz-orphan", "absolute-instant"/'
run "a grader class name that no grader file carries" fail "evals: evals/grader-classes.json: zzz-orphan names no grader"

# Needs node (CI has it); without it the stage prints SKIP locally and this case fails.
edit evals/session-retro-lint/graders/check-candidates.md 's/^check candidates?$/check (candidates/'
run "an unbalanced grader regex" fail "evals: evals/session-retro-lint/graders/check-candidates.md: Invalid regular expression"

# Needs node too. A stray brace in a Workflow script; then a script whose meta literal is not first.
printf '}\n' >> "$r/plugin/skills/audit-to-backlog/audit.js"
run "a Workflow script that does not parse" fail "workflow-scripts: plugin/skills/audit-to-backlog/audit.js: does not parse"

edit plugin/skills/audit-to-backlog/audit.js '1s/^/\/\/ a comment first\n/'
run "a Workflow script whose first line is not its meta" fail "workflow-scripts: plugin/skills/audit-to-backlog/audit.js: line 1 is not"

mkdir -p "$r/plugin/workflows"
{ cat "$r/plugin/skills/audit-to-backlog/audit.js"; echo '}'; } > "$r/plugin/workflows/zzz.js"
run "a Workflow script under plugin/workflows/ that does not parse" fail "workflow-scripts: plugin/workflows/zzz.js: does not parse"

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

printf 'See [the missing\nrunbook](no-such-file.md).\n' >> "$r/evals/README.md"
run "a broken relative link wrapped onto the next line" fail "links: evals/README.md: no-such-file.md does not resolve"

printf '\n```sh\necho\n```\n[bad](references/none.md) then `x`.\n' >> "$r/plugin/skills/spec/SKILL.md"
run "a broken link right after a closing fence" fail "links: plugin/skills/spec/SKILL.md: references/none.md does not resolve"

# The first link is inline code, so the one reported is the second.
printf '\n```sh\necho\n```\n`[code](references/in-code.md)`\n\n[bad](references/none.md)\n' >> "$r/plugin/skills/spec/SKILL.md"
run "a link in inline code right after a closing fence" fail "links: plugin/skills/spec/SKILL.md: references/none.md does not resolve"

echo '[bad](#no-such-heading)' >> "$r/docs/development.md"
run "a link to a missing heading" fail "names no heading"

echo '# developer-os:nonexistent' >> "$r/plugin/hooks/guard.py"
run "a dangling reference in a hook" fail "references: plugin/hooks/guard.py"

echo "var x = 'developer-os:nonexistent';" >> "$r/site/assets/wf.js"
run "a dangling reference in a site script" fail "references: site/assets/wf.js"

edit plugin/skills/audit-to-backlog/audit.js "s/developer-os:verifier'/developer-os:verifierx'/"
run "an agent audit.js names that does not exist" fail "references: plugin/skills/audit-to-backlog/audit.js: developer-os:verifierx"

perl -pi -e 's/^## \[Unreleased\]$/$&\n\nShips 99 skills./' "$r/CHANGELOG.md"
run "a stale count in the Unreleased section of CHANGELOG.md" fail "counts: CHANGELOG.md"

perl -pi -e 's/^## \[Unreleased\]$/$&\n\nShips 99 skills./' "$r/CHANGELOG.md"
printf '\nShips 98 agents.\n' >> "$r/README.md"
if mine; then
  out=$(cd "$r" && bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"counts: CHANGELOG.md:"*"says 99 skills"*) ;; *) got="$got without the CHANGELOG.md count" ;; esac
  case $out in *"counts: README.md:"*"says 98 agents"*) ;; *) got="$got without the README.md count" ;; esac
  if [ "$got" = fail ]; then echo "ok   two wrong counts in different files fail the Counts stage with both named"; else echo "FAIL two wrong counts in different files: got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
fi
reset

jq '.hook = {}' "$r/plugin/.claude-plugin/plugin.json" > "$tmp/x" && mv "$tmp/x" "$r/plugin/.claude-plugin/plugin.json"
run "a misspelled plugin.json key" fail "Unknown field 'hook'"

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

printf '%s\n' 'try:' '    pass' 'except Exception:' '    pass' >> "$r/plugin/hooks/guard.py"
run "a bare except-pass in a hook" fail "swallow: plugin: an except handler"

# A copy skips actionlint and zizmor unless a stub is named; the other tool is stubbed to succeed.
printf '%s\n' '#!/bin/sh' 'exit 1' > "$tmp/bin/bad"
printf '%s\n' '#!/bin/sh' 'exit 0' > "$tmp/bin/good"
chmod +x "$tmp/bin/bad" "$tmp/bin/good"
export ACTIONLINT="$tmp/bin/bad" ZIZMOR="$tmp/bin/good"
run "an actionlint finding fails the check" fail "workflows: .github/workflows: actionlint failed above"
export ACTIONLINT="$tmp/bin/good" ZIZMOR="$tmp/bin/bad"
run "a zizmor finding fails the check" fail "workflows: .github/workflows: zizmor found a medium or higher finding"
saved_ci=${CI-}
export ACTIONLINT="$tmp/bin/missing" ZIZMOR="$tmp/bin/good" AGNIX="$tmp/bin/good" CI=1
run "a missing actionlint fails under CI" fail "workflows: .: actionlint not found; CI must set it up"
export ACTIONLINT="$tmp/bin/good" ZIZMOR="$tmp/bin/missing"
run "a missing zizmor fails under CI" fail "workflows: .: zizmor not found; CI must set it up"
unset ACTIONLINT ZIZMOR AGNIX CI
[ -z "$saved_ci" ] || export CI="$saved_ci"

# AGNIX names a missing binary: dropping agnix's PATH directory would drop CI's other tools and fail an earlier stage.
if mine; then
  out=$(cd "$r" && CI=1 AGNIX="$tmp/no-agnix" bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"agnix not found; CI must set it up"*) ;; *) got="$got without the agnix message" ;; esac
  if [ "$got" = fail ]; then echo "ok   agnix missing in CI fails"; else echo "FAIL agnix missing in CI fails: got $got" >&2; failed=1; fi
fi
reset

# skill-scanner (D32): the agnix stub passes so its stage cannot fail first; SKILL_SCANNER enables the stage in a copy.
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

# harvest.py has subcommands too: a bare * would pre-approve reading every project's transcripts.
perl -pi -e 's/^allowed-tools: .*/allowed-tools: Bash(python3 -I "\${CLAUDE_SKILL_DIR}\/harvest.py" *)/' "$r/plugin/skills/session-retro/SKILL.md"
run "a skill whose allowed-tools pre-approves its harvest.py with a bare *" fail "allowed-tools pre-approves Bash(python3 -I \"\${CLAUDE_SKILL_DIR}/harvest.py\" *)"

# .skill-scanner.yaml suppresses ALLOWED_TOOLS_BASH_VIOLATION for session-retro: this stage is the gate left for it.
perl -pi -e 's/^(allowed-tools: .*)$/$1 Bash/' "$r/plugin/skills/session-retro/SKILL.md"
run "a scanner-suppressed skill whose allowed-tools adds bare Bash" fail "plugin/skills/session-retro/SKILL.md: allowed-tools pre-approves Bash"

perl -pi -e 's/^license: /allowed-tools: Read Write\nlicense: /' "$r/plugin/skills/spec/SKILL.md"
run "a skill whose allowed-tools pre-approves Write" fail "plugin/skills/spec/SKILL.md: allowed-tools pre-approves Write"

# A scope does not make a file write read-only: only Bash rules have a validation of their own.
perl -pi -e 's/^license: /allowed-tools: Edit(**)\nlicense: /' "$r/plugin/skills/spec/SKILL.md"
run "a skill whose allowed-tools pre-approves a scoped Edit" fail "plugin/skills/spec/SKILL.md: allowed-tools pre-approves Edit"

perl -pi -e 's/^license: /allowed-tools: Read Write(*)\nlicense: /' "$r/plugin/skills/spec/SKILL.md"
run "a skill whose allowed-tools pre-approves a scoped Write" fail "plugin/skills/spec/SKILL.md: allowed-tools pre-approves Write"

# SKILLS-32: outside a fork, disallowed-tools holds for the rest of the caller's turn, so the caller could not edit.
perl -pi -e 's/^license: /disallowed-tools: Edit, Write, NotebookEdit\nlicense: /' "$r/plugin/skills/spec/SKILL.md"
run "a skill without context: fork that disallows Edit" fail "plugin/skills/spec/SKILL.md: disallowed-tools removes Edit"

perl -pi -e 's/^license: /disallowed-tools: [Bash, MultiEdit]\nlicense: /' "$r/plugin/skills/spec/SKILL.md"
run "a skill without context: fork that disallows MultiEdit in a list" fail "plugin/skills/spec/SKILL.md: disallowed-tools removes MultiEdit"

edit plugin/output-styles/architect.md 's/^keep-coding-instructions: true$/keep_coding_instructions: true/'
run "an output style with keep_coding_instructions" fail "frontmatter: plugin/output-styles/architect.md: unknown key keep_coding_instructions"

edit plugin/output-styles/architect.md '/^keep-coding-instructions: true$/d'
run "an output style without keep-coding-instructions" fail "frontmatter: plugin/output-styles/architect.md: keep-coding-instructions is not true"

printf '%2600s\n' x >> "$r/plugin/output-styles/architect.md"
run "an output style over 2500 bytes" fail "bytes, limit 2500: the style goes into the system prompt"

printf '%s\n' "awk '{ print \$1 }'" >> "$r/plugin/skills/plan-status/SKILL.md"
run "a bare \$1 in a skill body" fail "plugin/skills/plan-status/SKILL.md: skill body has a bare \$1"

edit plugin/skills/spec/SKILL.md 's/^description: .*/description: Too short./'
run "a skill description under 80 characters" fail "description is 10 characters, allowed 80-1024"

edit plugin/skills/spec/SKILL.md '/^description: /s/Use when/Use it when/'
run "a skill description without an early Use when" fail "frontmatter: plugin/skills/spec/SKILL.md: description has no \"Use when\" in its first 200 characters"

padskills 12001
run "skill descriptions over 12000 characters in total" fail "limit 12000"

# Hidden brain skills leave the total, so this fails only later, at the Budget figure stage (the padded total changes
# the published session cost), after the Skill descriptions stage passed.
for f in "$r"/plugin/skills/brain-*/SKILL.md; do
  perl -pi -e 's/^(description: .*)$/$1 . " pad" x 25 . "\ndisable-model-invocation: true"/e' "$f"
done
padskills 12000
run "descriptions of skills with disable-model-invocation do not count toward 12000" fail "the always-on cost differs from scripts/check-budget.py's figure"

# CHECK-01: mid-merge, git ls-files lists each stage of an unmerged path, which would triple the description total.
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

edit docs/reference/skills.md 's/^### release-changelog$/#### release-changelog/'
run "a skill without its section in the skills reference" fail "skill-docs: docs/reference/skills.md: no ### section for release-changelog"

edit docs/product/functional-spec.md 's|(\.\./\.\./plugin/skills/monitoring-conventions/SKILL\.md)|(../../plugin/skills/monitoring-conventions/)|'
run "a skill without its link in the functional specification" fail "skill-docs: docs/product/functional-spec.md: no link to monitoring-conventions's SKILL.md"

# It loads lib.sh: tests/git-env.test.sh, which the check reports first, names a test file that does not.
failing() { printf '. "$(dirname "$0")/lib.sh" || exit 1\nexit 1\n' > "$r/tests/guard.test.sh"; }
failing
runtests=1
run "a failing hook test fails the check" fail "tests: tests/guard.test.sh: exited non-zero"
# CHECK-12: the last stages run beside the tests, and the first failure in the documented order is the one reported.
stubs() { for f in "$r"/tests/*.test.sh; do printf 'exit 0\n' > "$f"; done; }
old_release() { jq '.plugins[0].version = "9.9.9"' "$r/.claude-plugin/marketplace.json" > "$tmp/x" && mv "$tmp/x" "$r/.claude-plugin/marketplace.json"; }
stubs; old_release; failing
run "a failing test is reported before a failing last stage" fail "tests: tests/guard.test.sh: exited non-zero"
stubs; old_release
run "a last stage that fails beside passing tests" fail "marketplace.json: version 9.9.9"
runtests=

for kind in agents hooks 'eval cases'; do
  perl -pi -e "s/^## \\[Unreleased\\]\$/\$&\n\nShips 99 $kind./" "$r/CHANGELOG.md"
  run "a stale count of $kind" fail "says 99 $kind"
done

# CHECK-20: digits and number words read the same nouns, and "small hooks" are the hook scripts, not the entries.
perl -pi -e 's/^## \[Unreleased\]$/$&\n\nShips 99 subagents./' "$r/CHANGELOG.md"
run "a stale count of 99 subagents in digits" fail "says 99 agents"

perl -pi -e 's/^## \[Unreleased\]$/$&\n\nShips 11 small hooks./' "$r/CHANGELOG.md"
run "small hooks counted in digits are the hook scripts" fail "says 11 hook scripts, the repository has"

perl -pi -e 's/^## \[Unreleased\]$/$&\n\nShips eleven small hooks./' "$r/CHANGELOG.md"
run "small hooks counted in words are the hook scripts" fail "says 11 hook scripts, the repository has"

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

# check-hooks.py fails a hooks.json without a script before this guard, so it is stubbed to reach the guard itself.
printf 'pass\n' > "$r/scripts/check-hooks.py"
printf '{"hooks":{}}\n' > "$r/plugin/hooks/hooks.json"
run "hooks.json naming no plugin file" fail "hooks: plugin/hooks/hooks.json: no \${CLAUDE_PLUGIN_ROOT} target"

find "$r/plugin" -name '*.py' -delete
run "no Python file under plugin/ to scan" fail "imports: plugin: no plugin/*.py file to scan"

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

edit site/docs/readme.html 's|"../docs/getting-started.html">Your first 30 minutes</a>|"../docs/workflow.html">How to work: brain + code</a>|'
run "a pagination link that skips a page of the menu" fail "site: site/docs/readme.html: pagination differs from the menu in site/assets/site.js"

edit README.md 's/at most [0-9,]* characters/at most 1,234 characters/'
run "an always-on cost in README.md that differs from check-budget.py" fail "budget-figure: README.md: the always-on cost differs"

edit site/docs/readme.html 's/at most [0-9,]* characters/at most 1,234 characters/'
run "an always-on cost on the README site page that differs from check-budget.py" fail "budget-figure: site/docs/readme.html: the always-on cost differs"

edit site/index.html 's/at most [0-9,]* characters/at most 1,234 characters/'
run "an always-on cost on the landing page that differs from check-budget.py" fail "budget-figure: site/index.html: the always-on cost differs"

printf 'pass\n' > "$r/scripts/check-budget.py"
run "a budget script that prints no session total" fail "budget-figure: scripts/check-budget.py: prints no session total"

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

edit README.md 's/ten small Python 3 hook$/seven Python 3 hook/'
run "a wrong number word before Python 3 hook scripts" fail "says 7 hook scripts, the repository has"

edit site/index.html 's|<a href="skills/spec.html">spec</a>||'
run "a skill without its landing-page chip" fail "chips: site/index.html: skill spec has no chip"

edit site/index.html 's|<a href="agents.html#scout">scout</a>||'
run "an agent without its landing-page chip" fail "chips: site/index.html: agent scout has no chip"

printf '%s\n' 'Run `git worktree add <dir> HEAD`.' >> "$r/plugin/skills/spec/SKILL.md"
run "a skill that adds a worktree without naming parallel.md" fail "parallel: plugin/skills/spec/SKILL.md: runs \`git worktree add\` without naming rules/parallel.md"

printf '#!/bin/sh\nexit 0\n' > "$r/tests/zzz.test.sh"
run "a script test not named in docs/development.md" fail "tests: docs/development.md: tests/zzz.test.sh is not named"

printf '#!/bin/sh\nexit 0\n' > "$r/tests/zzz.test.sh"
printf '%s\n' 'Script test `tests/zzz.test.sh`.' >> "$r/docs/development.md"
run "a script test in neither the hooks matrix nor the check-only list" fail "hooks-matrix: .github/workflows/check.yml: tests/zzz.test.sh is neither"

edit .github/workflows/check.yml 's/ session-retro-state / /'
run "a hooks matrix list that drops a test" fail "hooks-matrix: .github/workflows/check.yml: tests/session-retro-state.test.sh is neither"

rm -f "$r"/eval-history/*.skip "$r"/eval-history/*.json
run "a released version without eval-history" fail "eval-history: eval-history/"

# The three newest releases, each with only a .skip: no baseline left to compare with.
skip3() { for v in $(sed -n 's/^## \[\([0-9][0-9A-Za-z.+-]*\)\].*/\1/p' "$r/CHANGELOG.md" | head -n 3); do
  rm -f "$r/eval-history/$v.json"; echo "no run" > "$r/eval-history/$v.skip"; done; }
skip3
run "three releases in a row with only a .skip" fail "the last three releases have only a .skip"
skip3
v=$(jq -r .version "$r/plugin/.claude-plugin/plugin.json")
printf 'no run\noverride: the eval sandbox cannot run on the release machine\n' > "$r/eval-history/$v.skip"
run "an override line in the newest .skip lets three through" pass

# The newest release's summary against the one before it: a fixture pair, so no case depends on the kept scores.
cur=$(jq -r .version "$r/plugin/.claude-plugin/plugin.json")
prev=$(sed -n 's/^## \[\([0-9][0-9A-Za-z.+-]*\)\].*/\1/p' "$r/CHANGELOG.md" | sed -n 2p)
# summary VERSION CASES: writes eval-history/VERSION.json in the copy and drops that version's recorded override.
summary() {
  printf '{"version":"%s","agentModel":"a","judgeModel":"j","runs":["run-2"],"cases":%s}\n' "$1" "$2" > "$r/eval-history/$1.json"
  rm -f "$r/eval-history/$1.override"
}
# override REASON [RUN]: the current release's override file; RUN names the runs of the scores it accepts.
override() { printf 'override: %s\nruns: %s\n' "$1" "${2:-run-2}" > "$r/eval-history/$cur.override"; }
fall() { summary "$prev" '{"c":{"with":1}}'; summary "$cur" '{"c":{"with":0}}'; }
fall
run "a score fall from the previous release without an override" fail "eval-history: eval-history/$cur.override"
fall
override 'the case is known to be noisy'
run "a recorded override with a reason accepts a score fall" pass "c 1 -> 0"
fall
override ''
run "an override without a reason accepts nothing" fail "eval-history: eval-history/$cur.override"
fall
override 'the case is known to be noisy' run-1
run "an override recorded for the scores of other runs accepts nothing" fail "eval-history: eval-history/$cur.override"
# CHECK-20: an override accepts a fall that was read, not a comparison that could not run.
fall
override 'the case is known to be noisy'
printf '{"version":"%s"}\n' "$prev" > "$r/eval-history/$prev.json"
run "an override does not excuse an unreadable baseline" fail "an override does not excuse it"
fall
override 'the case is known to be noisy'
: > "$r/eval-history/$prev.json"
run "an empty baseline summary" fail "json: eval-history/$prev.json: empty file"

# A summary file that holds no score of this release leaves no baseline for the next one.
: > "$r/eval-history/$cur.json"
run "an empty eval summary" fail "json: eval-history/$cur.json: empty file"
summary "$cur" '{}'
run "an eval summary with no case" fail "eval-history: eval-history/$cur.json: not a summary"
summary "$cur" '{"c":{"with":1},"d":{"with":null}}'
run "an eval summary with a case without a score" fail "eval-history: eval-history/$cur.json: not a summary"
summary "$cur" '{"c":{"with":1}}'
edit "eval-history/$cur.json" "s/\"version\":\"$cur\"/\"version\":\"$prev\"/"
run "an eval summary of another version" fail "eval-history: eval-history/$cur.json: not a summary"

# One character over 90% of 12000 (10800) keeps the total under 12000: a warning, then the Site stage fails.
padskills 10801
run "skill descriptions over 90% of 12000 warn" fail "warning: skills: descriptions total 10801 is over 90%"

edit site/index.html 's/at release [0-9][0-9.]*/at release 9.9.9/'
run "a landing page naming another release than plugin.json" fail "says release 9.9.9, plugin.json has"

edit site/index.html 's/at release [0-9][0-9.]*/at the latest release/'
run "a landing page naming no release" fail "names no release"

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

edit evals/grader-classes.json '/"brain-capture-decision\/type-decision"/d'
run "an eval case with no outcome grader" fail "evals: evals/brain-capture-decision: no outcome grader"

c=implement-backlog-dispatches-implementer
rm "$r/evals/$c/graders/cart-fixed.md" "$r/evals/$c/grader-samples/cart-fixed.json"
edit evals/grader-classes.json "s|\"graders\": {|&\"$c/implementer-dispatched\": \"outcome\",|"
edit evals/grader-classes.json 's/"cart-fixed", //'
run "an eval case whose only outcome grader is with-only" fail "evals: evals/$c: no outcome grader"

for c in "$r"/evals/pr-cycle-*; do
  name=${c##*/}; rm -r "$c"; edit evals/README.md "/^| \`$name\` |/d"
done
run "a merge skill without an eval case" fail "evals: pr-cycle has no negative eval case"

# trigger-merge-when-green-paraphrase is tagged negative, but only a merge-when-green-* case covers the merge.
for c in "$r"/evals/merge-when-green-*; do
  name=${c##*/}; rm -rf "$c"; edit evals/README.md "/^| \`$name\` |/d"
done
run "merge-when-green without a negative eval case" fail "evals: merge-when-green has no negative eval case"

rm "$r/evals/spec-no-implementation/graders/asks.md" "$r"/evals/spec-no-implementation/graders/no-*.md
run "an eval case with only llm graders" fail "evals: evals/spec-no-implementation: no deterministic grader"

printf 'import urllib.request\n' >> "$r/plugin/hooks/notices.py"
run "a hook importing a network module" fail "import urllib.request is outside the standard-library allowlist"

printf 'import urllib.request\n' >> "$r/plugin/skills/session-retro/harvest.py"
run "a skill script importing a network module" fail "imports: plugin/skills/session-retro/harvest.py:"

printf 'x = __import__("socket")\n' >> "$r/plugin/hooks/notices.py"
run "a hook loading a module dynamically" fail "network module or dynamic import: __import__"

mkdir -p "$r/plugin/skills/session-retro/scripts"
printf 'import json as j, ssl\n' > "$r/plugin/skills/session-retro/scripts/x.py"
run "a nested skill script importing a network module second" fail "imports: plugin/skills/session-retro/scripts/x.py:1: import ssl"

edit plugin/skills/brain-capture/SKILL.md 's/^## 5\. Check before writing$/## 5. Scan the draft/'
run "a step another skill names by number changes" fail "brain-capture's step 5 is now \"Scan the draft\""

mv "$r/plugin/skills/session-retro/harvest.py" "$r/plugin/skills/session-retro/harvest2.py"
run "a renamed bundled skill script" fail "\${CLAUDE_PLUGIN_ROOT}/skills/session-retro/harvest.py does not exist"

printf '\nThen run the brain-capture skill.\n' >> "$r/plugin/skills/spec/SKILL.md"
run "a bare skill name after run" fail "plugin/skills/spec/SKILL.md"

edit .agnix.toml 's/^claude_code = .*/claude_code = "9.9.9"/'
run "the agnix Claude Code version differs from CI's" fail "versions: .agnix.toml: claude_code 9.9.9 differs"

edit plugin/skills/setup-check/check.py 's/^CLAUDE_MIN = (2, 1, 353)/CLAUDE_MIN = (2, 1, 352)/'
run "setup-check's CLAUDE_MIN differs from CI's Claude Code" fail "versions: plugin/skills/setup-check/check.py: CLAUDE_MIN 2.1.352 differs"

edit .github/workflows/check.yml 's/npm ci --ignore-scripts/npm install -g --ignore-scripts/'
run "CI installs Claude Code without the lockfile" fail "versions: .github/workflows/check.yml: Claude Code is not installed with npm ci"

# release.yml runs the tag's own check-release.py with a write token, so the ancestry check must come before it (S6-12).
perl -0pi -e 's/(          git merge-base --is-ancestor [^\n]*\n[^\n]*\n)((?:          [^\n]*\n)*?)(          python3 scripts\/check-release\.py versions[^\n]*\n)/$3$1$2/' "$r/.github/workflows/release.yml"
run "release.yml runs the tag's script before the ancestry check" fail "workflows: .github/workflows/release.yml: the ancestry check"

# A comment that quotes the command is no command: the gate reads only lines that start with it.
perl -0pi -e 's/(          git merge-base --is-ancestor [^\n]*\n[^\n]*\n)((?:          [^\n]*\n)*?)(          python3 scripts\/check-release\.py versions[^\n]*\n)/$3$1$2/; s/(          git fetch --force --no-tags)/          # git merge-base --is-ancestor is the ancestry check\n$1/' "$r/.github/workflows/release.yml"
run "release.yml quotes the ancestry command in a comment before the script runs first" fail "workflows: .github/workflows/release.yml: the ancestry check"

# The other release gates run only on a tag, so no pull request run would notice one removed.
edit .github/workflows/release.yml '/git cat-file -t/d'
run "release.yml without the annotated-tag test" fail "workflows: .github/workflows/release.yml: no annotated-tag test"

edit .github/workflows/release.yml '/check_name=required/d'
run "release.yml that reads no required run" fail "workflows: .github/workflows/release.yml: no wait for a successful required run"

edit .github/workflows/release.yml 's/= success \]/!= failure ]/'
run "release.yml that accepts a required run that did not succeed" fail "workflows: .github/workflows/release.yml: no wait for a successful required run"

edit .github/workflows/pages.yml '/git merge-base --is-ancestor/d'
run "pages.yml without the ancestry check" fail "workflows: .github/workflows/pages.yml: no ancestry check"

# A gate whose test stays but whose failure no longer stops the job is no gate.
edit .github/workflows/release.yml '/is not an annotated tag/s/exit 1/exit 0/'
run "release.yml whose annotated-tag test lets the job go on" fail "workflows: .github/workflows/release.yml: no annotated-tag test"

edit .github/workflows/release.yml '/is not on main; tag the release commit/s/exit 1/exit 0/'
run "release.yml whose ancestry check lets the job go on" fail "workflows: .github/workflows/release.yml: the ancestry check"

edit .github/workflows/release.yml '/no check run named required/s/exit 1/exit 0/'
run "release.yml that goes on without a required run" fail "workflows: .github/workflows/release.yml: no wait for a successful required run"

edit .github/workflows/release.yml '/a required run on .* ended/s/exit 1/exit 0/'
run "release.yml that goes on after a failed required run" fail "workflows: .github/workflows/release.yml: no wait for a successful required run"

edit .github/workflows/pages.yml '/is not on main; publish only/s/exit 1/exit 0/'
run "pages.yml whose ancestry check lets the job go on" fail "workflows: .github/workflows/pages.yml: no ancestry check"

# An ancestor of main may be a merged development commit, so both also require main's first-parent line (CI-13).
edit .github/workflows/release.yml '/git rev-list --first-parent origin\/main/d'
run "release.yml without the first-parent check" fail "workflows: .github/workflows/release.yml: the first-parent check"

edit .github/workflows/release.yml '/is not on main.s first-parent line/s/exit 1/exit 0/'
run "release.yml whose first-parent check lets the job go on" fail "workflows: .github/workflows/release.yml: the first-parent check"

perl -0pi -e 's/(          git rev-list --first-parent [^\n]*\n[^\n]*\n)(          python3 scripts\/check-release\.py versions[^\n]*\n)/$2$1/' "$r/.github/workflows/release.yml"
run "release.yml runs the tag's script before the first-parent check" fail "workflows: .github/workflows/release.yml: the first-parent check"

edit .github/workflows/pages.yml '/git rev-list --first-parent origin\/main/d'
run "pages.yml without the first-parent check" fail "workflows: .github/workflows/pages.yml: no first-parent check"

edit .github/workflows/pages.yml '/is not on main.s first-parent line/s/exit 1/exit 0/'
run "pages.yml whose first-parent check lets the job go on" fail "workflows: .github/workflows/pages.yml: no first-parent check"

# CHECK-19: nothing else fails without these four lines, and only a tag push would show their absence.
edit .github/workflows/release.yml 's/ versions --tag "\$TAG"$/ versions/'
run "release.yml that does not compare the tag (versions --tag)" fail "workflows: .github/workflows/release.yml: scripts/check-release.py does not compare the tag"

edit .github/workflows/release.yml '/^    needs: release$/d'
run "release.yml whose pages job lost needs: release" fail "workflows: .github/workflows/release.yml: the pages job does not wait"

edit .github/workflows/pages.yml '/^    if: startsWith/d'
run "pages.yml that deploys from any ref" fail "workflows: .github/workflows/pages.yml: the deploy job is not limited to v* tags"

edit .github/workflows/check.yml '/^    needs: \[check, hooks\]$/d'
run "check.yml whose required job lost needs: [check, hooks]" fail "workflows: .github/workflows/check.yml: the required job does not need check and hooks"

# The online zizmor audits run in CI when a pull request changes a workflow or action (S6-11); the check stage runs --offline.
edit .github/workflows/check.yml 's/zizmor --min-severity medium \.github$/zizmor --offline --min-severity medium .github/'
run "an online zizmor step that runs --offline" fail "workflows: .github/workflows/check.yml: no online zizmor step"

edit .github/workflows/check.yml 's#(workflows|actions)/#(docs)/#'
run "an online zizmor step that ignores workflow changes" fail "workflows: .github/workflows/check.yml: no online zizmor step"

# reset keeps ignored files (docs/superpowers/ is in .gitignore), so this case removes its own.
mkdir -p "$r/docs/superpowers/plans"
printf '# Local plan\n' > "$r/docs/superpowers/plans/x.md"
run "a git-ignored doc under docs/superpowers/ has no site page" pass
rm -r "$r/docs/superpowers"

# Built at run time for gitleaks; not `tr </dev/urandom | head`, which hangs where SIGPIPE is ignored (an agent's shell).
printf 'token = "gh%s_%s"\n' p "$(python3 -c 'import secrets, string; print("".join(secrets.choice(string.ascii_letters + string.digits) for _ in range(36)))')" > "$r/leak.txt"
cp "$r/leak.txt" "$tmp/leak"
run "a secret in an untracked file" fail "leaks found"
cp "$tmp/leak" "$r/sh-thd-1798681544"
run "a shell's here-document file in the root is in no stage" pass
cp "$tmp/leak" "$r/sh-thd-1-notes"
run "a secret in a file named almost like a here-document's" fail "leaks found"
mkdir "$r/sh-thd-12"; mv "$tmp/leak" "$r/sh-thd-12/notes"
run "a secret in a directory named like a here-document's file" fail "leaks found"

# GITLEAKS names a missing binary, as AGNIX does above.
if mine; then
  out=$(cd "$r" && GITLEAKS="$tmp/no-gitleaks" bash scripts/check.sh 2>&1) && got=pass || got=fail
  case $out in *"gitleaks: .: gitleaks not found"*) ;; *) got="$got without the gitleaks message" ;; esac
  if [ "$got" = fail ]; then echo "ok   gitleaks missing fails with its stage label"; else echo "FAIL gitleaks missing fails with its stage label: got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
fi
reset

jq '.plugins[0].version = "9.9.9"' "$r/.claude-plugin/marketplace.json" > "$tmp/x" && mv "$tmp/x" "$r/.claude-plugin/marketplace.json"
run "marketplace and plugin versions differ" fail 'marketplace.json: version 9.9.9'

# CHECK-13: a bare * after lanes.py would pre-approve launch, stop, clean and integrate; a literal subcommand is required.
perl -pi -e 's/^allowed-tools: .*status \*\)/allowed-tools: Bash(python3 -I "\${CLAUDE_SKILL_DIR}\/lanes.py" *)/' "$r/plugin/skills/parallel-lanes/SKILL.md"
run "a skill whose allowed-tools pre-approves its lanes.py with a bare *" fail "allowed-tools pre-approves Bash(python3 -I \"\${CLAUDE_SKILL_DIR}/lanes.py\" *)"

# A prefix wildcard (s*) matches stop as well.
perl -pi -e 's/^allowed-tools: .*status \*\)/allowed-tools: Bash(python3 -I "\${CLAUDE_SKILL_DIR}\/lanes.py" s*)/' "$r/plugin/skills/parallel-lanes/SKILL.md"
run "a skill whose allowed-tools pre-approves its lanes.py with a prefix wildcard" fail "allowed-tools pre-approves Bash(python3 -I \"\${CLAUDE_SKILL_DIR}/lanes.py\" s*)"

# CHECK-14: a case named after the skill but not tagged negative does not satisfy the negative-case rule.
edit evals/parallel-lanes-check-gates-integrate/case.yaml 's/^tags: \[negative, release\]$/tags: [release]/'
run "a skill whose only eval case is not tagged negative" fail "evals: parallel-lanes has no negative eval case"

# CHECK-15: the issue forms and the skill-scanner policy fail on GitHub, or in the scanner, when they do not parse.
printf '\nx: [\n' >> "$r/.github/ISSUE_TEMPLATE/bug.yml"
run "an invalid issue form" fail "yaml: .github/ISSUE_TEMPLATE/bug.yml"

printf '\nx: [\n' >> "$r/.skill-scanner.yaml"
run "an invalid .skill-scanner.yaml" fail "yaml: .skill-scanner.yaml"

# CHECK-23: scores of another agent or judge model are not comparable; a rebaseline: record starts a new baseline.
models() { fall; edit "eval-history/$prev.json" 's/"agentModel":"a"/"agentModel":"b"/'; }
rebaseline() { printf 'rebaseline: %s\nruns: %s\n' "$1" "${2:-run-2}" > "$r/eval-history/$cur.override"; }
models
run "a change of models needs a rebaseline" fail "a change of models needs a rebaseline"
models
override 'the case is known to be noisy'
run "an override does not stand for a rebaseline" fail "a change of models needs a rebaseline"
models
rebaseline 'the eval models moved'
run "a recorded rebaseline accepts a change of the agent model" pass "agent model differs"
fall
edit "eval-history/$prev.json" 's/"judgeModel":"j"/"judgeModel":"k"/'
rebaseline 'the eval models moved'
run "a recorded rebaseline accepts a change of the judge model" pass "judge model differs"
models
rebaseline ''
run "a rebaseline without a reason accepts nothing" fail "a change of models needs a rebaseline"
models
rebaseline 'the eval models moved' run-1
run "a rebaseline recorded for the scores of other runs accepts nothing" fail "a change of models needs a rebaseline"
models
rebaseline 'the eval models moved'
printf '{"version":"%s"}\n' "$prev" > "$r/eval-history/$prev.json"
run "a rebaseline does not excuse an unreadable baseline" fail "an override does not excuse it"
models
summary "$cur" '{"c":{"with":1,"classes":{"gate":{"with":[0,1]}}}}'
rebaseline 'the eval models moved'
run "a rebaseline does not excuse a gate failure of the new scores" fail "a gate grader failed"
fall
rebaseline 'the eval models moved'
run "a rebaseline does not accept a score fall" fail "eval-history: eval-history/$cur.override"

# CHECK-24: "N <things> of" counts a subset, not the total.
printf '\nShips 2 skills of the list, two agents of the family and 9 hooks of them.\n' >> "$r/evals/README.md"
run "a count of a subset passes" pass

edit site/docs/readme.html '/<nav class="doc-foot" aria-label="Pagination">/,/<\/nav>/d'
run "a page without pagination" fail "site: site/docs/readme.html: listed in the menu in site/assets/site.js, but has no"
edit site/docs/readme.html 's/<nav class="doc-foot" aria-label="Pagination">/<nav class="doc-foot">/'
run "a page whose pagination block lost its aria-label" fail "site: site/docs/readme.html: listed in the menu in site/assets/site.js, but has no"

# CI-17: without if: always() a failed leg leaves required skipped, which GitHub counts as passed.
edit .github/workflows/check.yml '/^    if: always()$/d'
run "check.yml whose required job lost if: always()" fail "workflows: .github/workflows/check.yml: the required job has no if: always()"
perl -pi -e 's/^    if: always\(\)\n$//; s/^  required:$/  other:\n    if: always()\n$&/' "$r/.github/workflows/check.yml"
run "if: always() on another job does not hold for required" fail "workflows: .github/workflows/check.yml: the required job has no if: always()"

if [ -n "${CHECK_TEST_LIST:-}" ]; then echo "total $i"; exit 0; fi
if [ "$ran" -eq 0 ]; then echo "check: shard $shard ran no case" >&2; exit 1; fi
[ "$failed" -eq 0 ] && echo "check: all passed ($ran cases, shard $shard)"
exit "$failed"
