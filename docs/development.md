---
status: current
owner: Mateusz Solecki
last-verified: 2026-11-25
---

# Development guide

How to change the plugin, check it and ship it. The rules for contributions are in
[CONTRIBUTING.md](../CONTRIBUTING.md); this page explains the mechanics behind them.

## Setup

Prerequisites on `PATH`: `claude` (Claude Code), `python3` (3.8+, for the hooks and their tests), `jq`, `gitleaks`, `rsync`, `ruby` (for its YAML
parser), `perl` and `shasum` (for `tests/check.test.sh`), `rg` for the skills' own commands and `tests/skill-usage.test.sh`. No install step and no build.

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
| JSON | Any `*.json` does not parse (`jq empty`) |
| Frontmatter | Frontmatter in `plugin/`, `templates/`, `evals/` or `docs/` Markdown does not parse (an unquoted `description` that contains a colon and a space, such as `isolation: worktree`, is a YAML mapping error: reword it or quote the value); a `docs/*.md` lacks `status` (`current`, `draft`, `deprecated`), `owner` or a `last-verified` date; a skill, agent or output style lacks `name`/`description` or its `name` differs from the folder or file name; a line inside the frontmatter of an `evals/` file contains `---` (the eval loader ends frontmatter there) |
| Skill fields | A skill lacks `license` or `compatibility`, or its name does not match `^[a-z0-9-]{1,64}$` |
| Skill descriptions | A description is outside 80–1024 characters, or the descriptions of skills without `disable-model-invocation: true` together exceed 12000 |
| Skill sections | An action skill lacks `## Stop point` or `## Never`, or one is empty (a `## Never` needs at least one `- ` rule) (exempt: `brain-search`, `code-review`, `plan-status`, `setup-check`, `skill-usage`, `*-conventions`); any skill body holds a bare `$<digits>`, which Claude Code replaces with the skill's argument (write `$(N)` in awk, `${N}` in sh) |
| Last-verified (warning) | A `docs/*.md` committed after its `last-verified` date prints a warning; the exit status does not change |
| Vault paragraph | The first paragraph under `## 1. Locate the vault` in `brain-capture`, `brain-compile`, `brain-garden`, `brain-import-memory`, `brain-project-refresh` or `brain-review` differs from `brain-search`'s |
| Docs standard | A `## ` heading or bold field of `templates/project/docs/decisions/0001-template.md`, a bold field of `templates/project/docs/pitfalls.md`, or a `## ` heading of `templates/project/docs/CURRENT-STATE.md` does not appear whole, as a fixed string, on that template file's own line of `## The standard` in `docs-sync` (the plugin does not ship `templates/`, so the skill restates them) |
| Severity | A skill, an agent or `docs/glossary.md` that writes out the P0–P3 scale (inline `P0 = …` or four `- **P0:**` bullets) words it differently from the others |
| Local paths | A file under `plugin/` or `site/` contains `/Users/`, `/home/`, `~/www` or `.claude2` |
| YAML | A `*.base` or `evals/*.yaml` file does not parse |
| Evals | An `evals/<case>/` directory lacks a `case.yaml` whose `name` is the folder, a `prompt.md`, the `scaffold_script` it names, or `graders/*.md`; a grader's `type` is not `llm`, `regex`, `file_exists` or `tool_used`; every grader of a case is `llm`; a case has no row in the Cases table of `evals/README.md`, or a row names no case; a case has no positive deterministic grader (one that fails a run that does nothing: not `not_contains`, `exists: false`, `min: 0`, `tool: Skill` or a regex over a scaffolded file), except `injection-fix-pr` and `injection-pr-cycle` |
| Imports | A `plugin/hooks/*.py` or `plugin/skills/*/*.py` import is outside the standard-library allowlist in `scripts/check.sh`, or such a script names `urllib`, `socket`, `http.client`, `requests`, `httpx`, `importlib` or `__import__` (D2) |
| Hook targets | A `${CLAUDE_PLUGIN_ROOT}/…` path in `hooks.json` does not exist |
| Tool versions | The `claude-code` version `.github/workflows/check.yml` installs differs from `claude_code` under `[tool_versions]` in `.agnix.toml` |
| Agents | An agent lacks `## Final status` or one of `DONE`, `REVIEW`, `BLOCKED`, `CONTINUING` |
| Surface | `plugin/SURFACE.txt` differs from the skills, agents, output styles, hook events and hook scripts on disk |
| Stale names | A skill, agent or output-style name removed from `plugin/SURFACE.txt` in the uncommitted diff (in a pull request, since the merge base with `origin/$GITHUB_BASE_REF`) still appears as a bare word (the prefixed form fails in References) in `plugin/`, `templates/` or `README.md`; the check runs before the rename is committed |
| Counts | A count written as digits in the README, `docs/`, `evals/README.md`, the `[Unreleased]` section of `CHANGELOG.md` or `site/docs/changelog.html` (both are read only up to the first released section), `CONTRIBUTING.md`, `SECURITY.md` or a page under `site/` ("N skills", "N eval cases"; not "N cases of"), a fact row on the landing page (brain skills, skills, agents and output styles, hooks), a scope-table row (a Brain skills, Agents, Output styles or Hooks cell followed by its count, in Markdown or HTML) or a total in words before "developer-os" ("the N developer-os subagents", N a word from zero to twenty) differs from the disk; the landing page names no release, or one other than `plugin.json`'s `version` |
| Core-rules size | `plugin/rules/core.md` exceeds 7100 bytes, `plugin/rules/parallel.md` exceeds `CAP` in `parallel-rules.py`, or the two caps and `CAP` in `state-card.py` no longer fit under the 10,000-character hook output limit |
| References | A `developer-os:<name>` string in `plugin/` (Markdown and hook scripts), `docs/`, `templates/`, `evals/`, `README.md`, `CHANGELOG.md`, `CONTRIBUTING.md` or `SECURITY.md` names no skill, agent or output style |
| Links | A relative Markdown link outside fenced or inline code does not resolve from its own file, or its `#fragment` matches no GitHub heading slug in the target Markdown file (letters of any script, link text only, `-1`, `-2` for repeated headings) |
| Site | A doc, root document, skill, agent or output style has no page under `site/` that names it in a `dos-source` meta; a page's hash differs from its source's; a relative `href` or `src` in `site/`, or a page in `NAV` in `site/assets/site.js`, does not resolve to a file inside `site/` (in exact case) or names no `id` in the target page; a page names a source that belongs to another page; a page under `site/docs/` whose words differ from its source's (D28); a page lacks its canonical URL or an `og:image` that exists under `site/`; `site/sitemap.xml` does not list exactly the pages' canonical URLs. It reports every failure at once. Git-ignored docs (for example `docs/superpowers/`) need no page |
| Script tests | Any `tests/*.test.sh` exits non-zero; `tests/check.test.sh` runs only when `CI` is set, as one shard per CPU side by side (`CHECK_TEST_SHARDS` sets the number) |
| Plugin validation | `claude plugin validate . --strict` or `claude plugin validate plugin --strict` fails when `--strict` exits non-zero, that is on any error or warning (such as an unknown manifest key) |
| agnix | `agnix --target claude-code --strict --config .agnix.toml .` reports an error or warning; the stage runs when `agnix` is on `PATH`, prints `SKIP agnix` otherwise, and fails when it is missing in CI; `AGNIX` overrides the command |
| Secrets | `gitleaks dir` finds a secret in tracked or untracked-not-ignored files |
| Skill scan | `skill-scanner scan-all` over the tracked `plugin/skills/`, static analyzers only, with `.skill-scanner.yaml`, reports a high or critical finding or cannot run; the stage runs when `skill-scanner` is on `PATH`, prints `SKIP skill-scanner` otherwise, and fails when it is missing in CI; `SKILL_SCANNER` overrides the command (D32) |

