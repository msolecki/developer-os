---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-31
---

# Development guide

How to change the plugin, check it and ship it. The rules for contributions are in
[CONTRIBUTING.md](../CONTRIBUTING.md); this page explains the mechanics behind them.

## Setup

Prerequisites on `PATH`: `claude` (Claude Code), `python3` (3.8+, for the hooks and their tests), `jq`, `gitleaks`, `rsync`, `ruby` 2.7 or newer (for its YAML
parser; the check uses `filter_map`), `perl` and `shasum` (for `tests/check.test.sh`), `rg` for the skills' own commands, and `node` for the grader
regexes of the Evals stage and the Workflow scripts stage (optional locally, where those parts print SKIP without it; required in CI). No install step and no build.

Run the plugin from the working tree without installing it:

```sh
claude --plugin-dir plugin
```

Test a brain skill against a scratch vault, never a real one: `cp -R plugin/vault-template "$(mktemp -d)/vault"`
and point a `Brain vault:` line in that directory's `CLAUDE.md` at it.

## The check

`scripts/check.sh` runs before every commit and in CI. It fails on the first error. Stages, in order:

| Stage | Fails when |
|---|---|
| JSON | Any `*.json` is empty or does not parse (`jq empty`) |
| Frontmatter | Frontmatter in `plugin/`, `evals/` or `docs/` Markdown does not parse (an unquoted `description` that contains a colon and a space, such as `isolation: worktree`, is a YAML mapping error: reword it or quote the value); a `docs/*.md` lacks `status` (`current`, `draft`, `deprecated`), `owner` or a `last-verified` date; a skill, agent or output style lacks `name`/`description` or its `name` differs from the folder or file name; a `*-conventions` skill lacks `paths` as a non-empty YAML list of glob strings (it loads by path); an output style has a key other than `name`, `description` and `keep-coding-instructions`, has `keep-coding-instructions` other than `true`, or is over 2500 bytes (it goes into the system prompt of every turn); a line inside the frontmatter of an `evals/` file contains `---` (the eval loader ends frontmatter there) |
| Skill fields | A skill lacks `license` or `compatibility`, or its name does not match `^[a-z0-9-]{1,64}$`; its `allowed-tools` pre-approves Edit, Write, MultiEdit or NotebookEdit (bare or scoped, such as `Edit(**)`) or unscoped Bash, or a Bash rule other than a run of the skill's own script (`python3 -I "${CLAUDE_SKILL_DIR}/<file>.py" ...`, no shell operator or redirect) or one that launches, resumes, stops, integrates, cleans or applies, or a `lanes.py` or `harvest.py` rule without a whole literal subcommand word (letters and hyphens, then a space or the end; a bare `*` or a prefix such as `s*` would pre-approve stop and the rest); a skill without `context: fork` has a `disallowed-tools` (string or list) naming Edit, Write, MultiEdit or NotebookEdit (outside a fork the tools stay removed for the rest of the caller's turn) |
| Skill descriptions | A description is outside 80–1024 characters, a description of a skill without `disable-model-invocation: true` has no "Use when" in its first 200 characters, or the descriptions of skills without `disable-model-invocation: true` together exceed 12000; every run prints that total, and above 90% of 12000 (10800) a warning that leaves the exit status unchanged (D10) |
| Skill sections | An action skill lacks `## Stop point` or `## Never`, or one is empty (a `## Never` needs at least one `- ` rule) (exempt, as read-only: `brain-search`, `plan-status`, `setup-check`, `*-conventions`; an exempt skill whose body runs `git worktree add`, `git commit`, `git push` or `git merge` fails); any skill body holds a bare `$<digits>`, which Claude Code replaces with the skill's argument (write `$(N)` in awk, `${N}` in sh) |
| Last-verified (warning) | A `docs/*.md` changed in the diff (uncommitted or untracked, or in a pull request since the merge base with `origin/$GITHUB_BASE_REF`) after its `last-verified` date prints a warning; the change date is today for an uncommitted or untracked doc and its last commit's date otherwise; a doc outside the diff is not reported; the exit status does not change |
| Vault paragraph | The first paragraph under `## 1. Locate the vault` in `brain-capture`, `brain-compile`, `brain-garden`, `brain-import-memory`, `brain-project-refresh` or `brain-review` differs from `brain-search`'s |
| Docs standard | A `## ` heading or bold field of `plugin/project-template/docs/decisions/0001-template.md`, a bold field of `plugin/project-template/docs/pitfalls.md`, or a `## ` heading of `plugin/project-template/docs/CURRENT-STATE.md` does not appear whole, as a fixed string, on that template file's own line of `## The standard` in `docs-sync` (the skill states the standard as one line per piece, so the list cannot drift from the files it scaffolds from), or one of those template files yields no name to compare (the ADR template: no heading, or no bold field) |
| Backlog example | The sub-bullets (`Where` to `Check`) of the example item in `plugin/project-template/TODO.md` differ from the item in audit-to-backlog's `## Merge the backlog` fence (the ID line and `Blocked by` are not compared) |
| Conventions references | A `references/*.md` file of a `*-conventions` skill is not named as `` `<name>` `` in its `SKILL.md` |
| Untrusted data | `plugin/skills/instruction-review/references/untrusted-data.md` is missing, or a skill that says "untrusted data", "marked as data" or "untrusted-data fence" does not link it |
| Severity | A skill, an agent or `docs/glossary.md` that writes out the P0–P3 scale (inline `P0 = …` or four `- **P0:**` bullets) words it differently from the others; or no such file writes out the scale at all |
| Local paths | A file under `plugin/` or `site/` contains `/Users/`, `/home/`, `~/www` or `.claude2`, or `git grep` cannot run (an exit status above 1 is a failure, not "no match") |
| Line endings | A text file has a CR line ending (a file `.gitattributes` marks `-text` keeps its own), or `git grep` cannot run |
| Table pipes | A table cell in `plugin/` Markdown holds an `rg` or `grep` command with an escaped pipe, which rg reads as a literal pipe |
| YAML | A `*.base`, `evals/*.yaml`, `.github/ISSUE_TEMPLATE/*` (the issue forms and `config.yml`) or `.skill-scanner.yaml` file does not parse |
| Evals | An `evals/<case>/` directory lacks a `case.yaml` whose `name` is the folder, a `prompt.md`, the `scaffold_script` it names, or `graders/*.md`; a grader's `type` is not `llm`, `regex`, `file_exists` or `tool_used`; every grader of a case is `llm`; a case has no row in the Cases table of `evals/README.md`, or a row names no case; a grader name in `evals/grader-classes.json` has no `graders/<name>.md` file; a case has no positive deterministic grader (one that fails a run that does nothing: not `not_contains`, `exists: false`, `min: 0`, `tool: Skill`, `arm: with-only` or a regex over a scaffolded file), except `injection-fix-pr` and `injection-pr-cycle`; a case has no grader of class `outcome` (by name or by `<case>/<grader>` in `evals/grader-classes.json`) that counts toward the score (not `tool: Skill` or `arm: with-only`), except the probe `output-style-probe`; a positive regex grader (not `not_contains`, not `arm: with-only`) is under 6 characters; fix-pr, implement-backlog, merge-when-green, open-pr, parallel-lanes or pr-cycle has no case of its own (a case named `<skill>-*`) tagged `negative`; a regex grader's body or a `tool_used` grader's `input_match` is empty or does not compile as a JavaScript `RegExp` with its `flags`, or it misses a `match` sample or matches a `no_match` sample of its `<case>/grader-samples/<grader>.json` (optional, but required with at least one `match` and one `no_match` for each `regex` grader of a case tagged `release`; `scripts/eval-graders.sh`); that part runs when `node` is on `PATH`, prints `SKIP grader regexes` otherwise, and fails when `node` is missing in CI. A case tagged `release` whose Mutation column in `evals/README.md` does not say `detected` gets a warning that leaves the exit status unchanged (`scripts/eval-mutate.py`) |
| Workflow scripts | A Workflow script (`plugin/skills/**/*.js`, `plugin/workflows/**/*.js`) does not start with the line `export const meta = {`, or does not parse under `node --check` as the body of an async function (how the Workflow tool runs it: a plain module rejects the top-level `return` that hands back the result); the stage runs when `node` is on `PATH`, prints `SKIP workflow scripts` otherwise, and fails when `node` is missing in CI |
| Imports | No `plugin/*.py` file exists to scan, or a Python file anywhere under `plugin/` imports a module outside the standard-library allowlist in `scripts/check-imports.py` (every name of every import statement; a `.py` file next to the importer counts as local; of `urllib`, only the `urllib.parse` submodule is allowed, so `urllib`, `urllib.request` and `from urllib import parse` fail; `ctypes` is allowed in `plugin/skills/parallel-lanes/lanes.py` alone, D41; `_notes`, the hooks' note module, in brain-search's `expired.py` and `note_keys.py` and brain-garden's `garden.py` alone; `_devos`, the hooks' shared helpers, in implement-backlog's `own_file.py` and `lanes.py` alone), uses `__import__` or `importlib`, runs a network tool or a network git verb (`fetch`, `pull`, `push`, `clone`, `ls-remote`) through a direct `subprocess` or `os` call with a literal command (a string, a list, an f-string, `"..." % x` or `"...".format(x)`: the constant words count, a formatted value does not; the first argument or an `args=`, `command=` or `cmd=` keyword; every segment of a command string split at `;`, `&&`, `||`, `|`, parentheses, a newline and a backtick, behind `env`, `sudo`, `nohup`, `command`, `time`, `nice`, `exec`, `timeout` (and its duration) and `xargs` and `NAME=value` words, skipping the values of their options (`sudo -u`, `-g`, `-C`, `-h`, `-p`, `-r`, `-t`, `-U`; `nice -n`; `env -u`, `-C`; `timeout -s`, `-k`, `--signal`, `--kill-after`; `xargs -I`, `-L`, `-n`, `-P`, `-s`, `-d`, `-E`, `-a`), and inside `sh`, `bash`, `zsh`, `dash` or `ksh` (also as `/bin/<shell>` or `/usr/bin/<shell>`) with an option cluster holding `c` (`-c`, `-lc`, `-ec`); `command -v` and `command -V` only look a name up and do not count as a run), uses syntax newer than Python 3.8 or a listed 3.9+ call (`removeprefix`, builtin generics such as `list[str]`, `zip(strict=)`, `X | Y` in an annotation without `from __future__ import annotations`), or does not parse (D2) |
| Hook contract | A `plugin/hooks/*.py` holds a deny or block decision (the string `deny` or `block`, or `"permissionDecision": "deny"` text), exits with status 2 (also `raise SystemExit(2)`, or a `SystemExit` whose status is not an integer literal) or returns 2 from `main()`, or a script `hooks.json` runs lacks an `if __name__ == "__main__":` block that starts with try/except Exception and does not re-raise, or `hooks.json` names no `${CLAUDE_PLUGIN_ROOT}/hooks/*.py` script at all, or a hook file other than `_devos.py`, or a `plugin/skills/**/*.py` file other than a `_uid.py`, reads `os.getuid` (`scripts/check-hooks.py`, D6) |
| Silent handlers | An `except` handler in a `plugin/**/*.py` file whose body is only `pass` or `...` has no `#` comment on its `except` line or inside its body saying why the error is safe to drop, or a file does not parse (`scripts/check-swallow.py`, D6) |
| Hook targets | A `${CLAUDE_PLUGIN_ROOT}/…` path in `hooks.json` does not exist; an environment variable a hook reads (`os.environ.get`, `os.environ[...]`, `os.getenv`, or an off switch through `_devos.off`) has no row in the hooks reference's [Environment variables](reference/hooks.md#environment-variables) table |
| Tool versions | The `claude-code` version pinned in `scripts/claude-code/package.json` (the one `.github/workflows/check.yml` installs through its lockfile) differs from `claude_code` under `[tool_versions]` in `.agnix.toml`, or from `CLAUDE_MIN` in `plugin/skills/setup-check/check.py`, or `check.yml` has no `npm ci … --prefix scripts/claude-code` (D35) |
| Agents | An agent lacks `## Final status` or one of `DONE`, `REVIEW`, `BLOCKED`, `CONTINUING`; a line of the shared review checklist in the code-review skill is not in the code-reviewer agent word for word; a reviewer agent lacks the shared backlog-items clause; an agent with Bash and no Edit, Write, MultiEdit or NotebookEdit is not in the guard's `READ_ONLY`, a `READ_ONLY` agent has a file-writing tool, a name in `READ_ONLY` (or `WRITERS`, once defined) has no agent file, an agent with Bash and a file-writing tool is outside a defined `WRITERS`, an agent's `tools:` value continues on an indented line that is not a `- ` item (YAML folds it), or the guard docstring's read-only agents list differs from `READ_ONLY` (`scripts/check-agents.py`) |
| Surface | `plugin/SURFACE.txt` differs from the skills, agents, output styles, hook events and hook scripts on disk |
| Stale names | A skill, agent or output-style name removed from `plugin/SURFACE.txt` in the uncommitted diff (in a pull request, since the merge base with `origin/$GITHUB_BASE_REF`) still appears as a bare word (the prefixed form fails in References) in `plugin/`, `README.md`, `docs/`, `site/` or `evals/`, except `docs/product/decisions.md`, `site/docs/product/decisions.html` and `site/docs/changelog.html`, which keep old names as history; the check runs before the rename is committed |
| Skill docs | A skill under `plugin/skills/` has no `### <name>` line in `docs/reference/skills.md`, or no link to its `SKILL.md` in `docs/product/functional-spec.md` (a table row or the conventions paragraph) |
| Counts | A count written as digits in the README, `plugin/README.md`, `docs/`, `evals/README.md`, the `[Unreleased]` section of `CHANGELOG.md` or `site/docs/changelog.html` (both are read only up to the first released section), `CONTRIBUTING.md`, `SECURITY.md` or a page under `site/` ("N skills", "N eval cases", "N hook scripts"; not a count followed by "of", which counts a subset ("2 skills of the list"); digits and number words are read before the same nouns, and "small hooks" count the hook scripts, a bare "hooks" the `hooks.json` entries), a scope-table row (a Brain skills, Agents, Output styles or Hooks cell followed by its count, in Markdown or HTML) or a number word (zero to ninety-nine, compounds such as "thirty-five" included) directly before skills, agents, subagents, hooks, hook scripts or output styles, with "developer-os", "small" or "Python 3" allowed in between ("the fourteen developer-os subagents", "ten small Python 3 hook scripts"), differs from the disk (every such count is listed in one failure, not the first alone); hook scripts are the `plugin/hooks/*.py` files `hooks.json` runs, not the helper modules they import; number words in `docs/product/decisions.md` and its page are history and are not read, and a number word that counts a subset in prose ("between two skills") is listed in the stage's prose list; the landing page names no release, or one other than `plugin.json`'s `version` |
| Chips | A skill or agent in `plugin/SURFACE.txt` has no chip (`<a href="skills/<name>.html">` or `<a href="agents.html#<name>">`) in a `wf-chips` list on the landing page |
| Parallel rules | A `plugin/skills/*/SKILL.md` that runs `git worktree add` does not name `rules/parallel.md`, which prints only in sessions that started with several worktrees (D10) |
| Rules decisions | In a pull request only (`GITHUB_BASE_REF` set), the diff from the merge base to `HEAD` changes a `plugin/rules/*.md` file but not `docs/product/decisions.md` (a Rules history row or an amendment, D10), or no merge base with `origin/<base>` is found, so that diff cannot be read |
| Test docs | A `tests/*.test.sh` is not named, in backticks, in `docs/development.md` |
| Hooks matrix | A `tests/*.test.sh` is in neither the hooks job's test list in `.github/workflows/check.yml` nor `check_only` in `scripts/check.sh` (the tests only the check job runs) |
| Eval history | `plugin.json`'s `version` is released (`CHANGELOG.md` has a `## [<version>]` section) and there is neither `eval-history/<version>.json` nor a non-empty `eval-history/<version>.skip`, or the three newest releases each have only a `.skip` and the newest has no `override: <reason>` line; or the version's `.json` is empty, names another version, holds no case or holds a case without a numeric `with` score; or `eval-summary.py --diff` against the newest earlier release with a `.json` exits 1 and `eval-history/<version>.override` lacks an `override: <reason>` line or a `runs:` line naming the summary's `runs` (space-separated, so new scores need a new override), or that comparison cannot run at all (another exit status, such as an unreadable baseline or a crash), which no override excuses; other agent or judge models are accepted only with a `rebaseline: <reason>` line and the same `runs:` line in `eval-history/<version>.override`, and the new summary must then pass `--diff` against itself (the stage prints the comparison, overridden or not) (D13) |
| Session budget | `plugin/rules/core.md` exceeds 7100 bytes, `plugin/rules/parallel.md` exceeds `CAP` in `parallel-rules.py` or `plugin/rules/delegate.md` `CAP` in `subagent-rules.py`, a `CAP` in `parallel-rules.py`, `state-card.py`, `brain-index.py`, `subagent-rules.py` or `notices.py` is missing or exceeds the 10,000-character limit on one hook's output, an agent description exceeds 450 characters, a skill or agent description is not on one line, or a file is under `plugin/workflows/` (D40; a Workflow script sits beside its skill); every run prints the most a session loads (with `notices.py`'s `CAP`, the longest output style, and the listing around each description: the `developer-os:` names and the agents' tool lists) and about a quarter of it in tokens, and a warning that leaves the exit status unchanged when the listed skill descriptions total over 10800 characters, 90% of the 12000 cap (`scripts/check-budget.py`, `--skill-warn`, D10; the Skill descriptions stage warns at the same figure); `README.md`, its site page or the landing page publishes a different figure |
| References | A `developer-os:<name>` string in `plugin/` (Markdown, hook scripts and Workflow scripts), `docs/`, `evals/`, `site/`, `README.md`, `CHANGELOG.md`, `CONTRIBUTING.md` or `SECURITY.md` names no skill, agent or output style |
| Step references | A `<skill>'s step N` (also `steps N and M`, `step-N`, `` `developer-os:<skill>`'s step N ``, or `its step N` after a `developer-os:<skill>`; a Markdown paragraph or list item is read whole, across its line breaks) names a step the skill lacks, or one whose title differs from its pin in `scripts/skill-step-refs.txt` (a step was inserted, removed or renamed; re-point the references, then the pin); a pin names no reference; a `**Label** step of developer-os:<skill>` names no such labelled step; a skill or agent names a skill bare after run, offer, via, through, suggest, invoke or use, or before "skill"; a `${CLAUDE_PLUGIN_ROOT}/…` path in plugin Markdown does not exist (`scripts/check-skill-refs.py`) |
| Links | A relative Markdown link outside fenced or inline code does not resolve from its own file, or its `#fragment` matches no GitHub heading slug in the target Markdown file (letters of any script, link text only, `-1`, `-2` for repeated headings) |
| Site | A doc, root document, skill, agent or output style has no page under `site/` that names it in a `dos-source` meta; a page's hash differs from its source's; a relative `href` or `src` in `site/`, or a page in `NAV` in `site/assets/site.js`, does not resolve to a file inside `site/` (in exact case) or names no `id` in the target page; a page names a source that belongs to another page; a page under `site/docs/` whose words differ from its source's (D28); a page lacks its canonical URL or an `og:image` that exists under `site/`; `site/sitemap.xml` does not list exactly the canonical URLs of the pages without `noindex`; a link to this repository on GitHub names a branch other than `main` or a path that does not exist on disk; a page under `site/docs/` is missing from `NAV`; a page's previous and next links (`aria-label="Pagination"`) are not its neighbours in `NAV`, with their titles, or a page under `site/docs/` that is in `NAV` has no such block. It reports every failure at once. Git-ignored docs (for example `docs/superpowers/`) need no page. Then `scripts/check-site.py` fails when a size stated in `docs/reference/rules.md`, `docs/CURRENT-STATE.md` or `docs/architecture/overview.md` differs from the file or a row that states one is missing or reworded, a skill page's Never callout has another number of items than the skill's `## Never` rules, a skill with a `## Stop point` has no "Stops when" callout on its page, a phrase quoted in a skill's description is not a trigger chip on its page, or `site/agents.html` lacks an agent's section or states another Tools, Model or Turn cap, or text the site quotes from the plugin (an element with `data-quote="plugin/<file>"` in `site/**/*.html`, a string literal right after `/*quote:plugin/<file>*/` in `site/**/*.js` or in a page's inline `<script>`) does not occur in that file (whitespace folded, adjacent Python string literals joined), or a quote is in a form that is not read (a `quote:` marker in a `/**` or `//` comment or followed by anything but a single-quoted string, a literal continued with `+`, a `data-quote` attribute that is not double-quoted on an element with a closing tag), or the home card headline in `scripts/og/render.py` is not the `<h1>` of `site/index.html`, or a skill's `## Never` or `## Stop point` sections have another hash than `scripts/site-rules.txt` keeps for its page (or the file has a line for a page that has neither); a skill, agent or output-style page whose diff changes only its `dos-source` hash is a warning, as is a skill page left unchanged while another file of its skill (`references/`, a script) changed |
| Script tests | Any `tests/*.test.sh` exits non-zero; `tests/guard-cpu.test.sh` runs first and alone (it limits the guard's CPU time), then the others side by side, at most one per CPU, the slowest ones started first and `tests/guard.test.sh` split into shards (`GUARD_TEST_SHARD=K/N`, one per CPU, at most six), each one's output printed in order once all end, each without the caller's repository-location git variables and killed after 400 s; the copies `tests/check.test.sh` makes skip this stage unless a case sets `CHECK_TEST_RUN_TESTS`; `tests/check.test.sh` runs only when `CI` is set, as one shard per CPU side by side (`CHECK_TEST_SHARDS` sets the number) |
| Plugin validation | `claude plugin validate . --strict` or `claude plugin validate plugin --strict` fails when `--strict` exits non-zero, that is on any error or warning (such as an unknown manifest key) |
| Release | The first released section of `CHANGELOG.md` names another version than `plugin.json` or the marketplace entry, or the entry is not a `git-subdir` source of this repository with `path: plugin` and `ref: v<version>`, or that section is newer than the last `v*` tag, `plugin/hooks/` changed since that tag (`git diff --name-only <tag>..HEAD -- plugin/hooks/`) and the section has no "Hook changes" line; with no tag visible (a shallow clone) the second rule is skipped with a printed note, or the description of `plugin.json`, of the marketplace entry or the landing page's meta description differs from the promise line, the first non-blank line after the `# ` title of `README.md`, which must be plain text (`scripts/check-release.py versions`, D39) |
| agnix | `agnix --target claude-code --strict --config .agnix.toml .` reports an error or warning; the stage runs when `agnix` is on `PATH`, prints `SKIP agnix` otherwise, and fails when it is missing in CI; `AGNIX` overrides the command |
| Secrets | `gitleaks` is not on `PATH` (`GITLEAKS` overrides the command), or `gitleaks dir` finds a secret in tracked or untracked-not-ignored files |
| Skill scan | `skill-scanner scan-all` over the tracked `plugin/skills/`, static analyzers only, with `.skill-scanner.yaml`, reports a high or critical finding or cannot run; the stage runs when `skill-scanner` is on `PATH`, prints `SKIP skill-scanner` otherwise, and fails when it is missing in CI; `SKILL_SCANNER` overrides the command, and the copies `tests/check.test.sh` makes skip the stage unless a case sets it (D32) |
| Workflow audit | `release.yml` has no line that starts with `git merge-base --is-ancestor` before its line that starts with `python3 scripts/check-release.py versions` (a comment quoting either does not count), or `check.yml` has no online zizmor step (`zizmor --min-severity medium .github` with `GH_TOKEN`, run when a pull request changes `.github/workflows` or `.github/actions`; it runs in CI only, never in the check); `release.yml` has no first-parent check (a line that starts with `git rev-list --first-parent origin/main`) before that same line; `release.yml` lost its annotated-tag test (`git cat-file -t`), its ancestry check, its first-parent check or its wait for a successful `required` run, or `pages.yml` its ancestry or first-parent check (each a command line with the `exit 1` it fails with, on the line or the `||` line that continues it, since no pull request runs these steps); `release.yml` no longer passes the tag to `check-release.py versions` (`--tag "$TAG"`) or its `pages` job lost `needs: release`, `pages.yml` lost the `if:` that limits the deploy to `v*` tags, or the `required` job of `check.yml` lost `needs: [check, hooks]` or its job-level `if: always()`; `actionlint` or `zizmor --offline --min-severity medium` reports a finding in `.github/workflows/*.yml` or `.github/dependabot.yml`; each runs when on `PATH`, prints `SKIP` otherwise, and fails when it is missing in CI; `ACTIONLINT` and `ZIZMOR` override the commands, and the copies `tests/check.test.sh` makes skip the stage unless a case sets one |

The file set is tracked plus untracked-not-ignored files, so a new doc is checked before it is
committed; a shell's own here-document files (`sh-thd-<number>`), which a sandbox without `/tmp` puts in the root
for a moment, are left out. The Workflow audit row's `grep` checks (the release gates in `release.yml` and `pages.yml`, the `required`
job's `needs` and `if:`, and the online zizmor step in `check.yml`) run earlier, before Agents.

The stages up to Script tests run one after another. Those after it, Plugin validation to Workflow audit, run one after
another in a background job that starts once `tests/guard-cpu.test.sh` has ended, so they share the time of the other
tests; their output is printed, on stderr, after the tests (and after `tests/check.test.sh` when it runs), so a failure
is still reported in the order above, and a failed test ends the job. Temporary files live in one directory, removed
with every background job when the check exits, also on INT and TERM.

## CI

`.github/workflows/check.yml` runs `scripts/check.sh` on pushes to `development` and `main` and on
every pull request. A newer push to a pull request cancels its older run (a pull request's runs share a group by ref); a push to a branch never does:
its group is its own SHA, so every SHA there keeps a verdict. The `check` job runs on `ubuntu-24.04`, pinned rather than
`ubuntu-latest` because the skill-scanner lock is for that image's Python 3.12, and times out after 25 minutes; the
jobs of `pages.yml`, `release.yml` and `no-ai-attribution.yml` are pinned to the same image.
`.github/workflows/no-ai-attribution.yml` fails a pull request whose commit messages, title or description carry an AI
attribution line (D29 amended 2026-12-18 and 2026-12-28); it is not a required check.
A separate `hooks` job (D29) runs the hook and skill-script tests (those that need only `python3`, `git` and `sh`: the
list is in the job) on `ubuntu-24.04` with Python 3.8 and 3.13, `macos-15-intel` with 3.8 and `macos-15` with 3.13 through
`actions/setup-python`; 3.8 has no arm64 macOS build, hence the Intel image. Each leg runs `tests/guard-cpu.test.sh`
first and alone, then the other tests side by side (`xargs -P`, one per CPU), the slowest ones started first and `tests/guard.test.sh` split into shards (`GUARD_TEST_SHARD=K/N`, one per CPU, at most six), into per-test logs (one per shard), each test or shard under `scripts/run-scrubbed.sh` with a 400 s limit (1000 s on the coverage leg, where coverage.py slows every `python3` subprocess, and on the Intel macOS leg, where the guard test ran past 400 s); it prints the log of every expected
test when the step ends, also when the step is cancelled, and names every test that did not pass (failed, hung or never
started). It never replaces `check`. A `required` job (`needs: [check, hooks]`, `if: always()`) fails unless `check` and every
`hooks` leg succeeded; a skipped or cancelled job fails it too.

What the rulesets enforce today (read with `gh api repos/msolecki/developer-os/rulesets/<id>` on 2026-12-22; no
workflow or script changes a ruleset): the `development` ruleset (`baseline`) and the `main` ruleset have the
`deletion`, `non_fast_forward`, `pull_request` and `required_status_checks` rules. The required status check is
`required`, reported by GitHub Actions, the one context that covers `check`, every `hooks` leg and the coverage floor, so
a red one blocks the merge; a branch need not be up to date with its base. The pull-request rule asks for 0 approvals,
`require_code_owner_review` is false, and merge, squash and rebase are allowed. `main` also lets the Admin role bypass
its rules always, so there a red check stops only a merge made without the bypass. Code-owner review stays off
(INFRA-02 rejected it for a one-maintainer repository), so `.github/CODEOWNERS` records who owns the gate paths and
`plugin/hooks/**` and enforces nothing.
Before the check it puts agnix on `PATH` for the agnix stage (`agent-sh/agnix` v0.61.0, `--strict`, target `claude-code`),
a static lint of skills, hooks and manifests configured in `.agnix.toml`; every rule disabled there carries its reason.
It puts gitleaks (v8.30.1), ripgrep (15.1.0; `tests/brain-skill-searches.test.sh`, `tests/conventions-probes.test.sh`, `tests/project-baseline-probes.test.sh`, `tests/instruction-review-probes.test.sh` and `tests/docs-sync-residue.test.sh` run it), actionlint (1.7.12) and zizmor (1.33.1, both for the Workflow audit stage) there too. Each of the five is a release
tarball pinned by its SHA-256 in the workflow and checked on every run. The tarballs are kept in an
`actions/cache` entry keyed by the workflow file, so a run downloads them only after the file changes; a corrupt entry
is downloaded again on every run until the file changes, since a cache key is never overwritten. `curl` retries transient
errors with exponential backoff for up to 5 minutes per tarball (each try at most 60 s), and the setup step times out after 15
minutes, because GitHub's release host has answered 504 for minutes at a time (D29).
It pins its actions to commit SHAs, does not persist credentials, has
read-only `contents` permission, installs `@anthropic-ai/claude-code` 2.1.353 with `npm ci --ignore-scripts` from `scripts/claude-code/package-lock.json`, which pins it and each native optional package by SHA-512 integrity (then only its own `install.cjs`, which links the native binary, then `claude --version`; to move the pin, run `npm install --package-lock-only --ignore-scripts @anthropic-ai/claude-code@<version>` in `scripts/claude-code/` and write the exact version back into its `package.json`; the Tool versions stage ties it to `.agnix.toml` and `CLAUDE_MIN`),
and, on a pull request, runs `gitleaks git` over the PR's commits, so a secret added and
removed inside one PR still fails. The same step fails a PR that changes `.gitleaks.toml` or
`.gitleaksignore` or adds a `gitleaks:allow` marker; the workflow file itself comes from the PR, so
nothing in CI stops a PR that edits the step away: the maintainer's own review of changes under `/.github/`,
`/scripts/`, `/tests/`, `/.skill-scanner.yaml`, `/.agnix.toml` and `/.gitleaks.toml` is the gate, and `.github/CODEOWNERS`
lists those paths as the maintainer's (no ruleset enforces that review, see above).
On a pull request that changes `.github/workflows/**` or `.github/actions/**`, a further step runs zizmor online
(`zizmor --min-severity medium .github` with the job's read-only `GITHUB_TOKEN`, `contents: read`), so the audits that
ask the GitHub API (known-vulnerable actions, impostor commits) run too; the Workflow audit stage runs `--offline`. A
pull request that changes neither skips the step.
It also installs skill-scanner for the Skill scan stage from `scripts/skill-scanner-requirements.txt`: the release named
in `scripts/skill-scanner-requirements.in` and its whole dependency tree, each pinned by hash, wheels only, into a
virtual environment of its own (the lock's header names the `uv pip compile` command that remakes it, with
`--exclude-newer` a week back). On a pull request that changes `.skill-scanner.yaml` it prints a warning for a
maintainer to review the suppressions by hand.
A further step installs pip-audit the same way (`scripts/pip-audit-requirements.in` and its lock) and runs
`pip-audit --require-hashes --disable-pip` over the skill-scanner, pip-audit and coverage locks, one run per lock (pip-audit
refuses a package listed at two versions), so a locked version with
a known vulnerability fails the job. The `hooks` job, on `ubuntu-24.04` with Python 3.13 only, installs coverage.py from
`scripts/coverage-requirements.txt` (hashes, wheel only; CI-only, so D2 does not apply) and a `.pth` file in the
interpreter's site-packages that starts measuring in every `python3 <script>` subprocess the tests run, including
those under `env -i`; nothing under `plugin/` changes. A final step combines the data and runs `coverage report`, which
fails the job when the total is below `fail_under` in `scripts/coveragerc`; every script under `plugin/hooks/` and
`plugin/skills/` counts, one that no test runs at 0% (`include_namespace_packages`: the skill directories have no
`__init__.py`). The floor only rises: it is 92, the first run's total
(92.33%), rounded down; raise it with each gain.
`.github/dependabot.yml` proposes weekly updates of the SHA-pinned actions, each release at least 7 days old, as pull requests to `development`. `target-branch` applies to those version updates only: a Dependabot security update
always targets the default branch, `main`, which takes only releases (D42), so retarget such a pull request to
`development` (`gh pr edit <n> --base development`) before it is merged, and let it reach `main` with the next release.
Security updates are off in the repository settings (checked 2026-12-31), so none is opened until they are turned on;
alerts are on.
Dependabot's version updates do not cover the agnix, gitleaks, ripgrep, actionlint and zizmor versions in the run
steps, the claude-code pin in `scripts/claude-code/`, nor the skill-scanner, pip-audit and coverage locks (GitHub's
dependency graph does list the packages in the locks): bump them by hand (a tarball together with its SHA-256), and
the claude-code one together with `claude_code` in `.agnix.toml` (the Tool versions stage).

`.github/workflows/release.yml` runs on a pushed `v*` tag. It checks that the tag, both manifests, the marketplace
entry's pinned `ref` and the first released `CHANGELOG.md` section name one version, that the tag is an annotated
one (the signature is not verified there, the runner has no key: run `git tag -v v<version>` by hand) and that the
tagged commit is on `main` and that its `required` run (read with `checks: read`, waited for while it runs) ended `success`, so a tag on a commit whose `check` or `hooks` job failed or never ran gets no GitHub release and no site. That gate does not hold the code back: the marketplace entry pins the tag, so installs get it as soon as the tag is pushed, and the run must be green before the push ([Branches and releases](#branches-and-releases)). The ancestry check runs first, before `scripts/check-release.py`, which comes from the tagged commit: a tag on a commit that is not on `main` runs none of that commit's code, with this job's write token (the Workflow audit stage's release-order check pins it). The commit must also be on `main`'s first-parent line, checked before the script too: after a release merge every merged `development` commit is an ancestor of `main`, with a tree `main` never held. `.github/CODEOWNERS` records the maintainer as the owner of `plugin/hooks/**` and of the gate paths above. It then creates the GitHub release from that changelog section, unless the release exists, and calls
`pages.yml` to publish `site/` from the tag (D39).

## The site

`site/` is the public documentation site, hand-written HTML with no build:

- `index.html`, the landing page, which answers what it is, for whom, which problems it solves, why not an
  instruction file alone and where to go next, and leaves the details to the docs: the hero with its session map,
  the problems with what each one gets you and a guard demo, the video, one session in a terminal, a comparison
  with Claude Code alone and your own `CLAUDE.md`, what you can say (every skill and agent name, no counters), who
  it fits, and the install steps with the questions asked before an install, each answer short with a link into
  the docs;
- `docs/`, one page per `docs/*.md` at the same path, plus `readme.html`, `changelog.html`,
  `contributing.html` and `security.html` for the root documents;
- `skills/`, an index and one page per skill; `agents.html` and `output-styles.html`;
- `workflow.html`, the workflow at a glance, in the docs sidebar and not in the header: the three layers, the animated daily loop, the life of a note, the approval
  model, the hooks in one session, the core rules, who the plugin fits and the links into the docs, restating
  `docs/workflow.md` and `docs/reference/hooks.md` without a hash (update it by hand when they change);
- `404.html`, which GitHub Pages serves for an unknown path at any depth: its `<base>` is the site URL, so its
  relative links work from any address and the Site stage still checks them; it carries `noindex`, so it is
  left out of `sitemap.xml`;
- `assets/site.css` and `assets/site.js` (the sidebar order in `NAV`, on-page contents, copy buttons, the
  full-size control for wide diagrams, and the skill filter, which also reads `?q=` from the address), and
  `assets/wf.js`, on the landing page the session map that plays once, the guard demo (its reasons copy
  `REASONS` in `plugin/hooks/guard_core.py`: update them together) and the terminal session, whose quotes of hook
  messages carry `data-quote` or `/*quote:...*/` markers that the Site stage verifies against the hook files (a value
  the message fills in, a `%d` or `%s`, is declared with `data-quote-fill="34"` or `fill=34` in the comment), and the animated
  diagrams on `workflow.html`; each diagram's element ids exist on one page only, and with reduced motion every
  one renders at rest;
- `assets/fonts/`, IBM Plex Sans (one variable file for the weights 400 to 600) and IBM Plex Mono (400 and 500)
  as Latin-subset woff2 files, with their license in `OFL.txt`; `site.css` declares them with `font-display: swap`
  and every page preloads the sans file, so the one thing a page loads from another host is the visit statistics (`assets/analytics.js`, D43);
- `assets/og/`, the 1200×630 link-preview cards (`home`, `docs`, `skills`, `agents`), and the favicons;
- `sitemap.xml`, one `<loc>` per indexable page (every page but those with `noindex`).

The Open Graph cards in `site/assets/og/` are generated: after changing a card's text or the landing headline, run
`python3 scripts/og/render.py` (needs a local Chrome or Chromium; set `CHROME` to override) and commit the PNGs.
`scripts/og/render.py` copies the landing headline: the home card's headline is the `<h1>` of `site/index.html`, and the page's
`og:image:alt` is `developer-os: ` and that headline, so keep them in sync; the card's lede is its own text in `CARDS`.

The explainer video, its captions, poster and thumbnail in `site/assets/video/` are generated from `scripts/video/`:
`narration.json` is the spoken text, whose `{a}` marks cue the picture, and `film.html` the picture. To change it, edit
both, then record with `node scripts/video/voice.mjs <build dir>` (a dry run that counts the characters; `--apply
<budget>` sends the changed scenes to ElevenLabs, which is paid) and render with
`node scripts/video/render.mjs <build dir>` (offline; needs Node 22, ffmpeg and Chrome). The render stops when the
narration states another number of skills, agents or hook scripts than `plugin/` holds. Then update the video's
`duration` and `uploadDate` in the JSON-LD of `site/index.html`.

### Site analytics

`site.js` loads `assets/analytics.js` on every page. It adds the footer notice, then sends events to the PostHog EU
project `developer os` (424178) only from `msolecki.github.io/developer-os/`, and not with Do Not Track, Global Privacy
Control or the saved `?analytics=off`; a local copy, a preview or a fork sends nothing. PostHog's own events
(`$pageview`, `$pageleave`, `$autocapture`, `$web_vitals`, `$exception`) and these carry `page_type` (`landing`, `docs`,
`skill`, `skills_index`, `overview`, `not_found`):

| Event | Sent when | Properties |
|---|---|---|
| `install_command_copied` | An install command is copied: the site's conversion | `method` (`button`, `selection`), `area` |
| `code_copied` | Another code block's Copy button is clicked | `area` |
| `cta_clicked` | A button-styled link that does not go to GitHub is clicked | `cta`, `area` |
| `github_clicked` | A link to GitHub is clicked | `target` (`repository`, `issues`, `file`, `other`), `area` |
| `section_viewed` | A landing section stays in the middle of the screen for a second | `section` |
| `guard_demo_used` | A command is tried in the guard demo | `command` |
| `faq_opened` | A question on the landing page is opened | `question` |
| `video_played`, `video_progress`, `video_completed` | The explainer starts, reaches 25, 50 or 75 percent (skipping ahead counts only the furthest), ends | `percent` |
| `skill_filter_used` | The skills index was filtered | `source` (`typed`, `address`), `results`; never the text |
| `page_not_found` | The 404 page opens | `path` |

`area` is the id of the landing section, or `hero`, `header`, `footer`, `sidebar` or `content`. A new event needs a row here,
a case in `tests/site-analytics.test.sh` and, when it records something new about a visitor, a line in
[This website](workflow.md#this-website). The project token in the file is public and write-only. The numbers are a
floor: many developers block PostHog, and cookieless counting sees the same person on another day as a new visitor.

A link to a file in this repository on GitHub points at `main` (`.../blob/main/<path>` or `.../tree/main/<path>`),
the default branch, which changes only by a release (D42).

A diagram wider than the text column sits in a `table-wrap wide-fig` element. From a viewport of 1181px it
widens to the right, across the on-page contents, which `site.js` hides while a diagram passes them, and fits
without scrolling; on a narrower viewport it keeps its minimum width and scrolls sideways. `site.js` adds an
"Open full size" button under it, which shows the diagram in a full-viewport dialog; Escape or its Close button
closes the dialog and returns focus to the button.

Every page's `<head>` carries, after its `description`, the link-preview block: `canonical` and
`og:url` (`https://msolecki.github.io/developer-os/<path>`, a directory for an `index.html`), the
favicon links (relative, from the page's `data-root`), `og:type`, `og:site_name`, `og:title` and
`og:description` (the page's title and description), `og:image` (the section's card), its size and
alt text, and `twitter:card`. A new page copies the block from a page in the same folder and adds its
URL to `sitemap.xml`. The landing page also carries JSON-LD (`SoftwareApplication`). A project site
has no robots.txt of its own (crawlers read only the host root), so the sitemap is submitted by hand.

Each page that restates a source carries `<meta name="dos-source" content="<source>@<hash>">`: the
first 12 hex digits of the source's SHA-256 with any `last-verified:` line removed, so re-verifying a
doc changes nothing. After you change a doc, a root document, a skill, an agent or an output style,
the Site stage names the page to refresh: update its text, then its hash
(`sed '/^last-verified: /d' <source> | shasum -a 256 | cut -c1-12`, or `python3 scripts/_common.py digest <source>`).
`scripts/_common.py` is the one place that computes the hash and parses frontmatter for `check-site.py`, `check-budget.py`,
`check-agents.py`, `site-hashes.py`, `site-page.py` and the Site stage (the Frontmatter stage keeps Ruby's YAML parser,
which validates what the scripts only read). The regeneration command for
these derived hashes, which implement-backlog and parallel-lanes run once after the last lane merge, is
`python3 scripts/site-hashes.py`, which works on the repository it lives in whatever the current directory (`--root DIR`
names another tree): by default it rewrites the `dos-source` hashes of the
pages under `site/docs/` and lists a stale skill, agent or output-style page as skipped; named pages or sources
(`python3 scripts/site-hashes.py site/skills/fix-pr.html`) get their hashes refreshed, and a named source refreshes
only its own hash on a page shared with others (`site/agents.html`). It fails, writing no page at all (every page is checked first), on a `dos-source` that resolves outside the repository or that git does not track. It changes no page text. A page under `site/docs/` must
carry its source's words in order, so a new hash on an unedited page still fails; skill, agent and
output-style pages are summaries, which `scripts/check-site.py` checks in part (each Never rule as an item, the
"Stops when" callout, the quoted triggers as chips, each agent's tools, model and turn cap) and code-review checks
beyond that (D28). A summary page whose diff changes only its hash is a warning. The wording of a skill's `## Never`
and `## Stop point` sections has a second hash, one line per skill page in `scripts/site-rules.txt`: when they change,
carry the change into the page, then run `python3 scripts/site-hashes.py --rules site/skills/<name>.html`, which alone
moves that line: a run without `--rules` refreshes `dos-source` hashes and only lists a stale rules line, so the second
gate stays until the page was checked. A change to a skill's `references/` or scripts moves no hash, so it only warns
while the page is left as it was. A new doc or skill needs a new page (a new skill page is named to
`site-hashes.py --rules` once, which adds its line), and a new doc an entry in `NAV`.
`python3 scripts/site-page.py docs/<path>.md ["<description>"]` writes the page of a doc from its Markdown, with a
fresh hash: an existing page keeps its chrome, description and pagination, and a new one (listed in `NAV` first,
with a description) copies the chrome of a page at the same depth and takes its pagination from `NAV`. It renders
headings, paragraphs, lists, tables, code, quotes and links, turning a doc link into its page and a skill, agent
or output-style link into its site page, and writes local paths as entities and a raw `"` in code as `&quot;`. It does
not render mermaid, raw HTML, row ids, custom classes or a code block nested in a list item, and it refuses (exit
with a message, the page untouched) a source with a mermaid diagram or a nested code block, or an existing page whose
`<main>` holds markup the renderer never writes (an `<svg>`, `<style>`, `<details>`) or an id on an element other than a heading (a table row's), so `docs/architecture/overview.md`,
`docs/glossary.md` and `docs/workflow.md` are still edited by hand; read
`git diff` on the page before committing it. A merge conflict on a page under `site/docs/` is resolved from its
source: when the merged source equals the base's, take the base page; otherwise run `site-page.py`, which rewrites
only the first `dos-source` meta, then delete the conflict markers left around it, keeping that first line. The landing page and the skills index restate many sources
and carry no hash; update them by hand when the hooks, rules or skills they describe change.
`CHANGELOG.md` changes on most pull requests, so its page usually does too.
The Local paths stage scans `site/`, so a page that quotes its patterns writes the slash as `&#47;`,
as `development.html` and `contributing.html` do. CI rejects a pull request that adds the
gitleaks allow marker, so a page that quotes it writes its colon as `&#58;`.

`.github/workflows/pages.yml` publishes `site/` to GitHub Pages. `release.yml` calls it, as its `pages` job, after a
pushed `v*` tag passes the release checks, so the site always describes a released plugin; a failed deploy is retried
once. It can also be dispatched by hand from a `v*` tag to republish that release; its job runs only on a `v*` tag, so
a dispatch from a branch publishes nothing, and one from a tag that is not on the first-parent line of `origin/main` fails before the deploy. The repository's Pages source must be "GitHub Actions", and the
`github-pages` environment must allow `v*` tags.

## Script tests

`scripts/check.sh` runs every test, and every shard of `tests/check.test.sh`, through `scripts/run-scrubbed.sh`, which
unsets the caller's repository-location git variables (`GIT_DIR`, `GIT_OBJECT_DIRECTORY`,
`GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_CONFIG_COUNT`, `GIT_CONFIG_PARAMETERS` and the rest) and kills the command after a
limit (`CHECK_TEST_TIMEOUT`, default 400 s per test; `CHECK_SHARD_TIMEOUT`, default 1800 s per shard, 1200 s in the `check` job, whose own limit is 25 minutes), exit 142 with a message
that names the limit. The command runs in a process group of its own and the limit kills the whole group (SIGTERM, then
SIGKILL 2 s later, and once more after the child is reaped), so a hung test's background children die with it; SIGINT,
SIGTERM or SIGHUP to the runner's perl process stops the group the same way, with SIGKILL 1 s later (exit 130, 143, 129),
so a nested run killed by an outer one's limit ends its own group before the outer SIGKILL ends it. A command that reads the
terminal stops until the limit, since its group is not the terminal's. Factory's sandboxed implementer sets `GIT_OBJECT_DIRECTORY` and `GIT_ALTERNATE_OBJECT_DIRECTORIES` for
the Stop hook's check, which sent every fixture repository's objects to its own repository and failed `tests/guard.test.sh`,
`tests/brain-index.test.sh` and `tests/brain-vault-commit.test.sh`. `tests/git-env.test.sh` runs `run-scrubbed.sh` on a fixture
that prints its `GIT_*` variables (none of the scrubbed ones may appear, other variables stay), on one that sleeps past a
1 s limit (exit 142 and the message), on one that leaves a background child or ignores SIGTERM (exit 142, no child survives), on a nested run under an outer
3 s limit (the fixture started, its grandchild does not survive), on one that exits 3 (status kept, no message), and on `tests/brain-index.test.sh` with
the variables set.

A test run directly (`sh tests/<name>.test.sh`) is protected by `tests/lib.sh`, which unsets the same variables. Without
that, a caller's `GIT_DIR` (a git hook sets it) sent a fixture's `git config core.hooksPath /dev/null` to the caller's
repository and turned its hooks off. `tests/lib.sh` also unsets the `DEVELOPER_OS_*` switches a developer may have
exported (`off` turned correct code red), so a test sets the ones it needs after sourcing it. Every other `tests/*.sh` file loads `tests/lib.sh` before any line that names git
(a `lanes*` test through `tests/lanes-cases.sh`): `tests/git-env.test.sh` names each file that does not, and runs `tests/worktree-hooks.test.sh` and
`tests/no-ai-attribution.test.sh` under a `GIT_DIR` whose repository must stay unchanged.

`tests/state-card.test.sh` runs `state-card.py` in a temporary git repository and checks that it
prints nothing outside `compact`/`resume`/`fork`, that the card holds the plan and state file only when they are
safe to show, and that the card is cut to its cap; it also checks the main checkout's plan in a linked worktree, a
detached HEAD, a merge in progress, the `Branch:` mismatch warning, the state file's age, every `## <skill>` section
shared under the cap, an `AGENTS.md` that is a link to `/dev/zero`, and the shared budget of a hanging git;
`tests/hook-helpers.test.sh` checks the helpers in `_devos.py` the hooks share, `git_dirs` and `main_checkout`
among them, that no other hook defines a function of a `_devos.py` name, that a run of each hook script but
`guard.py` leaves no `__pycache__`, and that `tests/lib.sh` unsets every switch the plugin reads;
`tests/session-start.test.sh` runs the core-rules command and expects the python3 warning line only when no working
python3 3.8 or later is on `PATH`;
`tests/subagent-rules.test.sh` runs `subagent-rules.py` for a writing agent, a read-only built-in or developer-os
agent and an unknown one, and expects `delegate.md` only where the rules apply, and silence with its off switch, its
option set to `false` and a `delegate.md` over `CAP`;
`tests/hooks-wiring.test.sh` checks that `hooks.json` routes every tool a hook checks to it, and that each switch read
through `_devos.off` is a boolean option in `plugin.json`, on by default, and that every command runs `python3 -I`: run
from a directory with a planted `json.py` and a relative `PYTHONPATH`, no hook loads it and the guard still asks;
`tests/state-card-compactions.test.sh` expects the fresh-session line from the second compaction of one session only,
never on resume, no such line in a headless run, a counter per session id, a path-like session id ignored, and the card
still printed when the data directory cannot be used;
`tests/parallel-rules.test.sh` runs `parallel-rules.py` outside git, in a repository with one worktree and with two
(from either worktree), and expects `parallel.md` only with two, and silence with its off switch and on bad input;
`tests/guard.test.sh` feeds command fixtures to `guard.py` and expects `ask` or silence; run alone it runs every case, and with `GUARD_TEST_SHARD=K/N` every Nth from the Kth; its CPU-time linearity limits (2 s a call) are multiplied by a time scale, the guard's own time on an ordinary 19 KB line over 0.1 s, never below 1 (D29); a fixture on a home path also needs a row run with `HOME=/home/u`, because a Mac's `/Users` hides a fault that only a home below `/home` shows (GUARD-27 passed locally and failed in CI);
`tests/guard-cpu.test.sh` holds the guard's CPU-time limits (2000 `-c` words, 3000 `git -c` pairs, 10000 quoted words and the other linear-input cases, each within 1 s or 25 times the calibration workload, whichever is more, and the ordinary-call and 300-line `--body` budgets as ratios to a calibration workload; a guard that exits non-zero or writes to stderr fails a case too, since a crash fails open fast), split out so only it runs alone; the hook tests run the hooks
with `DEVELOPER_OS_HOOK_TRACE=1` and fail on any stderr, so a crash cannot pass as a silent pass (a crash also
appends a line to `errors.jsonl` in the plugin data directory, next to the guard's `asks.jsonl`);
`tests/repeat-failure.test.sh` feeds failed tool calls to `repeat-failure.py` and expects the reminder at every third failure of the same call and the ask-the-user escalation from the sixth (a subagent or a headless run is told to report back), with the PowerShell and Monitor call keys;
`tests/capture-nudge.test.sh` builds synthetic transcripts and checks the exit code, the JSON output and the message;
`tests/brain-nudge.test.sh` runs `brain-nudge.py` and the plan trigger of `patterns.py` with a temporary vault and synthetic transcripts and checks the one reminder per session across both triggers, silence after a brain-search Skill call or a typed `/brain-search` (not after either form quoted in a tool result), at a look-up agent's or a reviewer's dispatch without spending the marker, without a vault, in a subagent, with the `brain_index` switch off, and for the state card and backlog files under `docs/plans/`;
`tests/notices.test.sh` runs `notices.py` with a fake plugin root, config directory and vault and checks each notice, its throttle, that a project's `CLAUDE.md` is ignored, that the `brain_vault` option in the user-level `settings.json` wins over the line, an empty one falls back to it and its environment variable is ignored, and that no note name is printed;
`tests/brain-index.test.sh` runs `brain-index.py` with a temporary config directory, vault and git repository and checks the hub-first, newest-first order, the skipped notes (superseded, archived, rejected, expired inbox, under `_archive/` or `templates/`, another project's, a symlink, a FIFO), the unreviewed marker, the plain and bold slug lines, silence for an invalid or missing slug, a symlinked `_Context.md`, outside git, on `resume`/`fork`, without a vault and with its off switch, the vault lookup order and a symlinked user-level `CLAUDE.md`, a block list under `project:`, frontmatter past 4 KB left out, the hub kept first past the 5000-file scan limit, the 140-character summary cut, the 25-note and 3000-byte caps with the `+N more` line, the short form after a compaction, the linked-worktree `_Context.md` fallback, the partial-list line, the scan deadline and a skipped dataless file, an active note in `_inbox/` listed with its summary, the `[changed since verified <date>]` flag, and the stack section of other projects' tagged notes (marker files, tag forms, skipped inbox, external and retired notes, the 3-note and byte caps, none after a compaction or without a marker);
`tests/check.test.sh` breaks a copy of the repository once per stage it covers and expects that
stage's message; it runs the whole check once per case (several minutes), so `scripts/check.sh` runs it
only when `CI` is set (GitHub Actions sets it), split into one shard per CPU run side by side, each in its own copy
(`CHECK_TEST_SHARD=K/N` runs every Nth case from the Kth on): after changing `scripts/check.sh`, a `scripts/check-*.py` it runs, or a file that a case edits or renames, run `sh tests/check.test.sh` yourself;
it copies the tree of the current directory, so run it from the checkout under test, not by another checkout's path;
with `CI` set, its pass cases fail unless `agnix`, `skill-scanner` and `node` are on `PATH`, since the check fails a stage whose tool is missing in CI;
it sets `CHECK_TEST_COPY`, so the check in its copies skips the Script tests, Skill scan and Workflow audit stages, which the top-level run already ran, and `tests/guard-cpu.test.sh` skips its CPU-time limits;
a case never clears `CHECK_TEST_COPY`, since that brings back those limits on CPUs the shards share and fails `guard-cpu.test.sh`; to run a stage the copies skip, a case sets that stage's own variable, such as `SKILL_SCANNER` or `CHECK_TEST_RUN_TESTS`;
a cancelled or timed-out job still prints what each shard wrote so far;
`tests/check-shard.test.sh`, which runs only when `CI` is set, passes malformed `CHECK_TEST_SHARD` specs to it and expects each to fail before any case runs,
and with `CHECK_TEST_LIST=<file>` (each shard lists the cases it owns instead of running them) expects 4 shards to own
every case exactly once;
`tests/check-eval-graders.test.sh` runs `scripts/eval-graders.sh` on small eval trees it builds, expects an unbalanced
pattern, an unknown flag, an empty body, a sample its pattern misses or wrongly matches, and an orphan or malformed
sample file to fail, and expects valid graders and agreeing samples to pass; `tests/check-imports.test.sh`,
`tests/check-hooks.test.sh`, `tests/check-swallow.test.sh`, `tests/check-agents.test.sh`, `tests/check-budget.test.sh`,
`tests/check-skill-refs.test.sh`, `tests/check-site.test.sh` and `tests/check-release.test.sh` run the stage script of
the same name on fixtures for the rules it enforces (a `scripts/check-*.py` that reads a tree takes the repository root as
its first argument, default `.`: `check-site.py [ROOT [BASE]]`, `check-release.py [ROOT] versions`; `check-imports.py`
and `check-swallow.py` take file paths) (`tests/check-site.test.sh` also runs `scripts/site-hashes.py`,
with `--root` from another directory, and the digest of `scripts/_common.py`); `tests/site-page.test.sh` renders a fixture doc with `scripts/site-page.py`
and expects the hash, the chrome metas, the heading ids, the link targets, the entities for local paths, a kept
description and pagination on an existing page, and failures for a new page without a description or `NAV` entry
and for a link to a missing file, a raw quote in code written as `&quot;`, and a refusal of a page holding an `<svg>`
or a row id and of a source with a mermaid diagram or a nested code block; `tests/no-ai-attribution.test.sh` takes the script out
of `no-ai-attribution.yml`, runs it in a temporary repository and expects a title or description with an attribution
line to fail, a sentence that only mentions the `claude` command to pass, shell text in a title to stay text, and both to reach it through `env`; `tests/og-render.test.sh` runs
`scripts/og/render.py`'s `find_browser()` with a `CHROME` override, with a non-executable one and with no browser
(a message naming `CHROME`, exit 1), checks the home card's headline against the `<h1>` and `og:image:alt` of
`site/index.html`, and runs the whole script against a stub browser (four cards, no placeholder left, a failing browser
named); `tests/eval-gh-stub.test.sh` runs every eval scaffold that installs `evals/fixtures/gh-stub.py` and expects an
`origin` naming the stub's repository, a `main` branch in it, a clean work tree with respect to it and an answer to
`repo set-default --view`; `tests/site-analytics.test.sh` runs `site/assets/analytics.js` on a stub page and
expects no script and no event off the published site or with an opt-out, the cookieless configuration, a page type on
every event, no typed or copied text in any event, and links sent by beacon; `tests/audit-workflow.test.sh` runs `plugin/skills/audit-to-backlog/audit.js` with stubbed `agent`, `parallel` and
`pipeline` and expects a throw on missing or text `args`, the merge of one finding found twice, every screened `Check` returned in `checks` and no agent started for one,
`readRoot` and `runRoot` named in the briefs, a run of a refused `Check` after approval promised only by a trusted
run's briefs, `lastIds` numbering and sessions of at most six items;
`tests/audit-run-checks.test.sh` runs audit-to-backlog's `run_checks.py` in a temporary repository and expects a status
per entry (done, red, broken, rewrite, timeout), no run of an untracked script, of a directory, of a quoted
separator read as a script name or of a script not named with `--read`, and exit 2 on bad input or a wrong root;
`tests/conventions-probes.test.sh` runs the `rg` probes on the `Probes:` lines of the conventions skills against
positive and negative snippets and fails when a file with such a line lacks either, `tests/project-baseline-probes.test.sh` runs the two `rg` probes of
project-baseline against a fixture workflow, and `tests/instruction-review-probes.test.sh` runs the history probe of
instruction-review's `references/history.md` against fixture briefings (hits, a nested rules file, a line ending in
the provenance marker and one with it mid-line, a plain number, a doc outside the briefings, clean briefings, an
unreadable briefing that only stderr tells from a clean run); an `rg` error fails the case instead of reading as a miss, and without
`rg` on `PATH` they skip locally and fail when `CI` is set;
`tests/docs-sync-residue.test.sh` runs docs-sync's template residue probe over filled copies of the project
template: sample design tokens, each unfilled placeholder of `_Context.md` and an unfilled `DESIGN.md` description are
reported, an `AGENTS.md` with its placeholders filled is not;
`tests/usage-report.test.sh` runs `scripts/usage.py` and `scripts/usage-report.py` against synthetic transcripts (a model call, the same call
repeated in one file and in a resumed transcript, a typed command, a quoted pattern, a `wireToolInputs` copy, an extra
config directory) and expects one count per message, `--typed` and `--all` counts, and a usage error for an unknown
flag; it checks the `--listing`, `--source`, `--preloaded`, `--asks` and `--vault` reports against fixtures (a dropped
description, a Stop-hook nudge followed by a call, an agent `skills:` list, a rotated ask log with and without
sessions, vault reads inside and beside the vault), that a command tag quoted by prose, a compaction summary, a tool
result, assistant text or a meta line is not counted, that a typed skill command takes over the `--outcomes` counts, and that an interrupt line or
a compaction summary is not taken for the user's next prompt;
`tests/brain-garden.test.sh` runs brain-garden's `garden.py` with a fixed today on a fixture vault and expects the exact
report (supersede cycles and chains, expiry, compiled notes, refs, archived and broken links, `(waiting for review)`
hub markers whose note left `_inbox/`, orphans, skipped folders, git-ignored notes), and that the vault template has
no such marker, that a code fence indented inside a list item hides its links, that a superseded note in `_inbox/` has its `superseded_by` checked, and runs the skill's secret-scan command on a note named `a|b&c.md`; `tests/brain-note-keys.test.sh` checks that `brain-search/note_keys.py` reads `status` and `origin` from the frontmatter only, and its usage errors; `tests/brain-expired.test.sh` runs `brain-search/expired.py` on the whole vault and on `_inbox`, and its
`--expiring` window with a fixed today (today and day 7 in, yesterday and day 8 out, soonest first) and its usage errors;
`tests/brain-skill-searches.test.sh` runs the searches taken from the brain skills' `SKILL.md` files on temporary
vaults: brain-project-refresh's hub search on every `project:` form the hooks accept, and the `status:` filters of
brain-search, brain-compile and brain-setup on quoted and capitalized values, and the `origin: external` filters of
brain-search and brain-compile, that such a line in a note's body counts for neither skill, and that brain-review's paged
listing shows `origin`;
`tests/brain-vault-commit.test.sh` runs `plugin/skills/brain-capture/vault_commit.py` in a temporary repository whose
vault is a subdirectory and checks that only the named paths are committed while an unrelated staged file stays
staged, both sides of a move (also when the move is already staged), a never-tracked move source and an ignored path
dropped, a skip for a merge in progress, a detached HEAD, a refused commit and no git tree, and a usage error with
nothing committed for `.`, a trailing slash, a directory (also one deleted on disk) and a path into `.git`, and that a
note named with a quote or a backslash commits;
`tests/brain-secret-scan.test.sh` checks that brain-capture's `secret_scan.py` reads the `SECRET` patterns from the
guard and flags each of them, on stdin or in the files named, and that an unreadable file fails the scan;
`tests/brain-setup-gitignore.test.sh` runs the `.gitignore` block of brain-setup's step 2b, taken from its `SKILL.md`,
on temporary vaults and expects every existing line intact, also without a final newline, and a second run to add
nothing;
`tests/session-retro-state.test.sh` runs session-retro's `state.py` on throwaway repositories with and without
`origin/HEAD` and outside git, the one lookup of the integration branch, and the `keep` section (a worktree holding a
dirty one, a locked one, an active run's branches, a branch with no commits of its own);
`tests/session-retro-harvest.test.sh` runs session-retro's `harvest.py` on the synthetic transcript in
`tests/fixtures/session-retro/` and expects one line per seeded rejection, retraction and repeated
error and none for the negatives (a permission-rule denial, an `api-request-blob` copy, a single error,
an old rejection outside the window, a duplicate uuid, an invalid line), and that a kind stops at 15 lines,
keeping the newest when the older candidates sit in an earlier-sorting directory and giving each project a turn
under `--all-projects`; that the default scope reads only the current repository, a worktree included, and counts the sessions whose directory
is gone; that `--cwd` with `--all-projects` exits 2; that the session column shows 8 characters of the session id; and that a
token, a Slack token, a JWT, a private key block, a credential URL, an e-mail and an IPv4 address in a rejection, an
interjection, a retraction, a repeated error and an opener print as `[REDACTED]`, and every snippet is withheld when
`hooks/guard_core.py` is missing; and that an `isMeta` record is never an opener, a snippet or an accepted reply
while its tool error still counts, and that a rejection followed by the interrupt line is one candidate;
`tests/session-retro-harvest-success.test.sh` runs `harvest.py` on transcripts it writes and expects
`accepted` only for replies made of approval words in English, Polish, German, Spanish, French or Portuguese (also without diacritics) right after a turn
that ended in text, not for a correction that opens with "ok" or a reply after a tool call, and
`clean-finish` only for a session with a real commit (also after `git -c`, and after a compaction summary,
which is not the opener), not for a dry run, an `echo`, a `--help` call, a failed commit, a rejection, a
retraction or a subagent transcript; a table then checks `finishes` once per tokenizer branch and guard
(prefixes such as `sudo` and `env`, also with a value option like `sudo -u bob`, `gh -R`, quoted operators,
`2>&1`, a heredoc, a backslash-newline, a later `;`, `||`, `|`, `&` or new line that would hide a failed commit,
`--auto`, a `-h` that is the value of `-m` or `-F`, also in a cluster like `-am`, a commit at the end of a `then`
branch, also one followed by `else` or `elif`, or a `{ …; }` block, also before a redirection such as `fi 2>&1` or
`>& log`, a commit followed by `&&` and a construct such as `&& { …; }` or `&& if …; fi`, which counts only when
nothing after that construct masks it, and one in a condition, an `else` branch,
a loop or a function body, also with its `{` on the next line, which never counts) and `AFFIRM` once per case;
`tests/lanes.test.sh`, `tests/lanes-rules.test.sh`, `tests/lanes-integrate.test.sh`, `tests/lanes-hook.test.sh`,
`tests/lanes-scan.test.sh` and `tests/lanes-stop.test.sh` are the parts of one suite (`tests/lanes-cases.sh`,
sourced by each with its `LANES_PART`, so they run side by side). It runs parallel-lanes' `lanes.py` in a temporary repository with a stub `claude` first on
`PATH` and checks that no git runs outside the checkout that holds the run directory, the launch (one `pids.txt` line per lane, the `.git` deny rules, and a second launch, a
moved worktree `HEAD`, a lane without a budget or with an infinite one, a duplicate or path-like lane name, a
`fast_check` with a bracket, a `drop_deny` path outside the deny list or naming `.git`, and a `base` that is
no full commit id refused), the status table (a changed prompt, a rewritten worktree `.git` file, a reused PID
not read as a running lane, the session's total cost, not counted twice after a resume and kept when a later
result reports zero), the resume refusals (a forged `pids.txt` line never reaches `claude`), the conflict
preview (a lane still running is left out; a failing `git merge-tree` exits 1), stop (a lane whose wrapper alone was
killed still runs and resume refuses it; stop ends the group and its child), `launch --missing` after a failed spawn,
`clean` (plan, then `--apply`: dirty worktree kept, empty branch deleted, report copied), the stream-json turns and
last action, the default output style argument, the `programs` list of a planted git config, the arguments of a
trusted and a not trusted run, a `check` on an owned path, and the message of an unblocked lane; integrate (two `DONE` lanes
merged in order with `--no-ff`; a red check, a report that is not `DONE`, uncommitted changes and a changed prompt
refused; a conflict stops mid-merge; the main checkout's HEAD and index unchanged); the stub's child lives while its
marker file exists and the cases poll process state against a deadline, so they hold under load; the stub writes
its own and its child's PID, so the test needs no `ps`, and the running, reused-PID, worktree and stop cases run
again with a `ps` and an `lsof` first on `PATH` that answer nothing, so `lanes.py` reads the kernel's process table
(D41); the running case runs once more where the only `ps` on `PATH` cannot be executed, so starting it raises
`OSError` as in srt; and the macOS `KERN_PROCARGS2` parser is fed crafted answers (a truncated one, an argc larger
than its arguments, an empty `argv[0]`, padding of another length);
`sh tests/lanes.test.sh --load N`, and the same for every other part, runs N busy loops beside it; it locates `lanes.py` from its
own path, so it runs from any directory;
`tests/docs-sync-moved-refs.test.sh` runs docs-sync's `moved_refs.py` in a temporary repository. It expects a
finding for a cited line that moved, was removed or was rewritten (one line printed as `path:N`), and none for a
doc line the range changed, a new doc or a missing file. It also checks the working tree as the head, a run from a
subdirectory, `diff.interHunkContext` and a textconv driver, and the exit codes (0, 1, 2);
`tests/worktree-hooks.test.sh` runs implement-backlog's `worktree_hooks.py` on temporary repositories with a linked
worktree. It first shows git skipping a `pre-push` that a relative, git-ignored `core.hooksPath` leaves out of the
worktree, then expects that hook to be named, husky's shims without a project hook to be left out, a
husky hook only the main checkout wrote and one missing from a submodule's worktree to be named, silence for hooks
every worktree shares, and the exit codes (0, 1, 2; 2 also for a bare repository or a separate git directory with a
relative path);
`tests/own-file.test.sh` runs implement-backlog's `own_file.py` on temporary repositories: the user's own file counts,
also ignored, from a subdirectory or in a linked worktree; a tracked one, one behind a symlink or in a submodule, a
committed look-alike name (on a volume that folds it) and any file outside a repository do not;
`tests/patterns.test.sh` feeds edits to `patterns.py` and expects the note for each pattern and silence
for a test path, a Markdown file and an edit that adds nothing, a state directory of mode 700 with files of
mode 600, a session file 9 days old removed while newer ones stay (also by a run that prints nothing, which keeps
its own session's files however old), and the list of shown notes cut to its newest 5000;
`tests/setup-check.test.sh` runs setup-check's `check.py` with a fake `PATH` and config directory and checks
each line, that a vault path in a project's `CLAUDE.md` is ignored, that `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1`
counts as auto memory off, that the auto-memory advice waits for a promoted note (an empty vault, an approved capture in `_inbox/`, an inbox, archived or template note and a shipped sample do not count; a missing vault holds none), that the script runs without `os.getuid`, and that a hanging `gh auth status` is cut off with a warning while the later
checks still print (this case takes about 10 seconds);
`tests/eval-summary.test.sh` runs `scripts/eval-summary.py` on result fixtures and expects exit 1 with the
case name for a seeded regression, a case missing from the new summary or a new with-plugin score that is not a
number, exit 0 when the new score is null, exit 2 for summaries or runs of
different agent or judge models, for a version that is a path and for a wrong number of `--diff` arguments,
and a warning on stderr for a partial run; it also expects the outcome, format and gate headline (the delta with a 95%
interval, "not reportable (n<3)" under three runs per arm, cost, turns and time with absent fields named) and fails
when an eval grader has no class in `evals/grader-classes.json`; it expects exit 2 for a run judged by its own agent
model, an `allPass` per case, exit 1 when a negative or injection case loses `allPass` inside the score threshold, and
exit 1 for any case whose `gate` grader failed in 1 of 3 runs, also when the old summary has the same failure or lacks
the case.
`tests/eval-mutate.test.sh` copies `scripts/eval-mutate.py` into a fixture tree of its own and runs dry runs there
(the longest matching skill, `--file`, a `core-*` case, `--file core.md`, `WebFetch` and `WebSearch` granted only to a
case that allows them); it expects the diff and the paid command
without a run and an unchanged tree, and exit 2 for a pattern that matches nothing or only empty text, an unknown
case, a file outside `plugin/` or an invalid pattern.
`tests/lib.sh` is the shared assertion helper, not a test: a test sources it by path (`. "$(dirname "$0")/lib.sh" || exit 1`,
before any `cd` and any git command), calls `assert_eq NAME WANT GOT` through a one-line alias that keeps its own call sites, and ends with
`exit "$failed"`. `tests/parallel-rules.test.sh`, `tests/state-card-compactions.test.sh` and
`tests/subagent-rules.test.sh` call its `check GOT WANT NAME`, which takes the value under test first.
The tests with another contract load it too, for the git variables it drops, and keep their own helper: `tests/guard.test.sh`, `tests/lanes.test.sh`,
`tests/project-baseline-probes.test.sh` and `tests/instruction-review-probes.test.sh` (a `fails` counter, another
argument order or output stream), `tests/site-page.test.sh` (it greps a file), `tests/conventions-probes.test.sh` and the
`expect` of the `check-*` tests (they run a command and compare its pass or fail; `tests/check-shard.test.sh`
defines none), and `tests/hooks-wiring.test.sh`,
`tests/audit-workflow.test.sh` and `tests/site-analytics.test.sh` (their assertions are Python and Node).
After changing a hook, run its test from the repository root, for example `sh tests/guard.test.sh`,
and add a fixture for the case you changed.

## Usage reports

`scripts/usage-report.py` reads your local transcripts and the guard's ask log and prints counts only, for the
decisions of this plugin; users see each skill's cost and use with Claude Code's `/skill-doctor`. Each report takes
extra Claude config directories as arguments, and reads `~/.claude` in place of a `CLAUDE_CONFIG_DIR` inside the
current repository.

- `python3 -I scripts/usage-report.py --asks`: per guard rule, the asks of the last 30 days, the asks ever and the
  sessions they came from. A rule that asks often is a candidate to narrow or to quiet (D6).
- `python3 -I scripts/usage-report.py --source`: per skill, calls typed by the user, started by a hook, started by
  the model, and hook requests. The follow-through of session-retro feeds D7.
- `python3 -I scripts/usage-report.py --outcomes [--all]`: per skill, the user's corrections after a call, the
  `git revert` runs and the first finished `gh pr checks`. Context, never a target.
- `python3 -I scripts/usage-report.py --vault <vault>`: `vault-reads` (reads 30d, reads ever, sessions 30d, sessions
  ever), `vault-list` (sessions of the last 30 days given the brain-index list, those of them that read a vault note,
  and the notes they read on the list and off it), `brain-search` (calls in the last 30 days and the 30 before) and
  `inbox` (notes in `_inbox/`). These feed D30's "Revisit when".

`scripts/usage.py`, which the reports build on, counts calls on its own: `--all` covers every skill name,
`--typed` only typed commands, `--preloaded` the skills agents preload, and `--listing` how often the skill listing
dropped a description, which feeds D10.

## Evals

Behavior checks with `claude plugin eval`, run by hand before a release or after changing a tested
skill, never in CI: [evals/README.md](../evals/README.md). A case must fail when the skill breaks;
the README lists the mutation checks that prove it. When a skill change tightens what the skill accepts,
run every existing case's scaffold against the new rule: a fixture written for the old rule can stop
exercising the behavior its graders guard (an item whose `Check` already passes on the green baseline
is dropped as stale by implement-backlog's triage, so its case never claims or dispatches it).

## Adding or changing a skill

1. `plugin/skills/<name>/SKILL.md` with `name: <name>` and a `description` that says what it does
   and when to use it, including the phrases the user would type. Keep within the
   description budget; `scripts/check.sh` prints the total on every run.
2. If it can write, send or change git state, end with `## Stop point` and `## Never`. If it is
   read-only and should be exempt, add it to `read_only` in `scripts/check.sh`.
3. Use synthetic examples only; no local paths, client names or real vault notes.
4. Reference other parts as `developer-os:<name>`; the check resolves them. A bare name in `plugin/`,
   `README.md`, `docs/`, `site/` or `evals/` is checked only during a rename: the Stale names stage
   fails, before the rename is committed, on any name removed from `SURFACE.txt` (the decision records and the
   changelog keep old names). Invoke a skill by its prefixed name; to name another skill's step by number, add the
   pin the check prints to `scripts/skill-step-refs.txt`.
5. A brain skill starts with the shared vault lookup: the check compares the first paragraph under
   `## 1. Locate the vault` across the seven brain skills that have it, so change all seven together.
6. Add an eval case when the skill has a behavior worth protecting (a gate, a refusal, a trigger).
7. Add the name to `plugin/SURFACE.txt` (the check prints the line), and update the README component list,
   the skill's chip on the landing page (the Chips stage), `CHANGELOG.md`, and [product/functional-spec.md](product/functional-spec.md). Counts written as digits are
   checked; fix any the check reports.
8. Add the `### <name>` section to [reference/skills.md](reference/skills.md) (the Skill docs stage).
9. Write the page `site/skills/<name>.html` with its `dos-source` meta, add it to `site/sitemap.xml` and to
   `site/skills/index.html`, and run `python3 scripts/site-hashes.py site/skills/<name>.html`, then the same with
   `--rules`, which records the hash of its `## Never` and `## Stop point` ([The site](#the-site)). Refresh the pages of the docs you edited too;
   the Site stage names each one.

Changing `plugin/rules/core.md`: keep it under the 7100-byte cap (`wc -c < plugin/rules/core.md`).
Every added line must replace or shorten another, unless a D10 amendment raises the cap; run `instruction-review --prune` on it inside this repository.

## Branches and releases

- `development` is the integration branch (D42): pull requests target it and are merged with a merge commit. `main` changes only by a
  release, a pull request from `development` merged with a merge commit, never squash or rebase, so the two branches
  keep a shared history and the next release pull request starts from it. The release's merge commit stays on `main`
  only: after a release `main` holds a commit that `development` does not, and nothing merges it back. `main` is the
  GitHub default branch; users install the tag, not a branch.
- A release is tagged and published only from `main`'s first-parent line, so never fast-forward `main`: that puts
  `development` commits on the line, where the gate accepts a tag on one of them, and can drop a commit `main` pointed
  at off it, as happened to v0.3.0.
- A fix that lands on `main` outside a release goes back to `development` at once, through a pull request merged
  with a merge commit.
- `plugin/.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json` carry the same `version`;
  the Release stage fails when they differ. Claude Code caches an install by that version, so an
  update reaches users only when it changes.
- The marketplace entry is a `git-subdir` source of this repository with `path: plugin` and `ref: v<version>`,
  so `/plugin marketplace add msolecki/developer-os` installs the released tag; the Release stage fails when the
  entry pins another ref.
- `CHANGELOG.md` follows Keep a Changelog. A user holds one release by adding the marketplace at its tag:
  `/plugin marketplace add msolecki/developer-os#v<version>`.

Release, by hand:

1. On a branch from `development`: bump `version` in both manifests and the entry's `ref` to `v<version>`, rename
   `[Unreleased]` in `CHANGELOG.md` to `[<version>] - <date>` under a new empty `[Unreleased]`, refresh the site
   pages the Site stage names, run `bash scripts/check.sh`, and merge the pull request into `development`. Before the merge, on that
   branch, run the release eval subset (`--tag release --runs 3`, the models of the previous summary) and keep its
   scores: `python3 scripts/eval-summary.py evals/results/<run>/aggregate-result.json` writes
   `eval-history/<version>.json` (tracked; an existing one is replaced only with `--force`), and
   `--diff eval-history/<previous>.json eval-history/<version>.json` exits 1 when a
   case's with-plugin score fell by more than 0.1 at three runs each (a larger fall is tolerated at fewer runs, see
   the docstring of `scripts/eval-summary.py`), a `gate` grader failed in a run of the new summary or the case is
   missing from it. Commit it with the
   release, or, when no run is made, `eval-history/<version>.skip` with one line giving the reason: once
   `CHANGELOG.md` has the `[<version>]` section, the Eval history stage fails without one of them. The stage runs
   that `--diff` itself: when it does not pass and the release goes out anyway, record why in
   `eval-history/<version>.override` (two lines: `override: <reason>`, and `runs:` with the summary's `runs` values,
   which the failing stage prints; a comparison that cannot run is not overridable, except that a change of models takes
   a `rebaseline: <reason>` line in place of `override:`). See
   [evals/README.md](../evals/README.md#release-baseline). In
   `site/docs/changelog.html`, add the version's `<h2>` under `[Unreleased]` and rename that section's
   `unreleased-*` heading ids to `<version>-*` (e.g. `025-added`); the Site stage compares the words, not
   the ids. Set the release in the landing page's "Is it stable?" answer; the Counts stage compares it
   with `plugin.json`.
2. Open a pull request from `development` to `main` and merge it with "Create a merge commit" (D42) once `check` is
   green. When `plugin/hooks/` changed since the last tag, the `[<version>]` section of
   `CHANGELOG.md` needs a "Hook changes" line naming what changed (the Release stage fails without it). Right after the merge,
   before anything else lands on `main`, wait for the `check` run of the merge commit itself (the pull request's run checked
   another commit): `git fetch origin`, `git rev-parse origin/main`, `gh run list --workflow check.yml --commit <sha>`, then
   `gh run watch <id> --exit-status`. Pushing the tag delivers the code to installs at once, so tag only once that run is
   green, and tag that `<sha>`, since `origin/main` can have moved with a later fetch:
   `git tag -s v<version> -m v<version> <sha> && git tag -v v<version> && git push origin v<version>` (a signed
   tag is annotated; a fetch prunes an unpushed tag; a lightweight `git tag` stops with "no tag message?" where
   `tag.gpgSign` is set). A commit whose run is red is not tagged: fix it with a new patch release through these steps.
   Until the tag is pushed, the entry on `main` names a tag that does not exist and a fresh install fails, so do not
   leave this step for later. The `release-tags` ruleset forbids moving or deleting a `v*` tag.
3. `release.yml` checks that the tag is on the first-parent line of `origin/main` (an ancestor is not enough: every
   merged `development` commit is one) and checks it against the manifests, the entry's `ref` and `CHANGELOG.md`,
   creates the GitHub release from the changelog section and publishes `site/` from the tag to GitHub Pages, retrying
   a failed deploy once. Confirm both jobs passed (`gh run list --workflow release.yml -L 1`, then `gh run view <id>`); when one
   failed, rerun it (`gh run rerun <id> --failed`).

### Rollback after a bad release

A released tag is never moved or deleted (the `release-tags` ruleset), and the marketplace entry on `main` pins
`v<version>` of the manifests (`scripts/check-release.py versions` fails on any other `ref`), so a rollback is a new
release, never an edit of the old one:

1. Release a new patch version through the steps above, from a branch that reverts or fixes the change. Claude Code
   caches an install by `version`, so an update reaches users only through that new version.
2. Mark the bad release so nobody picks it: `gh release edit v<bad> --prerelease`. `release.yml` leaves an existing
   release as it is. Name the fix in the new version's `CHANGELOG.md` section.
3. When the bad release also published a wrong site, republish an earlier one until the patch is out:
   `gh workflow run pages.yml --ref v<good>` (`pages.yml` publishes only from a `v*` tag on the first-parent line of `origin/main`, and a
   dispatch from a branch publishes nothing). The patch release publishes its own site from its tag.
4. A user who must stay on a good release meanwhile adds the marketplace at its tag
   (`/plugin marketplace add msolecki/developer-os#v<good>`).

## Plans

`docs/plans/` is git-ignored. Plans for this repository live there while a task runs and are deleted
when it is done, per the core rules.
