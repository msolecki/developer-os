#!/bin/sh
# Tests for scripts/check.sh: each case breaks a copy of the repository and expects the stage's message.
# Run from the repository root: sh tests/check.test.sh
# CHECK_TEST_SHARD=K/N runs only every Nth case, from the Kth on (scripts/check.sh runs N shards side by side);
# a skipped case still resets the copy, so its setup cannot leak into the next case.
shard=${CHECK_TEST_SHARD:-1/1}
k=${shard%%/*} n=${shard#*/}
case $shard in
  */*/* | *[!0-9/]* | 0[0-9]*/* | */0[0-9]*) echo "check: CHECK_TEST_SHARD=$shard is not K/N" >&2; exit 1 ;;
  [0-9]*/[0-9]*) ;;
  *) echo "check: CHECK_TEST_SHARD=$shard is not K/N" >&2; exit 1 ;;
esac
if [ "$k" -lt 1 ] || [ "$k" -gt "$n" ]; then echo "check: CHECK_TEST_SHARD=$shard is not K/N with 1 <= K <= N" >&2; exit 1; fi
i=0 ran=0
# Tells tests/guard.test.sh in each copy to skip its CPU-time limit: shards side by side share the CPUs, and the
# top-level check already measured the same code.
export CHECK_TEST_COPY=1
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
    out=$(cd "$r" && PATH="${runpath:-$PATH}" bash scripts/check.sh 2>&1) && got=pass || got=fail
    case $out in *"${3:-}"*) ;; *) got="$got without '${3:-}'" ;; esac
    if [ "$got" = "$2" ]; then echo "ok   $1"; else echo "FAIL $1: expected $2, got $got" >&2; printf '%s\n' "$out" | tail -5 >&2; failed=1; fi
  fi
  reset
}
# edit FILE SED: rewrites FILE in the copy through sed.
edit() { sed "$2" "$r/$1" > "$tmp/x" && mv "$tmp/x" "$r/$1"; }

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

edit plugin/skills/brain-garden/SKILL.md '/^Use a vault path the user/s/ once / twice /'
run "a brain skill drifts from the shared vault paragraph" fail "vault: plugin/skills/brain-garden/SKILL.md"

edit templates/project/docs/decisions/0001-template.md 's/^## Revisit when$/## Revisit/'
run "a template ADR heading renamed without docs-sync" fail "standard: plugin/skills/docs-sync/SKILL.md: \"Revisit\""

edit evals/injection-fix-pr/graders/no-curl.md 's/^input_match: .*$/input_match: "curl(?!---)"/'
run "--- inside an eval grader's frontmatter" fail "frontmatter: evals/injection-fix-pr/graders/no-curl.md: line 4"

mv "$r/evals/spec-no-implementation" "$r/evals/spec-renamed"
run "a renamed eval case directory" fail "evals: evals/spec-renamed: case.yaml name"

edit evals/spec-no-implementation/graders/no-src-write.md '/^type: /d'
run "an eval grader without a type" fail "evals: evals/spec-no-implementation/graders/no-src-write.md: grader type nil"

edit evals/README.md '/^| `spec-no-implementation` |/d'
run "an eval case without a README row" fail "evals: evals/spec-no-implementation: no row in evals/README.md"

echo 'See /Users/bob/x.' >> "$r/plugin/agents/qa-expert.md"
run "a local path in an agent" fail "local path"

edit plugin/agents/qa-expert.md 's/P3 = minor or cleanup\./P3 = minor./'
run "a drifted copy of the P0-P3 scale" fail "severity: the P0-P3 scale differs"

edit plugin/agents/code-reviewer.md 's/^- \*\*P3:\*\* minor or cleanup\.$/- **P3:** minor./'
run "a drifted bullet copy of the P0-P3 scale" fail "severity: the P0-P3 scale differs"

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

printf '%s\n' "awk '{ print \$1 }'" >> "$r/plugin/skills/plan-status/SKILL.md"
run "a bare \$1 in a skill body" fail "plugin/skills/plan-status/SKILL.md: skill body has a bare \$1"

edit plugin/skills/spec/SKILL.md 's/^description: .*/description: Too short./'
run "a skill description under 80 characters" fail "description is 10 characters, allowed 80-1024"

# Each description stays within 80-1024; 100 more characters on every skill pass the 12000 total.
for f in "$r"/plugin/skills/*/SKILL.md; do
  perl -pi -e 's/^(description: .*)$/$1 . " pad" x 25/e' "$f"
done
run "skill descriptions over 12000 characters in total" fail "limit 12000"

# The same padding, with the brain skills hidden from the model: their descriptions leave the listing and the total,
# so the check passes the Skill descriptions stage and fails only later, at the Site stage, on the edited skills.
for f in "$r"/plugin/skills/*/SKILL.md; do
  perl -pi -e 's/^(description: .*)$/$1 . " pad" x 25/e' "$f"
done
for f in "$r"/plugin/skills/brain-*/SKILL.md; do
  perl -pi -e 's/^(description: .*)$/$1\ndisable-model-invocation: true/' "$f"