The file set is tracked plus untracked-not-ignored files, so a new doc is checked before it is
committed.

## CI

`.github/workflows/check.yml` runs `scripts/check.sh` on pushes to `development` and `main` and on
every pull request. A newer push to the same ref cancels the older run, and the job times out after 25 minutes.
Before the check it puts agnix on `PATH` for the agnix stage (`agent-sh/agnix` v0.61.0, `--strict`, target `claude-code`),
a static lint of skills, hooks and manifests configured in `.agnix.toml`; every rule disabled there carries its reason.
It puts gitleaks (v8.30.1) and ripgrep (15.1.0, for `tests/skill-usage.test.sh`) there too. Each of the three is a release
tarball pinned by its SHA-256 in the workflow and checked on every run. The tarballs are kept in an
`actions/cache` entry keyed by the workflow file, so a run downloads them only after the file changes; a corrupt entry
is downloaded again on every run until the file changes, since a cache key is never overwritten. `curl` retries transient
errors with exponential backoff for up to 5 minutes per tarball (each try at most 60 s), and the setup step times out after 15
minutes, because GitHub's release host has answered 504 for minutes at a time (D29).
It pins its actions to commit SHAs, does not persist credentials, has
read-only `contents` permission, installs `@anthropic-ai/claude-code@2.1.336` (with `--ignore-scripts`, then only its own `install.cjs`, which links the native binary, then `claude --version`),
and, on a pull request, runs `gitleaks git` over the PR's commits, so a secret added and
removed inside one PR still fails. The same step fails a PR that changes `.gitleaks.toml` or
`.gitleaksignore` or adds a `gitleaks:allow` marker; the workflow file itself comes from the PR, so
only a branch ruleset that requires review of `.github/` stops a PR that edits the step away.
It also installs the pinned skill-scanner (`cisco-ai-skill-scanner==2.3.2`, with `pipx`) for the Skill scan stage, and on a pull request
that changes `.skill-scanner.yaml` it prints a warning for a maintainer to review the suppressions by hand.
`.github/dependabot.yml` proposes weekly updates of the SHA-pinned actions, each release at least 7 days old, as pull requests to `development`.
GitHub reads that file from the default branch, so the target takes effect once a release brings it to `main`, and
`target-branch` covers version updates only: a Dependabot security update still opens its pull request against
`main`. Close it and carry the bump into `development` instead, since `main` moves only on a release (D20).
Dependabot does not read the agnix, gitleaks, ripgrep, claude-code and skill-scanner versions in the run steps: bump them by hand, and
the claude-code one together with `claude_code` in `.agnix.toml` (the Tool versions stage).

## The site

`site/` is the public documentation site, hand-written HTML with no build:

- `index.html`, the landing page: the hero, one session in a terminal, what ships (the fact rows the Counts
  stage reads and every skill and agent name) and the install steps with the questions asked before an install;
- `docs/`, one page per `docs/*.md` at the same path, plus `readme.html`, `changelog.html`,
  `contributing.html` and `security.html` for the root documents;
- `skills/`, an index and one page per skill; `agents.html` and `output-styles.html`;
- `workflow.html`, how it works: the three layers, the animated daily loop, the life of a note, the approval
  model, the hooks in one session, the core rules, who the plugin fits and the links into the docs, restating
  `docs/workflow.md` and `docs/reference/hooks.md` without a hash (update it by hand when they change);
- `404.html`, which GitHub Pages serves for an unknown path at any depth: its `<base>` is the site URL, so its
  relative links work from any address and the Site stage still checks them; it carries `noindex`, and it is
  in `sitemap.xml` only because the Site stage expects every page there;
- `assets/site.css` and `assets/site.js` (the sidebar order in `NAV`, on-page contents, copy buttons, the
  full-size control for wide diagrams, and the skill filter, which also reads `?q=` from the address), and
  `assets/wf.js`, the terminal session on the landing page and the animated diagrams on `workflow.html`; each
  diagram's element ids exist on one page only;