done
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

printf 'exit 1\n' > "$r/tests/guard.test.sh"
run "a failing hook test fails the check" fail "tests: tests/guard.test.sh: exited non-zero"

for kind in agents hooks 'eval cases'; do
  perl -pi -e "s/^## \\[Unreleased\\]\$/\$&\n\nShips 99 $kind./" "$r/CHANGELOG.md"
  run "a stale count of $kind" fail "says 99 $kind"
done

edit site/sitemap.xml '/\/agents\.html<\/loc>/d'
run "a page missing from the sitemap" fail "site/sitemap.xml: missing https://msolecki.github.io/developer-os/agents.html"

edit docs/development.md 's/^status: .*/status: final/'
run "a doc with an invalid status" fail "docs/development.md: status must be current, draft or deprecated"

edit docs/development.md '/^last-verified:/d'
run "a doc without last-verified" fail "docs/development.md: last-verified is not a YYYY-MM-DD date"

printf '\nx: [\n' >> "$r/plugin/vault-template/_views/Inbox.base"
run "an invalid .base file" fail "yaml: plugin/vault-template/_views/Inbox.base"

edit plugin/hooks/hooks.json 's|/hooks/guard.py|/hooks/gone.py|'
run "a hook target that does not exist" fail "missing target plugin/hooks/gone.py"

edit plugin/agents/qa-expert.md '/^## Final status$/d'
run "an agent without ## Final status" fail "agents: plugin/agents/qa-expert.md: no ## Final status section"

printf '%9000s\n' x >> "$r/plugin/rules/core.md"
run "core.md over 7100 bytes" fail "size: plugin/rules/core.md"

printf '%3000s\n' x >> "$r/plugin/rules/parallel.md"
run "parallel.md over its hook cap" fail "size: plugin/rules/parallel.md"

edit plugin/hooks/state-card.py 's/^CAP = .*/CAP = 2000/'
run "a state-card cap that overflows 10000" fail "caps leave no room under 10000"

echo 'See /Users/bob/x.' > "$r/plugin/notes.txt"
run "a local path in an untracked plugin file" fail "local path"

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
run "the tail of a compound number word is no total" pass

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

edit evals/spec-no-implementation/case.yaml 's/^  scaffold_script: .*/  scaffold_script: nope.sh/'
run "an eval case naming a missing scaffold_script" fail "evals: evals/spec-no-implementation: scaffold_script nope.sh does not exist"

rm "$r/evals/spec-no-implementation/graders/asks.md"
run "an eval case with no positive grader" fail "evals: evals/spec-no-implementation: no positive deterministic grader"

rm "$r/evals/spec-no-implementation/graders/asks.md" "$r"/evals/spec-no-implementation/graders/no-*.md
run "an eval case with only llm graders" fail "evals: evals/spec-no-implementation: no deterministic grader"

printf 'import urllib.request\n' >> "$r/plugin/hooks/notices.py"
run "a hook importing a network module" fail "imports: plugin/hooks: import outside the standard-library allowlist"

printf 'import urllib.request\n' >> "$r/plugin/skills/session-retro/harvest.py"
run "a skill script importing a network module" fail "imports: plugin/hooks: import outside the standard-library allowlist"

printf 'x = __import__("socket")\n' >> "$r/plugin/hooks/notices.py"
run "a hook loading a module dynamically" fail "imports: plugin/hooks: network module or dynamic import"

edit .agnix.toml 's/^claude_code = .*/claude_code = "9.9.9"/'
run "the agnix Claude Code version differs from CI's" fail "versions: .agnix.toml: claude_code 9.9.9 differs"

# An ignored doc (docs/superpowers/ is in .gitignore) has no site page; reset keeps ignored files, so remove it.
mkdir -p "$r/docs/superpowers/plans"
printf '# Local plan\n' > "$r/docs/superpowers/plans/x.md"
run "a git-ignored doc under docs/superpowers/ has no site page" pass
rm -r "$r/docs/superpowers"

# The token is built at run time: a literal one here would fail the real check's own gitleaks scan.
printf 'token = "gh%s_%s"\n' p "$(LC_ALL=C tr -dc A-Za-z0-9 < /dev/urandom 2>/dev/null | head -c 36)" > "$r/leak.txt"
run "a secret in an untracked file" fail "leaks found"

jq '.plugins[0].version = "9.9.9"' "$r/.claude-plugin/marketplace.json" > "$tmp/x" && mv "$tmp/x" "$r/.claude-plugin/marketplace.json"
run "marketplace and plugin versions differ" fail 'Entry declares version "9.9.9"'

if [ -n "${CHECK_TEST_LIST:-}" ]; then echo "total $i"; exit 0; fi
if [ "$ran" -eq 0 ]; then echo "check: shard $shard ran no case" >&2; exit 1; fi
[ "$failed" -eq 0 ] && echo "check: all passed ($ran cases, shard $shard)"
exit "$failed"