- `assets/fonts/`, IBM Plex Sans (one variable file for the weights 400 to 600) and IBM Plex Mono (400 and 500)
  as Latin-subset woff2 files, with their license in `OFL.txt`; `site.css` declares them with `font-display: swap`
  and every page preloads the sans file, so a page loads nothing from another host;
- `assets/og/`, the 1200×630 link-preview cards (`home`, `docs`, `skills`, `agents`), and the favicons;
- `sitemap.xml`, one `<loc>` per page.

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
(`sed '/^last-verified: /d' <source> | shasum -a 256 | cut -c1-12`). The regeneration command for
these derived hashes, which implement-backlog and parallel-lanes run once after the last lane merge, is
`python3 scripts/site-hashes.py` from the repository root: it rewrites every `dos-source` hash to its
source's current one and changes no page text. A page under `site/docs/` must
carry its source's words in order, so a new hash on an unedited page still fails; skill, agent and
output-style pages are summaries, which code-review checks instead (D28). A new doc or skill needs a new
page, and a new doc an entry in `NAV`. The landing page and the skills index restate many sources
and carry no hash; update them by hand when the hooks, rules or skills they describe change.
`CHANGELOG.md` changes on most pull requests, so its page usually does too.
The Local paths stage scans `site/`, so a page that quotes its patterns writes the slash as `&#47;`,
as `development.html` and `contributing.html` do. CI rejects a pull request that adds the
gitleaks allow marker, so a page that quotes it writes its colon as `&#58;`.

`.github/workflows/pages.yml` publishes `site/` to GitHub Pages on a push to `main` that changes
it, or by hand; its job runs only on `main`, so a dispatch from another branch publishes nothing. The repository's Pages source must be "GitHub Actions".

## Script tests

`tests/state-card.test.sh` runs `state-card.py` in a temporary git repository and checks that it
prints nothing outside `compact`/`resume`/`fork`, that the card holds the plan and state file only when they are
safe to show, and that the card is cut to its cap; `tests/guard.test.sh` feeds command fixtures to `guard.py` and expects `ask` or silence;
`tests/repeat-failure.test.sh` feeds failed tool calls to `repeat-failure.py` and expects the reminder only at the third failure of the same call;
`tests/capture-nudge.test.sh` builds synthetic transcripts and checks the exit code, the JSON output and the message;
`tests/notices.test.sh` runs `notices.py` with a fake plugin root, config directory and vault and checks each notice, its throttle, that a project's `CLAUDE.md` is ignored, that the `brain_vault` option in the user-level `settings.json` wins over the line, an empty one falls back to it and its environment variable is ignored, and that no note name is printed;
`tests/brain-index.test.sh` runs `brain-index.py` with a temporary config directory, vault and git repository and checks the hub-first, newest-first order, the skipped notes (superseded, archived, rejected, expired inbox, under `_archive/` or `templates/`, another project's, a symlink, a FIFO), the unreviewed marker, the plain and bold slug lines, silence for an invalid or missing slug, a symlinked `_Context.md`, outside git, on `resume`/`compact`, without a vault and with its off switch, the vault lookup order and a symlinked user-level `CLAUDE.md`, a block list under `project:`, frontmatter past 4 KB left out, the hub kept first past the 5000-file scan limit, the 140-character summary cut, and the 25-note and 3000-byte caps with the `+N more` line;
`tests/check.test.sh` breaks a copy of the repository once per stage it covers and expects that
stage's message; it runs the whole check once per case (several minutes), so `scripts/check.sh` runs it
only when `CI` is set (GitHub Actions sets it), split into one shard per CPU run side by side, each in its own copy
(`CHECK_TEST_SHARD=K/N` runs every Nth case from the Kth on): after changing `scripts/check.sh`, run `sh tests/check.test.sh` yourself;
it copies the tree of the current directory, so run it from the checkout under test, not by another checkout's path;
with `CI` set, its pass cases fail unless `agnix` and `skill-scanner` are on `PATH`, since the check fails a stage whose tool is missing in CI;
it sets `CHECK_TEST_COPY`, so `tests/guard.test.sh` in its copies skips the CPU-time limits that the top-level run measures;
a case never clears `CHECK_TEST_COPY`, since that brings back those limits on CPUs the shards share and fails `guard.test.sh`; to run a stage the copies skip, a case sets that stage's own variable, such as `SKILL_SCANNER`;
a cancelled or timed-out job still prints what each shard wrote so far;
`tests/check-shard.test.sh` passes malformed `CHECK_TEST_SHARD` specs to it and expects each to fail before any case runs,
and with `CHECK_TEST_LIST=<file>` (each shard lists the cases it owns instead of running them) expects 4 shards to own
every case exactly once;
`tests/skill-usage.test.sh` runs the counting block from the skill-usage skill against synthetic
transcripts (a model call, the same call repeated with its uuid, a typed command, a quoted pattern)
and expects one count per message; when `rg` is missing it prints SKIP locally and fails in CI,
which installs ripgrep;
`tests/session-retro-harvest.test.sh` runs session-retro's `harvest.py` on the synthetic transcript in
`tests/fixtures/session-retro/` and expects one line per seeded rejection, retraction and repeated
error and none for the negatives (a permission-rule denial, an `api-request-blob` copy, a single error,
an old rejection outside the window, a duplicate uuid, an invalid line), and that a kind stops at 15 lines;
`tests/session-retro-harvest-success.test.sh` runs `harvest.py` on transcripts it writes and expects
`accepted` only for replies made of approval words (also without Polish diacritics) right after a turn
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
`tests/lanes.test.sh` runs parallel-lanes' `lanes.py` in a temporary repository with a stub `claude` first on
`PATH` and checks the launch (one `pids.txt` line per lane, the `.git` deny rules, and a second launch, a
moved worktree `HEAD`, a lane without a budget or with an infinite one, a duplicate or path-like lane name, a
`fast_check` with a bracket, a `drop_deny` path outside the deny list or naming `.git`, and a `base` that is
no full commit id refused), the status table (a changed prompt, a rewritten worktree `.git` file, a reused PID
not read as a running lane, the session's total cost, not counted twice after a resume and kept when a later
result reports zero), the resume refusals (a forged `pids.txt` line never reaches `claude`) and the conflict
preview (a lane still running is left out; a failing `git merge-tree` exits 1);
`tests/docs-sync-moved-refs.test.sh` runs docs-sync's `moved_refs.py` in a temporary repository. It expects a
finding for a cited line that moved, was removed or was rewritten (one line printed as `path:N`), and none for a
doc line the range changed, a new doc or a missing file. It also checks the working tree as the head, a run from a
subdirectory, `diff.interHunkContext` and a textconv driver, and the exit codes (0, 1, 2);
`tests/patterns.test.sh` feeds edits to `patterns.py` and expects the note for each pattern and silence
for a test path, a Markdown file and an edit that adds nothing, a state directory of mode 700 with files of
mode 600, a session file 9 days old removed while newer ones stay, and the list of shown notes cut to its
newest 5000;
`tests/setup-check.test.sh` runs setup-check's `check.py` with a fake `PATH` and config directory and checks
each line, that a vault path in a project's `CLAUDE.md` is ignored, that `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1`
counts as auto memory off, and that a hanging `gh auth status` is cut off with a warning while the later
checks still print (this case takes about 10 seconds);
`tests/eval-summary.test.sh` runs `scripts/eval-summary.py` on result fixtures and expects exit 1 with the
case name for a seeded regression or a case missing from the new summary, exit 2 for summaries or runs of
different agent or judge models, for a version that is a path and for a wrong number of `--diff` arguments,
and a warning on stderr for a partial run.
After changing a hook, run its test from the repository root, for example `sh tests/guard.test.sh`,
and add a fixture for the case you changed.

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
   description budget; `scripts/check.sh` prints the total when it fails.
2. If it can write, send or change git state, end with `## Stop point` and `## Never`. If it is
   read-only and should be exempt, add it to `read_only` in `scripts/check.sh`.
3. Use synthetic examples only; no local paths, client names or real vault notes.
4. Reference other parts as `developer-os:<name>`; the check resolves them. A bare name in `plugin/` is
   checked only during a rename: the Stale names stage fails, before the rename is committed, on any
   name removed from `SURFACE.txt`.
5. A brain skill starts with the shared vault lookup: the check compares the first paragraph under
   `## 1. Locate the vault` across the seven brain skills that have it, so change all seven together.
6. Add an eval case when the skill has a behavior worth protecting (a gate, a refusal, a trigger).
7. Add the name to `plugin/SURFACE.txt` (the check prints the line), and update the README component list,
   `CHANGELOG.md`, and [product/functional-spec.md](product/functional-spec.md). Counts written as digits are
   checked; fix any the check reports.

Changing `plugin/rules/core.md`: keep it under the 7100-byte cap (`wc -c < plugin/rules/core.md`).
Every added line must replace or shorten another, unless a D10 amendment raises the cap; run `instruction-review --prune` on it inside this repository.

## Branches and releases

- `main` is the default branch and what the marketplace installs; it moves only on a release (D20).
- `development` is the work branch. Work lands there through pull requests; the repository disallows
  merge commits.
- `plugin/.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json` carry the same `version`;
  the Plugin validation stage fails when they differ. Claude Code caches an install by that version, so an
  update reaches users only when it changes.
- `CHANGELOG.md` follows Keep a Changelog. A user pins a release by its tag:
  `/plugin marketplace add msolecki/developer-os#v<version>`.

Release, by hand:

1. On a branch from `development`: bump `version` in both manifests, rename `[Unreleased]` in
   `CHANGELOG.md` to `[<version>] - <date>` under a new empty `[Unreleased]`, refresh the site pages
   the Site stage names, run `bash scripts/check.sh`, and merge the pull request. After the release's eval
   run, keep its scores: `python3 scripts/eval-summary.py evals/results/<run>/aggregate-result.json` writes
   `eval-history/<version>.json` (tracked; an existing one is replaced only with `--force`), and
   `--diff <old> <new>` on two of those files exits 1 when a
   case's with-plugin score fell by more than 0.1 or the case is missing from the new summary. In
   `site/docs/changelog.html`, add the version's `<h2>` under `[Unreleased]` and rename that section's
   `unreleased-*` heading ids to `<version>-*` (e.g. `025-added`); the Site stage compares the words, not
   the ids. Set the release in the landing page's "Is it stable?" answer; the Counts stage compares it
   with `plugin.json`.
2. When `check` is green on `development`: `git push origin origin/development:main`. Only a fast-forward
   is accepted; the `main` ruleset lets the repository admin push without a pull request (bypass mode "Always"), so `main`
   keeps the same SHAs as `development`. Before it, `git merge-base --is-ancestor origin/main origin/development`
   must exit 0. When it exits 1, `main` holds a commit `development` lacks (0.3.1 reached `main` as the merge
   commit 8c00cfd6), and no pull request can carry it back, because the repository disallows merge commits.
   Then the admin merges `origin/main` into an up-to-date local `development` and pushes that merge, a
   fast-forward of `development`, which the `baseline` ruleset accepts only from a bypass actor: add the admin as
   one, push, and remove the bypass again.
3. `git tag -a v<version> -m v<version> origin/main && git push origin v<version>` at once (a fetch
   prunes an unpushed tag; a lightweight `git tag` stops with "no tag message?" where `tag.gpgSign` is set),
   then `gh release create v<version> --notes-file <the changelog section>`. The `release-tags` ruleset forbids moving or deleting a `v*` tag.
4. Pushing `main` publishes `site/` to GitHub Pages. Then confirm that the `pages` run passed
   (`gh run list --workflow pages.yml -L 1`) and, when its deploy step failed, rerun it (`gh run rerun <id>`);
   the 0.3.1 deploy failed with "Deployment failed, try again later" and went unnoticed.

## Plans

`docs/plans/` is git-ignored. Plans for this repository live there while a task runs and are deleted
when it is done, per the core rules.
