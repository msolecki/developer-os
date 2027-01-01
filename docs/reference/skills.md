---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-31
---

# Skills reference

What each skill checks and how, one entry per skill, invoked as `/developer-os:<name>`. What a
skill may write, what needs your answer first and where it stops are in the
[functional specification](../product/functional-spec.md#2-skills); this page does not repeat them.
Each entry links its `SKILL.md`, which owns the exact steps: when the two disagree, the `SKILL.md`
wins and this page is a defect.

New to developer-os in a repository? Start with [project-init](#project-init): it runs the setup
and audit skills below in one pass.

## Setup and audit

### project-init

[Source](../../plugin/skills/project-init/SKILL.md). Adopts developer-os in a repository in one pass.

- **Stack:** reads the manifests and config on disk through one stack table shared with project-baseline
  ([stacks.md](../../plugin/skills/project-baseline/references/stacks.md): the ecosystems, their lockfiles,
  workspace markers, test files and outdated commands), plus `next.config.*`, the test runner, CI workflows,
  infrastructure code, API routes or handlers, a database and migrations, and a UI. It runs nothing to find them.
  In a workspace it reports a `Workspaces:` line and probes each package against its own stack; a language or web
  framework with no probe references file gets `No probes for: <name>` (of the frameworks, only Next.js has one).
- **Which skills apply:** project-baseline and docs-sync always; instruction-review when a
  `CLAUDE.md`/`AGENTS.md` exists; each conventions skill when its stack is present (typescript:
  `tsconfig.json` or `*.ts`; web-framework: a web framework dependency (`next`, `nuxt`, `@sveltejs/kit`,
  `@remix-run/*`, `express`, `django`, `fastapi`, `flask`, `rails`, `laravel/framework`); testing: test files;
  error-handling: server or library code in any language; monitoring: metric, alert, log or SLO definitions, health endpoints, or the infrastructure code that declares them;
  defensive-coding: external input, authentication, money, concurrency,
  persistence or error paths).
  comments-conventions is never audited, since it governs only comments an agent adds;
  deploy-checklist is never run, since it runs the project's gates and belongs to a release.
- **Process skills:** runs project-baseline, docs-sync and instruction-review up to their reports
  and collects their items instead of asking their questions one by one.
- **The project's own conventions:** before any audit it reads the linter, formatter and test
  config, the test layout and three representative modules, and proposes
  `docs/reference/conventions.md` as one numbered item: each rule the code follows consistently, with
  the `file:line` it came from. A rule seen once is a question; a convention the project already
  documents wins over a skill rule and is reported as `deliberate`.
- **Conventions audit:** for each applicable conventions skill, one probe per rule (`rg` or a
  config read, for example `"strict": true`, empty `catch {}`, date fixtures without `Z`, mock
  factories that do not spread the original module, a `/health` handler that queries the
  database; for Python, Go and PHP, a bare `except:`, a discarded `err`, an empty `catch` and the
  like, from `references/<lang>.md` beside the error-handling and testing skills). Judgment rules (function size, composition) are sampled: at most five `file:line`
  cases per rule plus the total. Unsure is a question, not a finding; findings are verified as in
  audit-to-backlog, except that no `Check` that executes repository code is run. Findings become `CONV-NN`
  backlog items with a `Check` that fails while the violation is there. With the Agent tool and two or
  more conventions skills or several packages, the probe sweeps go to parallel `developer-os:scout` agents (at most six
  per message, in further batches until every pair is probed), which
  return `file:line` matches; the session judges and rates, and its verifiers take the `verifier_model` option.
- **Backlog paths:** without a `Backlog:` line and default files, the report asks question `P`
  (the defaults, or paths you name), and the `Backlog:` line is a numbered item like the rest. No
  backlog item or `Backlog:` line is written before the answer.
- **Vault project slug:** with a vault configured and no valid `Vault project slug:` line, the report
  asks question `S` with a proposed slug (the rule of brain-setup step 3a). "All" does not answer it.
- **Plugin for teammates:** when `.claude/settings.json` lacks developer-os's `extraKnownMarketplaces` entry, its
  `enabledPlugins` entry or both, a `[settings]` item adds what is missing and keeps every other key. A plugin entry set
  to `false` is a choice: nothing is proposed.
- **Scaffold:** of the plugin's project template (`plugin/project-template/`), only `CLAUDE.md` and
  `.gitignore` are copied. Those the repository lacks become one `[scaffold]` item naming each file and the
  lines the `.gitignore` copy keeps and leaves out (`!TODO.md` or `!TODO-done.md` for a path already
  ignored, `docs/plans/` when `[local]` is proposed). After approval it copies them one at a time, never
  overwriting a file that exists. A file another item creates is left to that item. `AGENTS.md`,
  `_Context.md`, `docs/index.md`, the content docs and `DESIGN.md` are docs-sync's, filled from the code, and
  a `BASE` item for a file docs-sync creates is dropped.
- **Local plans:** when `git check-ignore -q docs/plans/x` fails, a `[local]` item appends `docs/plans/`
  to the repository's untracked `.git/info/exclude` after approval, so plans never reach a commit. That item
  is the only one for ignoring `docs/plans/`: it covers docs-sync's state file too, so docs-sync's
  `.gitignore` item keeps only its other lines.
- **Deliberate choices:** a practice the project's `AGENTS.md`, `docs/pitfalls.md` or decision
  records reject on purpose is reported as `deliberate`, never proposed; a P0 or P1 finding against
  one is asked as a conflict question instead.
- **Plans and conflicts:** every collected item is matched against the plan files in the planning
  location (`docs/plans/` unless the instructions name another) and the backlog, as audit-to-backlog
  does: each is labelled `new` or `extends <ref>`, and one a plan already covers is left out. Two items
  from different skills that ask for opposite end states of the same code, or an item that
  contradicts a plan step, become one conflict question `D<n>` with sides A and B, never two
  numbered items that "all" could accept together.
- **Outdated probe:** one that project-baseline marks "ask first" is not run and not asked about mid-run; the
  report lists it as `probe not run: <command>`, and it runs only when you ask afterwards.
- **Output:** the stack, which skills applied, one numbered list across all of them, one
  A/B/C question, `P` and `S` when they apply, and a `D<n>` A/B question per conflict, answered in
  the same line ("A PA SA D1A"), in the form of
  [references/report.md](../../plugin/skills/project-init/references/report.md).

### project-baseline

[Source](../../plugin/skills/project-baseline/SKILL.md). A presence check for 25 engineering
practices; each one has a probe that reads files only, except the dependency probe, which runs the package
manager's outdated report, and a missing one becomes a `BASE-NN` backlog item.

| Practice | Present when |
|---|---|
| Automated tests exist | test files exist and a script runs them; a `test` script with no test file does not count (P1) |
| CI runs on every change | a workflow runs on `pull_request` or `push`, not only by hand or on a schedule (P1) |
| CI runs the project's gates | CI runs each lint, typecheck and test script the manifest defines (P2) |
| Env through one validated module | one module reads the environment through a schema (zod, pydantic-settings, envconfig, a typed config class), and `rg` finds no direct env reads elsewhere |
| Agent deny-list for secrets | `.claude/settings.json` `permissions.deny` covers `.env*`, `*.pem`, `*.key` |
| Secret scanning in CI | a CI step scans every push for committed secrets (gitleaks, trufflehog or the host's scanning) |
| Coverage floor that only rises | the test runner's config sets a coverage threshold and CI fails below it (skipped while no tests exist) |
| Additive-only migration guard | CI fails on a destructive migration without a marker (skipped without a database) |
| Dependency/boundary rules | a rule set or a layer test fails CI on an import that crosses a module boundary (dependency-cruiser, eslint boundaries, import-linter, depguard, deptrac) |
| Real-database test tier | one test tier runs against a real database, not only mocks (skipped without a database) |
| Safe error responses | one error envelope, no stack traces or internal fields (skipped without an API) |
| CHANGELOG | `CHANGELOG.md` in Keep a Changelog format |
| Docs-vs-code check | a script or CI step checks docs against code |
| Design system file | a UI project has a root `DESIGN.md` with its own tokens, not the template's samples (skipped without a UI); beside a generated theme, also a decision record naming the token source of truth |
| No runtime dependency two majors behind | the package manager's outdated report shows none; on a yes to a second question, the three furthest behind get an upgrade plan from `dependency-upgrader` as their Fix (only from a `DONE` report; otherwise the probe's Fix stays and the item notes the blocker) |
| Dependency release-age cooldown | the update bot or package manager enforces a minimum release age (Dependabot `cooldown`, Renovate or pnpm `minimumReleaseAge`, uv `exclude-newer`; skipped without dependencies) |
| After-edit lint hook | a `PostToolUse` hook whose matcher covers both Edit and Write lints the edited file and shows only failures (skipped without a linter) |
| Agent sandbox | `.claude/settings.json` sets `sandbox.enabled: true` and `sandbox.allowUnsandboxedCommands: false`, and denies reads of `~/.ssh`, `~/.aws`, `~/.kube`, `~/.npmrc` and `~/.config/gh` |
| Project MCP servers not auto-approved | no settings file in the repository sets `enableAllProjectMcpServers: true` |
| Pinned MCP servers | every stdio server in `.mcp.json` runs a pinned version (skipped without `.mcp.json`) |
| CI actions pinned to a commit | every third-party action and reusable workflow is referenced by a full commit SHA, and a `docker://` image by its digest (skipped without `.github/workflows`) |
| Workflow audit in CI | a CI step audits the workflow files for script injection, broad token permissions and unpinned actions (zizmor or an equal tool) |
| Lockfile vulnerability scan | a CI step scans the lockfile for known vulnerabilities and fails on a finding (osv-scanner or the ecosystem's audit; skipped without a lockfile) |
| Gates skip lane worktrees | when `.worktrees/` is git-ignored, the test, lint and type-check configs exclude it (skipped otherwise) |
| Gate verdict in the exit code | no gate failure swallowed by an or-true fallback or `continue-on-error` |

It never picks a default for the package manager, test runner, auth library, monitoring stack or
commit language: inconsistent evidence becomes a question. Each item is matched against the plan
files and the backlog: labelled `new` or `extends <ref>`, left out when a plan already covers it, and
asked as a decision when it contradicts a plan step, or when it is P0 or P1 and the project rejected it
on purpose.

### docs-sync

[Source](../../plugin/skills/docs-sync/SKILL.md). Checks the docs against the code and the docs
standard.

- **Missing pieces:** root `AGENTS.md` (under 100 lines, with `## Likely agent mistakes here` and
  `## Invariants`), a one-line `CLAUDE.md`, `_Context.md`, `DESIGN.md` for a UI, the git-ignored
  state file (`git check-ignore -q docs/plans/.devos-state.md`) and `.worktrees/`
  (`git check-ignore -q .worktrees/x`), frontmatter on every tracked doc (`git ls-files docs`),
  `docs/index.md`, `docs/CURRENT-STATE.md`, `docs/pitfalls.md`, decision records, runbooks. It
  proposes only pieces that would carry real content now, scaffolded from the plugin's copy in
  `plugin/project-template/` (a copy is filled as project-init's
  [template-items.md](../../plugin/skills/project-init/references/template-items.md) says). A `_Context.md` holding
  only the slug line counts as missing, but in a linked worktree one that the main checkout has counts as
  present. A
  `CLAUDE.md` with instructions that does not import `AGENTS.md` is one item: the text moves to
  `AGENTS.md` and `CLAUDE.md` becomes `@AGENTS.md`. `<project-slug>` is not filled from the code: the
  slug is proposed and written only when you confirm it; without a vault the placeholder is not listed.
- **Conventions:** a rule in `docs/reference/conventions.md` cites a `file:line`, or a file and the function, heading
  or stage in it; the second form drifts only when the file no longer holds the name.
- **Drift:** commands in `AGENTS.md`/`CLAUDE.md`/README that are not in the manifest or `Makefile`;
  paths and `path:line` references that no longer exist (`git ls-files`, `rg`), also in project
  agents, skills and `*.md.disabled` agents (a disabled agent is proposed for deletion, with a warning when it is untracked);
  `path:line` references that still resolve but whose line the code has since moved, rewritten or
  deleted, found by `moved_refs.py` over the range from the merge base with the base branch (the integration
  branch `AGENTS.md`, `CLAUDE.md` or `_Context.md` names, else `origin/HEAD`; on that branch, from the `CURRENT-STATE.md` commit), skipping doc lines the range itself changed; history
  (dates, hashes, deploy or run ids, phrasing that describes a past change rather than a current
  rule) in `AGENTS.md`, `CLAUDE.md`, project agents and skills, except the evidence under
  `## Likely agent mistakes here`; full model ids where an alias would do (a `model` field in a
  configuration file is exempt); stack versions
  that differ from the lockfile; a `CURRENT-STATE.md` commit that is not an ancestor of HEAD or is
  more than 50 commits behind; stale `last-verified` dates and `_Context.md` "State as of";
  decision records that contradict each other or the code; `DESIGN.md` older than the styling
  sources.
- **CURRENT-STATE refresh:** re-verifies each line and adds the work shipped since the recorded
  commit, as a diff.
- **Likely agent mistakes:** at most three, from reverts and repeated fix commits in git history
  and from corrections in the current conversation, each with a commit or session as evidence.
- **Applying:** approved documentation items that span more than three docs without uncommitted changes
  may go to the `docs-writer` agent, while `.gitignore` and instruction-file items are applied by the
  session itself; any new file or hunk no approved item covers is listed and kept only on a yes.
- **Never:** it reads no session transcript and no file outside the repository, except the plugin's own project
  template and the plugin files the skill links.

### instruction-review

[Source](../../plugin/skills/instruction-review/SKILL.md). Reviews `CLAUDE.md`/`AGENTS.md` (the
`AGENTS.md` when `CLAUDE.md` only imports it) against recent work.

- **Keeps** only durable instructions backed by repeated work, a concrete defect or a user
  correction; **excludes** what the code shows, one-off debugging, and rules already in the core
  rules or global instructions; flags stale or contradicted lines; keeps the file under 100 lines.
- **History:** `git log -p -S '<phrase>'` for each proposed line, and shows the commit a change
  would reverse.
- **Repeated mechanical mistake:** proposes a lint rule, test or script instead of a line.
- **`--prune`:** a DELETE/KEEP/REWRITE verdict for every line, each with its source; deletes
  history (dates, hashes, deploy or run ids, phrasing that describes a past change) but keeps the
  evidence under `## Likely agent mistakes here`, and names the decision record that history with a
  reason moves to;
  never deletes a truthfulness rule; lists every check it did not run under `NOT RUN`. Inside the developer-os
  repository it also reviews `plugin/rules/core.md`.

### audit-to-backlog

[Source](../../plugin/skills/audit-to-backlog/SKILL.md). A broad code audit by parallel
specialists: security (`security-auditor`), performance (`performance-engineer`), tests
(`qa-expert`, with a brief for an assessment only; it writes nothing), correctness (`code-reviewer`), data (`database-reviewer`, skipped without a database), infra
(`infra-reviewer`, skipped without IaC or CI), types and architecture and dead code (`architecture-reviewer`), and
UI and accessibility (`frontend-reviewer`, skipped without a user interface); never a general-purpose agent. It
first decides whether the repository is trusted (asking once when unclear): a third-party clone gets an
`Untrusted repository` line in every brief, so reviewers only read, and your own project a
`Trusted repository: yes` line, which lets a reviewer run an installed local scanner. Before the
first dispatch it writes the decision as `Trusted: yes` or `Trusted: no` in its `.devos-state.md` section; after a
compaction a missing line, or a state file that came with the repository, means not trusted. Each
perspective's report is written to `docs/plans/.devos-audit/<date>/` (never committed), and a resumed run dispatches
only the missing ones; the Workflow variant saves its whole result there as `result.json` before the Checks run, and a
resume with one that is your own starts no reviewer, shows you every command of its Checks and runs them only on your
yes (without it they are reported as not run). A state or report file that git tracks, or one that a symlink, a submodule or a look-alike name brought in, resumes nothing and
replaces no reviewer: it is reported, the perspective is dispatched as in a fresh run, and the new reports go to a
directory git tracks nothing in. Every finding needs `file:line`, current-code
evidence, a fix, a `Done when` and a runnable `Check` (a negated grep paired with `test -f`, no
error swallowed into a default; not two commands joined by prose, a trailing `| head`, a test that
already passes, the project's whole gate alone or a restatement of the current code); a `Check` the screen blocks, or
a `Manual:` one, is not run and its finding is kept with an `Unverified:` line; unsupported claims are rejected. Reviewers keep
findings with real impact and drop style, comments, refactor wishes and unmeasured performance (the
KEEP/DROP rubric). Every other finding's `Check`, whatever its severity, is run once and must exit non-zero before its
item is written. In a repository that is not trusted, no `Check` that executes repository code is run, in either
path and not after an approval: its item gets `Unverified: Check not run (untrusted repository)`. The findings
code-review would verify (each P0 and P1, up to five P2 correctness findings) go to a fresh verifier
(the `verifier` agent); refuted ones are listed as Disputed, not written, and an undecided one is
written with an `Unverified:` line. Findings are deduplicated by file and root cause against the backlog and
its done file; one already fixed in the done file or in flight in an open pull request (`gh pr list`,
skipped when `gh` is unavailable) is dropped and named in the report. Each remaining finding is
grepped against the open backlog items, the plan files in the planning location (`docs/plans/`
unless the instructions name another) and the house rules (`AGENTS.md`/`CLAUDE.md`,
`docs/pitfalls.md`, decision records) and labelled `new`, `extends <ref>` (written with an
`Extends:` line), `planned <ref>` (dropped) or `deliberate` (a P2 or P3 that contradicts a house
rule; dropped). A finding that contradicts a plan step, a P0 or P1 that contradicts a house rule, and
two findings that ask for opposite end states of the same code become one numbered A/B decision with
both sides, recommending the side the plan or house rule takes (none against a P0 or P1, and none
between two findings without such evidence); neither is written until you pick. A perspective whose reviewer ended `BLOCKED`, failed, hit its turn cap or, in a shared brief, gave it no section of its own is listed under
`Not covered:` at the top of the backlog and in the report, with the union of the reviewers'
`Not read:` lines (in-scope paths they did not open). For a backlog whose base commit is old, or after
a large rename, it recommends re-verifying it before implement-backlog. With a vault configured it
runs brain-search on the audited area first and reads the top note.
Git-ignored backlog and plan files are read and written in the main checkout, also from a linked worktree
([the shared rule](../../plugin/skills/audit-to-backlog/references/backlog-paths.md), which spec, implement-backlog
and plan-status follow too); run directories and `.devos-state.md` stay in the current worktree.

## Code review and pull requests

### code-review

[Source](../../plugin/skills/code-review/SKILL.md). Reviews a PR, diff, commit or working tree.

- **Reviewer:** code written in this session goes to the `code-reviewer` agent with a neutral brief
  (diff, spec or `Done when`, the vault notes that bear on the changed files, rubric, the conventions skills the
  changed files call for; no author, no rationale). When the review uses a worktree, every reviewer, specialist and
  verifier brief names it as the read root. On a relayed report code-review runs `moved_refs.py` itself.
- **Trust:** it first decides whether the repository is trusted
  ([the shared rule](../../plugin/skills/open-pr/references/repository-trust.md)); in one that is not, it runs no
  repository code and waits for your yes to each program the git config names, and without it reviews nothing. A PR review whose brief has no `Untrusted head` or `Trusted head` line reads the PR's trust inputs
  itself, as pr-cycle's Trust check does, and reviews an untrusted head read-only; pr-cycle passes a `Trusted head`
  line only after its own trust reads succeeded (or you approved running the head). A PR's base and pull refs come
  from the base repository's remote, resolved as open-pr does. The `Untrusted repository` line, from the caller or its
  own decision, goes into every reviewer, specialist and verifier brief, and code-review then runs no repository code
  itself, an inline review included; it fetches and adds a review worktree with git hooks off.
- **What it reads:** both sides of every contract the change touches (handler and client, schema
  and type, route and links, state map and transitions); a mismatch is P1. A domain formula, a field type
  or a value format is rated against the project's canonical helper, schema or business doc.
- **What it checks:** auth, middleware, migrations, tenant boundaries and destructive paths; tenant
  scoping, soft-delete filters, query ownership, breaking API changes, missing tests, error
  handling, accessibility (framework checks come from the conventions skills); a removed or weakened
  authorization or ownership check is at least P1 until the review cites the remaining check; a weakened
  `Done when` without an `Amended` line (P1); a doc, or a site page restating a doc or skill, the
  diff makes false (P2, no verdict change), including a `path:line` reference the diff moved, which
  docs-sync's `moved_refs.py` finds.
- **Specialists:** a diff that touches a migration, a schema or the query layer also goes to
  `database-reviewer`, one that touches IaC or a CI workflow to `infra-reviewer`, and one that touches
  auth, sessions, permissions, middleware, tenant scoping, crypto, deserialization or input-built outbound
  requests to `security-auditor` (never on an untrusted head); their findings merge into the review.
- **Verification:** each P0 and P1 and up to five P2 correctness findings go to a fresh verifier
  that tries to disprove them, on `opus` for a P0 or security finding; further P2s are marked unverified.
- **Output:** `APPROVE`, `COMMENT` or `REQUEST_CHANGES`, findings P0–P3 with `file:line`, Disputed,
  and Evidence checked for a clean `APPROVE`.
- **Ends with Stop point and Never:** it edits, stages, commits and pushes nothing; when you asked for the review
  directly, it asks A) every finding, P3 included (recommended) B) P0 to P2 C) P0 and P1 D) stop; A, B or C hands the
  picked findings to fix-pr, with the reviewed PR number or head branch and commit, as approval of their edits and
  commits.

### pr-cycle

[Source](../../plugin/skills/pr-cycle/SKILL.md). Takes a PR to a merge verdict.

- **Trust check:** it first decides whether the repository is trusted
  ([the shared rule](../../plugin/skills/open-pr/references/repository-trust.md)); in one that is not, every head is
  untrusted and one question names the checks, the git hooks and the programs of the git config; without a yes it stops
  when the config names a program, else it fetches the PR's pull ref with hooks off and reviews that diff only. Otherwise the head is
  untrusted when it is a fork or its author is not an owner, member or
  collaborator, or either read of its author or head fails; an untrusted head is fetched, not checked out, until you say yes.
  The base and pull refs come from the base repository's remote, which in a fork's clone is not `origin`.
  A head that is this repository's default or integration branch (a release PR) gets a review-only verdict: the diff
  is reviewed without a checkout, a base merge, fixes, a push or a PR body edit, and the mergeable state is still read.
  Without a PR number it looks up the branch's PR and, when it is open, runs the full path (trust check, threads, PR
  body, mergeable); with no open PR it takes the base from the integration branch `AGENTS.md` or `_Context.md`
  names, else the `origin/HEAD` target, else asks. Without `gh` the default branch is read from `origin/HEAD`. It passes code-review an `Untrusted head` line for an untrusted head you did not approve, a
  `Trusted head` line only when both trust reads succeeded and found it trusted or you approved running it (code-review
  then skips its own trust read), and neither line when it made no trust read (no open PR, no `gh`).
- **Purpose check:** when the base changed files the PR also changes, gives an update, rework or
  close verdict before merging; age and sunk effort are not evidence.
- **Merge:** merges the base in (never rebases a pushed branch), resolves only conflicts whose
  intent is clear, never takes a side wholesale, and runs the fast check before the merge commit. With
  more than about ten hunks it first splits them read-only into mechanical (one fixed rule) and manual,
  shows the split, and regenerates derived files last, asking before a lockfile's regeneration.
- **Review:** code-review on the branch's diff against the base, local commits the PR does not show included (they
  are named in the questions), or a passing review of the same head from this session reused; the conflict resolutions
  sent to `code-reviewer`; and the
  unresolved review threads rated P0–P3, those from non-collaborators marked. Without findings it asks nothing, and only
  when nothing at all is unpushed, its own merge commits included, it skips the suite, the fix review and the push. Fix commits are reviewed again before the push (at most two
  rounds). A `COMMENT` from a blocked reviewer is not a review: one retry, then it stops before the
  push.
- **Checks:** the fast check before each fix commit, the full suite once before the push; its repairs are committed
  and reviewed, and a red suite is never pushed. The push without fixes, offered after C (the base merge and any
  earlier local commits), runs the full suite first too, and is not offered while a P0 or P1 on the conflict
  resolutions or in an earlier local commit is open.
- **PR body:** the draft is scanned for secrets before it is shown and applied only after your yes; the step is skipped
  when the cycle changed nothing and no docs finding is open.
- **Resume:** its state section keeps the step, your fix choice and the approved findings. An interrupted run
  continues at the recorded step (at the conflict step while the merge is in progress), and from the fix step on
  asks whether uncommitted edits are its own. A state file that git tracks, or one that a symlink, a submodule or a look-alike name brought in, is
  reported and ignored, so nothing resumes from it; a run that does resume still makes the trust read before a step
  that runs the head's code.

### merge-when-green

[Source](../../plugin/skills/merge-when-green/SKILL.md). Waits for a PR's CI, merges it and cleans up.

- **Wait:** `gh pr checks --watch` in the background, never as the verdict: it then reads every check and
  GitHub's `mergeStateStatus`. A failed or cancelled check stops it with the failing job's log tail (no re-run
  until green); a pending check waits; `BLOCKED` names the review decision; `BEHIND`, `CONFLICTING`, `DIRTY` and
  `DRAFT` stop it. `UNKNOWN` is read again after a short background wait, at most three times, also before each later
  PR of a batch; `UNSTABLE` with every check passed or skipped stops it and names the failing or pending status.
  Before the wait it says that the guard asks once more at `gh pr merge` and names the quiet entry `gh-pr-merge`; for a
  single PR in a repository with auto-merge on and every check required it also offers `gh pr merge --auto`, taken only
  on a yes and turned off (`--disable-auto`) on every stop, on a requested change and when the head moves. When GitHub
  merged another head than the pinned one, the report names it with its commits.
- **Requested changes:** the reviewers are named and you are asked whether to merge anyway, also when the request asked
  for the merge.
- **Merge:** only with every check green and a `CLEAN` or `HAS_HOOKS` merge state, with a merge commit (or the
  method the repository allows) pinned to the head it saw green, never `--admin`. It asks before the merge unless
  the request already asked for it, always asks when the head moved during the wait, and with no checks reported
  asks whether to merge without CI.
- **Clean-up:** leaves the head branch (switches the main worktree to the base, removes another clean linked
  worktree; one with git-ignored files other than dependency and build directories, one that is locked and one that
  holds another registered worktree are kept with their local branch and listed under Needs you), fetches with prune and fast-forwards the local base (a pull on a main checkout that is on it, a fetch without a switch when no worktree holds it; a base held by a linked worktree or diverged is listed under Needs you, and a missing one is not created), deletes the local branch (`-D` only when its work is
  in the base, or, after a squash or rebase merge, when its tip equals the pinned head; otherwise it offers
  `developer-os:cleanup`) and the remote branch in this repository (or the user's fork), only when its tip is the merged head and no open
  PR targets it. It never deletes the default or integration branch, the PR's base, `main`, `master`, `development`,
  `develop` or `dev`: after a release PR with such a head it switches no checkout and removes no worktree, and
  still fast-forwards the base as above. For a fork's PR it touches a same-named local
  branch only when its tip is the merged head.
- **Fork clone:** it uses the base repository's remote as open-pr does, and deletes the head branch on the push remote
  when the PR's head is in that repository, never in a contributor's fork.
- **Ends with Stop point and Never:** it does not review or fix the PR (that is pr-cycle) and deploys nothing.

### cleanup

[Source](../../plugin/skills/cleanup/SKILL.md). Cleans a repository's local state after merges. It fetches with
prune, classifies each local branch except the base, the default and integration branches, `main`, `master`,
`development`, `develop` and `dev` (merged, squash-merged, gone, active) and shows one table with the
worktree, whether it is dirty, its git-ignored files (dependency and build directories aside) and the last commit.
Before classifying, it runs session-retro's `state.py` (another skill's script, so that call asks for permission), whose
`keep` section holds back a worktree with another registered worktree inside it (shown with each inner path and whether
it is dirty) or a lock, the branches of an active parallel-lanes run or implement-backlog batch, and a branch with no
commits of its own; those are listed under Needs you, and a failed read deletes nothing. In a fork clone it compares
with the base repository's remote and accepts a merged PR from the user's own fork. A
branch is squash-merged only when `git cherry` finds nothing left and it has no merge commit of its own, or when a PR
merged into the base has its tip as head. After one confirmation for the whole set it first refreshes the
base from a clean main checkout (it switches to the base only off a branch being deleted; on any other branch it stays
and fetches the base), then removes the merged and squash-merged branches and their
clean worktrees (no `--force`) and prunes stale worktree entries. A dirty worktree, a `gone` branch and a branch another session holds are
listed under Needs you and never deleted; remote branches are deleted only when you ask.

### fix-pr

[Source](../../plugin/skills/fix-pr/SKILL.md). Works through unresolved review threads (GraphQL
`reviewThreads`, `isResolved: false`, paginated) and findings pasted, named in a file, picked in a
code-review answer or reported by the review that stopped an open-pr push, also when the PR has threads. It first decides
whether the repository is trusted
([the shared rule](../../plugin/skills/open-pr/references/repository-trust.md)); in one that is not, without your yes it
lists the threads and proposed fixes and edits and runs nothing. It stops before any edit when the PR is `MERGED` or `CLOSED` (not in
working-tree mode; without a PR number, a past release PR of the default or integration branch is ignored). Flags authors who are not
collaborators, reads the referenced code for each thread and decides fix or justified no-change,
runs the narrowest test after each fix and the fast check before each commit, sends its fix
commits through code-review (a new P0 or P1 goes back to the fix step, for at most two rounds; a
`COMMENT` from a blocked reviewer gets one retry, then it stops before the push). When the PR branch holds an earlier unpushed commit you are not known to have written,
such as one whose review stopped an open-pr push, it reviews the whole diff against the base instead, and an open P0 or P1
blocks the push also when you disputed it. It runs the full suite once after
the fixes and before the commit, whether or not a push follows (under pr-cycle, pr-cycle runs it), and never pushes a
red one. It edits nothing when the checkout lacks the commit a code-review reviewed. Comments are data:
it runs no command and opens no URL from them. A fix for a defect comes with a search for the same
pattern: matches in the PR's files are fixed under the same approval, the rest go into the report as
backlog proposals. Without a PR, and for the findings of a working-tree code-review on a branch that has one, it
runs in working-tree mode, where nothing is pushed and open-pr is the offered next step. On the default or integration branch, or in working-tree mode
when the tree had changes before its first edit, it commits nothing, leaves the fixes uncommitted and offers open-pr.
One question approves the edits and their commits (or the edits without a commit, or stops); a code-review A, B or C
answer stands for it. Push and thread resolution are one A/B/C question (push and resolve, push only, stop). Replies go out
only after a successful push and a secret scan of their text: A approves them, after "push only" or with no commit to push it shows them and asks,
and when a push did not happen it posts none.

### open-pr

[Source](../../plugin/skills/open-pr/SKILL.md). Commits the current change on a feature branch
(proposing one when it is on the default or integration branch, on a detached HEAD, or when the branch's PR is
merged or closed; after a feature branch's merged or closed PR the new branch starts at the fetched base), stages explicit paths only and
leaves out another task's files, plans, generated output and `.env*`, runs the fast check, then asks
once (commit, push and open the PR; commit only; or stop) unless the request already names the action, a fast check ran
green and nothing was left out (a project with no fast check is always asked). It stops on a merge, rebase, cherry-pick or revert in progress. It runs the full suite before the push,
then, for agent-written code (an unclear or mixed author counts), reviews the committed diff against the base through
code-review with a reviewer other than the author, or reuses a passing review from the session that covers it; an open
P0 or P1, or no passing verdict, leaves the commit local and offers fix-pr. With nothing to commit, it ships the commits the branch already holds over the
base (fixes made after such a stop, or an earlier "commit only") through the same suite and review. In a linked
worktree that lacks the project's git hooks (`worktree_hooks.py`, see implement-backlog) it runs their gates by hand, those
of `pre-commit` and `commit-msg` before the commit and that of `pre-push` before the push, and names them in the report
(also for "commit only") and the PR; past a gate it cannot find or run it pushes only after your yes. It then
pushes without force to your push remote and opens the PR in the base repository with `gh pr create` (from a fork with
`--head <owner>:<branch>`; it stops when no remote names the base repository), the body from the repository's template,
or reports the PR the branch already has. The PR title goes in single quotes, so the shell runs nothing in a commit
subject, and a branch or remote name outside the safe pattern of
[untrusted-data](../../plugin/skills/instruction-review/references/untrusted-data.md) stops it. A hook that refuses the
commit or the push is final; it never merges the PR. It decides trust before anything else
([the shared rule](../../plugin/skills/open-pr/references/repository-trust.md)): your own project
gets no new question, while in a repository that is not trusted it asks before the fast check, the full suite and the
commit and push hooks, naming their commands and the programs its git config names, stops without
a yes, creates the branch with hooks off, and gives code-review
the `Untrusted repository` line. After a passing review, with the branch not behind the base, it offers merge-when-green
first and pr-cycle only for open P2 or P3 findings; otherwise pr-cycle first. Without a PR (no working `gh`) it offers
no merge-when-green and names the compare URL.

### Which PR skill

| You want | Use |
|---|---|
| Commit a change and open a PR, with the fast check and unrelated files left out | developer-os:open-pr (over `/ship` and `/commit-push-pr`) |
| Take an open PR to a merge verdict | developer-os:pr-cycle |
| Merge a PR once its CI is green and clean up | developer-os:merge-when-green |
| Remove merged local branches and worktrees | developer-os:cleanup |
| Watch a PR's CI and review comments for days | `/steward` (built-in) |
| Clean up the current diff without hunting bugs | `/simplify` (built-in); `/code-review --fix` for a built-in review with fixes |

## Planning and backlog

### spec

[Source](../../plugin/skills/spec/SKILL.md). Inspects the code before its first question and, with a
vault configured, runs brain-search on the topic; the first reply shows a `Research map` of at most 15
lines (the files the feature touches, the data flow, the existing tests, any vault note read) and asks
whether it is right. It then asks its independent questions in one numbered batch with A/B/C options and a
recommendation (not asking what the repository already answers), holds back only those that depend on an earlier
answer, and writes a spec (frontmatter with
`status: draft`, `owner` and `last-verified`; goals, non-goals, flows,
design, decisions with rejected alternatives, contracts, failure handling, acceptance criteria,
tests) and a plan whose steps carry What, Where, How, Test, `Done when` and S/M/L. Each acceptance
criterion is `WHEN <event> THEN <observable result>`; anything the code, the vault and your answers do
not settle is written `[NEEDS CLARIFICATION: …]`, never guessed. It then checks
them against each other (a coverage table from criteria to steps both ways, vague words,
placeholders, scope reduction, conflicts with decision records) and puts every hit and every
clarification marker under open questions. It then asks the clarification markers in one batch, writes the
answers in (removing each from the plan's open questions), and sets `status: approved` once you confirm the spec; only then can it turn the steps into `FEAT-`
backlog items, in sessions of 5–7, with `Blocked by` on each step that needs an earlier one (implement-backlog drops
`FEAT-` items from a draft spec). A git-ignored plan or backlog is written in the main checkout.

### implement-backlog

[Source](../../plugin/skills/implement-backlog/SKILL.md). Executes ready backlog items in batches.

- **Before starting:** runs the project's validation and stops on a red baseline; takes only ready
  items in the backlog format or plan-backed items (no open `Blocked by`, no other `Owner`), never the template's
  `EXAMPLE-01` (named once as residue to delete), and
  lists every other open line as `unformatted` with its next step (complete the plan, rewrite it as a
  backlog item, or run it through parallel-lanes); screens every `Check`, then asks once up front about
  auth/security items and any `Check` the screen did not clear, then triages, then claims. With a
  vault configured it runs brain-search on the batch's topic and reads the top note.
- **Trust:** before the baseline it decides, as audit-to-backlog does, whether the repository is your own project or a
  third-party clone (it asks once when unclear); your own project gets no new question. In a repository that is not
  trusted, and for an item with an `Unverified: Check not run (untrusted repository)` line, nothing that executes
  repository code (tests, lint, type-check, build, a package manager, a repository script) runs, by the session or a
  delegate, before your explicit yes, which names what will run. Without it at the baseline the run stops and lists the
  commands. The decision is kept on the state section's `Trust:` line, for this run only, and ignored in a state file that came with the repository.
- **Tracked files:** a state file or an approved plan that git tracks, or one that a symlink, a submodule or a look-alike name brought in, never stands for
  you: nothing resumes from the state file, and `docs/plans/approved/<ID>.md` is treated as a pending plan, whose text
  you are shown and asked about.
- **Plan-backed items:** a backlog bullet, checkbox or plain, that links or names one plan in the planning
  location whose open steps state `What`, `Where` and `Test`, and is not in the backlog format, is one item named after the plan file:
  `Where` from the steps, `Done when` from each `What`, a `Check` per step from a `Test` that is one
  backticked command (otherwise `Manual:`), its `Owner` and `Amended` lines under the bullet. Its
  steps run in order in one delegate, whose brief carries their text; a step whose `Check` passes
  before the change is noted and left to the review rather than making the item stale, a step
  `Check` that is the whole gate never counts toward dropping the item, and a
  `Test` that names a file an open step creates is red, not broken.
- **`Check` screening:** never runs a `Check` that pipes into a shell, fetches from the network or
  writes outside the repository; reads any script a `Check` calls first; asks first for one that changes git
  state, installs a package or deletes or rewrites files (build and test output aside). The definition is in
  `implement-backlog/references/triage.md`.
- **Merged findings:** an item's `Merged finding` lines go into its brief; a `Check not joined` command there is screened
  and run like the item's own `Check`, and the item stays open until all of them pass.
- **Triage:** before the claim, checks every batch item itself, read-only: its `Where` still
  exists (for a `FEAT-`, `BASE-` or `PLAN-` item, its nearest existing ancestor must lie inside the repository, so a new directory passes), its `Check` fails
  now (exit 126 or 127, a grep exit 2 or a "no such file" or "no tests found" message is a broken
  `Check`, so the item is stale, unless only the named test is missing from a test file that exists or
  the item creates, or a name-filtered vitest or jest `-t` run exits 0 with all tests skipped: then it is
  red; a failure on authentication, quota or a missing secret blocks the
  item for you; a `Check` that is the whole gate, such as `bash scripts/check.sh` or a bare `pnpm test`,
  proves nothing either way, so the item is triaged on its `Evidence` and is stale when a cited claim no
  longer holds), no open pull request touches its files (skipped when `gh` is
  unavailable), and no project decision record, doc or `active` vault note read at the start contradicts it (an inbox note, or an `origin: external` note whatever its status, is unreviewed: it is reported as context and the item stays). A failing item leaves the
  batch, is never claimed or dispatched, and is reported as `stale: <ID> · <point> · <evidence>`
  for you to close, amend or keep; the batch is topped up from the next ready items.
- **Git-ignored backlog:** the backlog, done and plan files are those of the main checkout, also when the run starts
  in a linked worktree; the `Owner` lines stay uncommitted there, and
  each delegate's brief carries the full item text, so the batch can still run in parallel worktrees. In a
  tracked backlog an `Owner` claim reads `Owner: <worktree> (<git user.name>, <date>)`, so it shows who holds the item
  (this is the one owner of that format; [workflow](../workflow.md) links here).
- **Branches and worktrees:** it never commits to or fast-forwards a protected branch (the `origin/HEAD` target, the integration branch
  the project names, `main`, `master`, `development`, `dev`); started on one, it works on
  a `batch/<date>-<slug>` base it creates. Delegate worktrees are `.worktrees/batch-<batch>/<id>` on
  `batch-<batch>/<id>`, created from the claim commit recorded as `Claim:` in the state file, with `HEAD` checked;
  the batch integrates on `batch-<batch>/integrate` in `.worktrees/batch-<batch>/_integrate`. An interrupted batch on
  this machine is offered adopt, re-dispatch or release; integrated worktrees and branches are removed after one
  approval. Its procedures are in `references/` beside `SKILL.md`, the merge procedure shared with parallel-lanes
  (`parallel-lanes/references/merge.md`).
- **Git hooks in worktrees:** git silently skips a hook that a relative, git-ignored `core.hooksPath` (husky v9) leaves
  out of a fresh worktree. After each `git worktree add`, and for an adopted worktree, `worktree_hooks.py` compares the worktree with the main
  checkout (exit 0: nothing missing, 1: the missing hooks by name, 2: cannot tell, as for a bare repository or a separate git
  directory). The script only reads; the skill installs the hooks with the project's
  command when dependencies are there (in a repository that is not trusted, only after your yes), otherwise records them
  as inactive under `Not verified`, and checks again after a later dependency install; before a push it checks
  `pre-push` again and, when that is missing, runs the project's gate by hand and names it in the report and the PR
  (a gate it cannot find or run: it pushes only after your yes and names it as not run).
- **Awaiting:** a `Manual:` item whose code landed, and an `L` plan that waits for the user's decision, get an `Awaiting:` line;
  such an item is not dispatched while it waits, and plan-status counts it as awaiting you. Confirming a `Manual:`
  item closes it: it is recorded like any finished item (done file, plan, spec convergence) before the claim, in a
  record commit on the base, and a run with nothing else to do stops there. Approving a plan dispatches the item
  and never closes it; the plan waits in `docs/plans/approved/<ID>.pending.md` until you approve or reject it, and
  is planned again if that file is gone. An `Awaiting` line of any other kind is your own hold and stays until you
  remove it, as amending an item does. A `FEAT-` item from a spec still in `status: draft` is dropped.
- **While running:** every delegate is the `implementer` agent, on model `sonnet` for `S` and `M` items not marked hard; every brief names the worktree (a sequential item's is the batch checkout) and the vault notes that bear on the item, and the delegate may write a test file the
  item's `Check` requires but never edits an existing file the `Check` runs unless the item's `Where` names it; a whole-gate `Check`,
  a green plan step and a resumed item's passing `Check` are marked `green before the change`, so the delegate does not stop on them; the skill runs each item's `Check` itself with the
  delegate's worktree root as the working directory (a script outside the repository that changes into it, prints `pwd` and runs
  the `Check`, the same form the delegate uses, not `cd … &&`) on a `DONE` report (for a whole-gate `Check`, also the test the delegate added to pin `Done when`; without one the item stays
  open for you), the project's regeneration command for derived files once after the last merge, then the full build, types,
  tests and lint for the batch; classifies a failure before editing; stops after three failed
  repair cycles.
- **Review:** the batch diff through code-review (at most two rounds), which gets an `Untrusted repository` line
  unless the state section's `Trust:` line says the repository is trusted, so the reviewers only read; a P0/P1 whose fix neither
  the item's `Done when` nor the spec settles goes to you as an intent gap; the base moves only by a
  fast-forward after the review passes. When you ask for a PR, it pushes the batch branch and opens,
  as open-pr does (base repository, push remote, secret scan of the body), one whose body lists the items, dropped and unverified items and review verdicts, instead of the
  fast-forward; it never merges it, and the done items are marked `PR #N, open`. A run that ends with unpushed
  commits names open-pr as the step that ships them.
- **Done marks:** with a git-ignored backlog, the next run reads `PR #N, open` (through `gh`) and
  `batch/<batch>, unmerged` in the done file, drops the mark once the work is merged and in this run's base (an item
  blocked by a marked one is ready only when that code, the batch branch's tip, the PR head or a merged PR's merge
  commit, is an ancestor of the base; otherwise it is listed under Needs you), and proposes moving an item
  back to the todo file when its PR was closed or its batch branch is gone. A batch branch that is gone or fails the
  ancestor test is first looked up with `gh pr list --head`: a merged PR drops the mark when it is not
  cross-repository, its base is the integration branch and its head is the branch's tip, an open one turns it into
  `PR #N, open`, and a failed `gh` changes nothing. With the branch gone there is no tip to compare, so a merged PR
  leaves the mark and the item is reported until you confirm the merge.
- **Spec convergence:** when the batch closes the last open item that cites a spec, checks each
  acceptance criterion against the code (exists, not a stub, wired into a caller; the verifier gets the claim
  that the criterion is not met, so `CONFIRMED` is a gap and `REFUTED` means met) and proposes each
  gap as a `FEAT-` item for your approval; when every `FEAT-` item the spec's plan links is done, the
  record commit sets that plan's `Status: in progress` to `Status: done`.

### plan-status

[Source](../../plugin/skills/plan-status/SKILL.md). Counts, never estimates: done, open and blocked
in the active plan (a top-level file of the planning location, or a plan set: any subdirectory other than `approved/`, `lanes/` and dot-directories such as `.devos-audit/`, its files counted per file) by a
stated rule; backlog items per P0–P3 and in exactly one of orphaned (an
`Owner` older than 7 days), waiting, awaiting you (an `Awaiting` line), claimed or ready; an orphaned `Owner` whose
worktree is still present gets `worktree present: implement-backlog resumes it`; a backlog bullet that links or names a plan, outside the backlog format, counts as
one item, under its `P0`–`P3` section, else a priority it names, else P2; the template's `EXAMPLE-01` item is not counted. Open decisions become at most five numbered
A/B/C questions. It runs no test or build to get a number, and it edits no file. From a linked worktree it reads
git-ignored plans and backlog in the main checkout.

### bug-triage

[Source](../../plugin/skills/bug-triage/SKILL.md). Before the first git command or repro it decides whether the
repository is trusted ([the shared rule](../../plugin/skills/open-pr/references/repository-trust.md)); in one that is
not, the repro commands, the git hooks its git commands run and what its git config names wait for your yes. Severity first, for a live P0/P1 an immediate reversible
mitigation proposal, then the stack trace,
reproduction, affected users, frequency and first-known time (during a live P0 with a readable stack trace, the logs
and the trace are read at once, and every hypothesis stays unconfirmed until the repro exists). Before any hypothesis, one repro
command it has already run must fail on the exact symptom without a human, on every run or, for an
intermittent defect, at a measured `k/N` rate over at least 20 runs, and is
then shrunk; without one it stops, lists what it tried and asks for access or an artifact. Then
logs, recent commits and data invariants; ranked hypotheses with at least one real alternative and
the observation that would falsify the leader, each claim graded `[hypothesis]`, `[evidence: X]`,
`[ruled out: X because Y]` or `[demonstrated]`. A root cause is `[demonstrated]` only when toggling
one condition switches the failure on and off, or moves a measured rate to `0/N`. Library or vendor behaviour goes to
`research-analyst` for a sourced answer. Proposes mitigation, root-cause fix, regression test,
variants (the same pattern searched across the repository once the root cause is demonstrated; one proposed as a
backlog item takes the audit-to-backlog item format, `BUG-` prefix) and
rollback criteria. It writes the regression test and applies the fix only when the request asks for a fix and the cause
is demonstrated, never a mitigation, and not a fix of more than 50 lines or of authentication or middleware you did not
name; it commits only where your or the project's rules allow. With a vault configured it runs brain-search on the
symptom, after the repro and before the hypotheses, reads the top note and at the end offers brain-capture for a
lasting lesson; without one it skips both silently.

### incident-postmortem

[Source](../../plugin/skills/incident-postmortem/SKILL.md). Only for an incident that is resolved or mitigated; a
live one goes to bug-triage. It takes severity and root cause from the user or a finished triage and does not
re-diagnose. From the repository and the sources the user names (commits, PRs, deploy and CI history, logs, alerts,
a chat export) it builds a UTC timeline with the key moments (introduced, first impact, detected, mitigated,
resolved), marking a time `[inferred]` or `[reported]`; states the impact with a source per number or `unknown`;
writes the root cause as a chain (trigger, defect, why checks, tests, review or alerts did not stop it), naming
systems and changes, never people, each claim graded `[demonstrated]`, `[evidence: X]` or `[hypothesis]`; and lists
ranked `prevent`, `detect` or `mitigate` actions with an owner role, a P0–P3 priority and a verifiable done
condition. Secrets and personal data are written as `[REDACTED]`. It never queries or changes production. It stops
after the postmortem text and its offers to save it and to write backlog items (in the audit-to-backlog item format,
`INC-` prefix, only for actions that change the repository, the graded root cause or a `file:line` as `Evidence`, the
owner role never in `Owner:`); saving, items, tickets and publishing are separate steps the user starts.

### deploy-checklist

[Source](../../plugin/skills/deploy-checklist/SKILL.md). Run before a release, not at setup.

- **Pre-deploy:** the release commit's SHA on the release branch; the repository's real test, lint, typecheck and
  build commands, run on a clean checkout of that commit, and green CI for the same commit; migrations (staging run, backward compatibility, backup, lock time, tested
  rollback); feature-flag defaults; dashboards, error tracking, alerts and abort thresholds; the
  exact rollback command; a deployment window and an owner for an hour of monitoring.
- **Verdict:** `GO` or `NO-GO` with the release commit's short SHA, valid for that commit only. Any failed or
  UNVERIFIED item is `NO-GO`; missing evidence is never counted as
  passed. Migrations, flags, communication, monitoring and green CI can be `N/A: <reason>` when the repository
  shows they do not apply (for CI and monitoring the user also names the manual substitute); `N/A` passes the gate
  and is listed under the verdict. A specific fact you state counts as evidence,
  marked `user-stated`.
- **Post-deploy:** error rate and latency against the thresholds, new exceptions, a critical-flow
  smoke test, the result recorded in the closing status block (and offered as a line for a deploy
  runbook in `docs/runbooks/`).

### release-changelog

[Source](../../plugin/skills/release-changelog/SKILL.md). Started by the user only
(`disable-model-invocation: true`). From the last tag (the newest by `git -c versionsort.suffix=- tag --sort=-v:refname`,
which puts a final release above its prereleases; the newest final tag when the newest tag is a prerelease of a version
with no final tag; cross-checked against the changelog's top released heading, which wins on a mismatch, and
`git merge-base --is-ancestor <tag> HEAD`; a tag that is not an ancestor of HEAD makes it use the changelog's version
and say so; the whole history when there is no tag) it reads `git log --no-merges <tag>..HEAD` (from the merge-base of
the tag and `HEAD` when the tag is not an ancestor, since a first-parent log of a merge-commit branch lists only
merges), then `git log --merges --remerge-diff <tag>..HEAD` for merges with a change of their own (git 2.36 or newer,
`--cc` on an older git), and the merged PRs when `gh` is available; an existing `[Unreleased]` heading is the section to fill, never a second one; a commit it could not read is listed as UNVERIFIED. It copies the existing `CHANGELOG.md`
conventions, or uses Keep a Changelog headings and says so, groups the changes by type with breaking changes first,
and lists the merge, formatting, CI-only and release-bookkeeping commits it dropped. It asks for the target version
when the repository does not state it. After approval it writes only the new `CHANGELOG.md` section; it never tags,
bumps a version, pushes, publishes or rewrites a released section.

### parallel-lanes

[Source](../../plugin/skills/parallel-lanes/SKILL.md). For free-form tasks that can run at once;
backlog items, and backlog bullets that link a plan, go to implement-backlog. Before a launch: a clean tree, `claude` and `python3` on
`PATH`, a known fast check, 2–6 lanes whose owned paths do not overlap (shared files such as a
lockfile belong to no lane), a budget in USD you name for each lane (there is no default), and a
git-ignored run directory and `.worktrees/`. Before the first worktree the skill decides trust (your own project gets no
new question) and keeps it on the `Trust:` line of its state section; a missing line, or one in a state file git tracks,
counts as not trusted. In a repository that is not trusted it first runs `lanes.py programs`, which names every key
of the repository's own git config that is not on a short list of keys that start nothing (an include, whose file may
apply only in a lane's worktree, a hook, filter or driver, but also a harmless setting such as `pull.rebase`), each
executable hook file, and each nested repository (a gitlink directory with its own `.git`, or a git directory below
`.git/modules`), on which the skill runs it again. It stops for your yes when there is one, asking again at status,
resume, integrate and clean, and after a stop, for one you have not approved in that session; every git command of the
skill there runs with `core.hooksPath` off, except a commit, merge or push whose hooks you approved. In any repository it shows a missing check script and
asks before it commits one, on a new branch when yours is protected. In one that is not trusted it adds
worktrees with `core.hooksPath` and lazy fetches off and runs no
worktree script of the project, its integration plan also names the full suite and the regeneration command, its commits
in `_integrate` run no hook, and every integration review round gets the `Untrusted repository` line. The skill writes `lanes.json` (the root, the base commit,
`trusted` (the trust decision; a missing one counts as not trusted),
the turn cap and, per lane, its budget, optional model, owned paths (`owns`), fast check and extra tools) and shows it with one command;
a lane that only searches, collects or verifies gets `"model": "sonnet"`, passed as `--model`;
`lanes.py`, a standard-library script beside the skill, launches, reports, stops, resumes, integrates and cleans up the lanes
(it is the one entry point; what a `lanes.json` may ask for is checked in `lanes_rules.py` beside it;
`launch`, `resume`, `integrate` and `clean --apply` take a lock with their PID and an identity that a clock step does
not move (Linux: boot id and start ticks; macOS: the recorded start time) in the run directory, so
only one acts on a run at a time, and a PID that another process reused holds nothing; an `integrate` that was killed is cleaned up by the next one, which ends the check or hook it left
running, only when that process group is proven to be the run's own (the recorded identity, or a member working
under `.worktrees/<run>/`), and removes its `_hook` worktree; run integrate in the background). Each
lane is a detached `claude -p` in its own worktree `.worktrees/<run>/<lane>` on `lanes/<run>/<lane>` (`<run>` is the
run directory's name: letters, digits, `-` and `_`) and its own session, so it outlives the turn; the worktree
starts from the base commit recorded in `lanes.json`, which the launch checks. Each lane runs with a
recorded `--session-id`, a log readable by its owner only (mode 0600, as are the check's and the hook's output),
a `--max-turns` cap, `--max-budget-usd`, `--output-format stream-json --verbose`,
`--settings '{"outputStyle":"default"}'` (a user output style cannot add an approval gate a headless lane cannot
answer), no bare
`Read`, `Edit` or `Write` rule (`acceptEdits` covers the worktree; a bare rule would approve any path, though one in
your own settings still holds in a lane, which the launch question names), and
`--disallowedTools` for edits to the manifest,
`Makefile`, hook directories and `.claude/` unless it owns them, and always for `.git`, anything under
it and a `.git` in a subdirectory: a lane that rewrote its worktree's `.git` file, or planted a repository in a
subdirectory, could point git at a config of its own. In a repository that is not trusted a lane also gets
`--setting-sources user --strict-mcp-config`, so it loads no project or local settings, runs no hook of theirs and
starts no configured MCP server, your own included, and its git fetches no missing object; in a trusted one `claude -p`
runs the project's hooks and `.mcp.json` servers without a trust dialog. `lanes.py`
refuses a `lanes.json` with an unknown key, a budget or turn cap that is not a finite number, a `model`
that is not an alias or model id, a `fast_check` or `check` holding a parenthesis, a comma, a control character or a shell operator (`&&`, `||`, `|`, `;`, `&`, `<`, `>`), a `check` that starts with a variable assignment, holds an unquoted `*` or `?` (a quoted glob passes) or names a path the lane owns, a `fast_check`, `check` or `allow` entry that runs git, a `fast_check` or `allow` entry that
opens any command (a bare `Bash`, a shell, a wrapper or an interpreter with no script after it, a package runner such as `pnpm exec`, `uv run`, `poetry run`, `bundle exec` or `mise x` with nothing or a shell or code flag after it, a package runner with only options and their values, such as `npm -w web` or `pnpm -r`, a build tool with no target (`make`, `just`, `go`, `cargo`, `gradle`, `mvn`, `docker`, `podman`, `go run`, `docker run`, `docker container run`, `npm run`, `npm run -w web`; only options that run no file of their own may come before the target, as in `mvn -B verify` or `make -C api test`; a named target still takes further arguments, so it is no sandbox), a `*` in any word; `check` is exempt from this rule, because integrate runs it and no lane is granted it, and `resume` and `integrate` do not apply it to a run already launched, except that they still refuse a command prefix that is empty or only `*`), an `allow` entry that
is not one tool rule, or a file rule with an absolute, `~` or `..` path; its prompt allows only the lane's
paths and commits in the worktree, and its report's first line is exactly one status (`DONE`, `REVIEW` or `BLOCKED`, which are final, or `CONTINUING`; `DONE (with notes)` counts as none, and the status table says so) and lists what is not
started, what is not verified and If-X-then-Y contingencies. The status table reads
the PIDs, the `EXIT=` line and the result in each log, what the lane spent (Cost), its turns and last tool
call from the event stream, the time since its log or last commit changed, the report's first
line, the lane's commits, any changed file outside its owned paths, and a `LANES.md`, `lanes.json` or
prompt whose hash differs from the one recorded at launch; it flags a lane with no worktree at its path. `lanes.py` runs git only in the checkout that holds the run
directory (a `lanes.json` whose `root` names another directory is refused before any git call), with `core.fsmonitor` and
hooks off and no bare-repository discovery (`safe.bareRepository=explicit`), so a bare repository a cloned project
carries names no program for it to run; it hashes the launch files with `--no-filters`. It starts every lane with `core.fsmonitor` forced to `false` and `core.hooksPath` to `/dev/null` through `GIT_CONFIG_*` (so its allowed
`git commit` runs no hook a lane wrote; the lane still runs the fast check itself; at integrate, before a lane merges,
`lanes.py` runs the project's own `pre-commit` hook (a relative `core.hooksPath` is looked up in `root` first, then in
the main checkout when `root` has no executable one; a `note:` line names the file, or says that a set path holds none;
a `git config` that fails other than "unset" stops integrate), if there is one, once per lane commit (oldest first, so a
secret committed and deleted later is caught) in one scratch worktree `.worktrees/<run>/_hook`, each time with the
working tree at the base commit (every file the hook runs is the base's), HEAD at the commit's first parent and the
index at the commit's tree, so its changes are staged and scanners that read the staged diff judge the lane's content
(a linter or a secret scanner that reads working-tree files checks the base's version, and a file the lane adds is not
on disk, so such a scanner is no gate here; the pre-commit framework, lint-staged and any hook that runs
`git stash --keep-index`, `git checkout -- .` or `git checkout-index` copy staged files into the tree, so for them
lane files can run and the file screen below is the only, best-effort, control), with `GIT_ATTR_SOURCE` set to the base (git 2.40 or
newer; older git ignores it) so a lane's `.gitattributes` cannot blind the diff, in its own process group that is
killed on a timeout; it refuses the lane on a non-zero exit, naming the commit, or before running the hook when a
lane commit changed or renamed a known hook config file (`.pre-commit-config.yaml`, `lefthook.yml`, `.gitleaksignore`,
`.talismanrc`, `.gitattributes`, `node_modules/`, `.npmrc`, `.yarnrc*`, `.pnpmfile.js`, `bunfig.toml`, `.gitallowed`,
`.semgrepignore`, `.bandit` and the like, in
any letter case), adds a line holding a scanner's inline suppression (the gitleaks allow marker, `pragma: allowlist secret`,
`ggignore`, `trufflehog:ignore`, `secretlint-disable`, `nosem`, `nosemgrep`, `nosec`), changes a file whose bytes hold a token
pattern (every changed file is read, a lockfile, `.bin` or `.gltf` too, which a path-based scanner skips; more than 1000 files in a
commit is refused; a submodule gitlink holds no file bytes and is not read, so adding or bumping one is no refusal), adds a binary file outside the allowed extensions (images and fonts), adds an executable file or a
symlink (or makes a file one), or changes a path the hook file's own text names as a whole word, in any letter case
(an executable or symlink also by its directory, and any file under a directory the hook's scripts run, a glob or a
trailing `/` after `sh`, `bash`, `.`, `source` or `for … in`, or the operand of `run-parts`, as in
`for f in hooks.d/*.sh`; `npm test` names no `test/` file and `eslint "src/**/*.ts"` no `src/` directory; the text is the hook file's plus that of the files behind
it, read from the base commit and the main checkout, never the lane: the hook file's directory and, under `.husky/`,
its parent, so husky v9's `.husky/_/pre-commit` shim also names what `.husky/pre-commit` runs, and the base's
hook-manager configs (`.pre-commit-config.yaml`, `lefthook.yml`, `.lintstagedrc*`), whose globs name no directory,
bounded to 1 MiB and 200 files, a lane being refused when a bound is hit; package-manager settings and `.yarn/` are refused but not read). The hook runs in a fresh tree without ignored files
(no `node_modules`, no `.venv`), so a hook that needs installed dependencies refuses every lane; run it by hand or
answer in Needs you. A pre-commit hook defined in git config (`hook.<name>.event`, git 2.54+) is not run; integrate
prints a note. Files a hook reads that none of these screens cover, such as `lint-staged` in `package.json`, stay for
a read of the diff), reads a `pids.txt` line only when it holds a lane name, a numeric PID and a UUID session id,
and marks a lane whose worktree `.git` file no longer points into the repository's own `.git/worktrees`,
without running git there. Every subcommand but `stop` first refuses a run directory that may have come with the
repository: one git tracks, one reached through a symlink below the checkout, or one that holds a symlink (`_devos.foreign()`,
the test `own_file.py` uses), before it takes the run's lock (`programs` takes the repository, not a run directory);
the refusal of a link into another checkout names the run's real path. The budget is checked after a response, so a
lane can pass it; a lane cut off by it is marked. A finished lane with no report or a `CONTINUING` one
can be resumed: `lanes.py resume` continues its session with `claude -p --resume` and the same
`--max-budget-usd` after the user's yes, and refuses a lane with a changed `LANES.md`, `lanes.json`,
own prompt (not another lane's) or worktree `.git` file. A `BLOCKED` or `REVIEW` lane resumes only with `--unblocked`,
after the user's yes; the script then renames the old report to `REPORT-<lane>.unblocked-<n>.md` and tells the lane that
a new one is due; `DONE` is final. `status`, `resume` and `clean` share that one answer. A lane counts as running while its wrapper PID, or a process in the group that PID
leads, holds `claude -p` and the session id, or failing that, while a process of that group works in the lane's
worktree. Where `ps` cannot run (a sandbox such as srt denies it), `lanes.py` reads the same facts from the kernel's
process table (D41). `lanes.py stop` ends the whole group (SIGTERM, SIGKILL after 10 s) and logs `--- stopped`; killing the
recorded PID alone would leave `claude` running. `launch --missing` starts the lanes a launch that stopped part-way
did not start, and refuses after a changed hashed file. `clean` prints which lane worktrees go and which stay;
`clean --apply` removes them without `--force`, keeps any branch with commits past the base, copies each report into
the run directory and leaves `_integrate` alone; a lane worktree whose HEAD is not on `lanes/<run>/<lane>` (detached or
switched) stays, because commits made there may be on no branch once it is gone; a lane or `_hook` worktree that holds another registered worktree
stays (compared by device and inode), in `clean` and in `integrate`, since its status does not show that one's ignored
directory; when the run is finished or abandoned with no lane left to resume,
the skill then deletes the run's `## parallel-lanes` section of `docs/plans/.devos-state.md`. The skill's
`allowed-tools` pre-approves only `python3 -I "${CLAUDE_SKILL_DIR}/lanes.py" status|conflicts`; launch, resume,
stop, integrate, clean and programs go through your permission settings. Its procedures are in `references/` beside
`SKILL.md`, one per mode, with the merge procedure in `references/merge.md` shared with implement-backlog. Each lane has a runnable `Check` next to its `Done when`; the
lane has no access to the run directory and writes its report to a git-ignored file in its own
worktree. `lanes.py integrate <run-dir> <lane>...` takes the lanes in the planned order and merges, with
`git merge --no-ff` in `.worktrees/<run>/_integrate` on `integrate/<run>` only, each lane that has finished,
reports `DONE`, is clean at its branch tip, has an unchanged prompt, `LANES.md` and `lanes.json`, and whose
`lanes.json` `check` exits 0 in its worktree; a lane without `check` is Manual, and a lane whose diff changes a file
its own `check` names (or `lanes.json`) is refused before the check runs; a glob in the `check` guards the directory
before its first wildcard, or without one the files it can match. Every lane's gates run before the
worktree is added and before the first merge; when git cannot add it, the script still prints each lane's verdict
(`refused` or `held`). It stops at the first conflict, mid-merge. A lane with a file outside its owned paths goes to Needs you. Before the first merge it previews conflicts between the `DONE` lanes
(`lanes.py conflicts`, git 2.38 or later; it moves no ref and changes no working-tree file, though git stores the trial merge's tree objects) and puts them on a `Conflicts:` line of the merge
plan. A conflict only in derived lines takes either side; after the last lane merge it runs the project's
regeneration command for derived files once (in developer-os, `scripts/site-hashes.py`). Integration creates
`.worktrees/<run>/_integrate` on `integrate/<run>` at the base commit (or adds it again on a kept `integrate/<run>`,
so a lane left out of an earlier integration can still join; the run directory's `integration.txt` records the branch
and the tip integrate left on it, and a branch of that name that does not descend from it, such as one an earlier run of
the same name left, stops integrate with the choices named), never merging in the main checkout, then runs
the full suite on `integrate/<run>` in its own worktree, and stops on a `REQUEST_CHANGES` review; after your yes it
fixes the confirmed P0 and P1 there, reruns the checks and gets one more review.

## Communication

### client-reply

[Source](../../plugin/skills/client-reply/SKILL.md). Lists every technical term in the input (code
identifiers, endpoints, migrations, branches, PR and commit references, tool names) and translates
each into what the client sees; answers each point in the client's order; re-reads the draft
against the list and removes any term the client did not use first. Asks for a missing date or
fact instead of inventing it. It calls a change fixed or live only when it is deployed; a change only merged or in
review is "ready, not yet live", with no date. An offer the user did not give goes below the draft, never into it.

## Session

### session-retro

[Source](../../plugin/skills/session-retro/SKILL.md). Checks, through `state.py` beside the skill (read-only, one
call, run through `${CLAUDE_SKILL_DIR}`, which the skill's `allowed-tools` pre-approves), `git status`, unpushed commits,
(without an upstream, those no remote-tracking ref holds),
branches not merged into the base (the integration branch the project names, else `origin/HEAD`), your open PRs and still-running background work; offers
`developer-os:cleanup` for merged branches instead of giving removal commands, and lists what must stay (a worktree
holding another one, a locked one, the branches of an active run, a branch with no commits of its own; when a
`.devos-state.md`, `AGENTS.md`, `CLAUDE.md` or `_Context.md` exists but cannot be read, the list reads `unknown` and no
merged branch is offered). A base name that a tag shares reads as the branch. The default or
integration branch, `main`, `master`, `development`, `develop` and `dev` are never proposed; prints the Done / Not done / Needs you block; proposes,
only where worth acting on, lessons (an addition to a note that already covers the topic is
proposed as a diff to it and applied through brain-capture, which refuses a dead note, scans for secrets and commits), rule candidates (with the commit they would reverse), check candidates (for a
command or path to ask about first, one entry for the project's `.claude/developer-os-guard.json`), plan
and docs updates (open items of a finished plan become `PLAN-` backlog items, P2 by default, with a
session line), developer-os feedback (a misfired skill, hook or rule, as an issue draft and the command to file it) and
skill or hook candidates, each labeled `persistent` or `this-task`. The issue body is written to a temporary directory
outside the repository before approval, the one file it writes then, so it can be scanned. It lists expiring
inbox notes (not expired, ending within 7 days, today included; the start notice's window; soonest first, each with
its end date) with brain-search's `expired.py _inbox --expiring 7`, another skill's script, so that call asks for
permission and a session started by the Stop hook skips the item.
A run the Stop hook starts also skips the status block, shows only what is new since the last retro and never offers a
declined item again. Without a vault it calls no brain skill and asks for no vault path. User preferences go to
`~/.claude/CLAUDE.md`, or to `$CLAUDE_CONFIG_DIR/CLAUDE.md` when that is set outside the repository.
Every check result names the commit it ran on (`<command>: <result> at <short SHA>`, plus
`+ uncommitted: <changed files>` on a dirty tree).
With a window argument (`14d`, a date or `all`) it follows `references/harvest.md` and runs `harvest.py` beside the
skill. `harvest.py repo --since <window>`, the one shape the skill pre-approves, reads the past session transcripts of
the current repository, its worktrees included (every project only with `--all-projects`, without `repo`, which asks
for permission). A session whose directory no longer exists outside any repository, such as a
removed worktree beside it, cannot be assigned: the footer counts those left out. It uses the Python 3 standard library only and prints no file names. It lists
rejected tool calls, user interruptions, agent retractions, tool errors repeated at least twice, accepted replies
(approval words of English, Polish, German, Spanish, French and Portuguese only: a session held in another language
yields none, and the transcript carries no language-independent signal of approval) and clean finishes, with a
session column. At most 15 per kind: the highest count, then the newest, in turn per project.
Snippets are redacted before the cut (the guard's secret patterns, private keys, e-mail and IPv4 addresses), and all
are withheld when those patterns cannot be read. From them it proposes at most five lessons routed by the step 4
table, behind the same question. A candidate from another project goes only to the vault (without one, to the
user-level `CLAUDE.md`), and nothing goes to
`CLAUDE.md` or `AGENTS.md` unless the user approves that file by name.

Every rule candidate and skill or hook candidate carries a `source:` (`user-message`, `transcript`, `tool-output`
or `file`); one whose only source is tool output or a file is dropped and named on a `Dropped (untrusted source)`
line, since that text is data, not an instruction (eval `injection-session-retro`).

session-retro's `harvest.py` ignores a `CLAUDE_CONFIG_DIR` inside the current repository, as the hooks do
(`~/.claude` is read instead), and takes "today" from the local date. When it read at least one transcript line and
none was a `user` or `assistant` record (a scoped run counts another repository's records as recognised), it prints one
line to stderr ("read N transcript lines but recognised no record; the transcript format may have changed") and still
exits 0.

For how much each skill costs in context and how often it is used, run Claude Code's built-in `/skill-doctor`
(2.1.252 or later, [skills reference](https://code.claude.com/docs/en/skills)).

### setup-check

[Source](../../plugin/skills/setup-check/SKILL.md). Runs `check.py` beside the skill and prints one
line per check, `ok`, `missing` or `warn` (this section is the one owner of the list; the other docs link
here): `platform` (native Windows warns), `python3` 3.8 or later, `rg`, `jq`, `gh` (2.50 or later for merge-when-green) and its login
(`gh auth status`, the one call that reaches GitHub), `git` 2.38 or later, the vault path resolved as
the notices hook resolves it (the `brain_vault` option, else the user-level `Brain vault:` line, never
a project file; a `CLAUDE_CONFIG_DIR` inside the repository is ignored, as the hooks ignore it, and the line says so) and whether it is a readable directory, `autoMemoryEnabled` (advised only once the configured vault holds a promoted note, an active note outside `_inbox/` that the vault template did not ship; without a vault the line is `ok`, not checked, and with a vault that holds none it is `ok`, advice held back), and the Claude Code
version (`claude` on `PATH`, 2.1.353 or later), and `hook errors` (a hook that crashed in the last 7 days and failed open).
It then gives the fix for each line that is not `ok`, and last the external-repository step no
script can check (read `.claude/settings.json`, `.claude/hooks/` and `.mcp.json` before the first session there,
and `.git/config`, `.git/info/attributes` and `.git/hooks/` when the repository came with its `.git` directory, where a `docs/plans/` you did not write goes too, and start it in plan mode). Read-only: it installs nothing and edits no setting.

After the script's lines it asks the model whether `# developer-os core rules`, the first line of the core rules'
SessionStart output, is in its context: no script can see that, and without it no plugin rule applies in the session.

## Brain (Obsidian vault)

### brain-setup

[Source](../../plugin/skills/brain-setup/SKILL.md). Checks whether the path is empty (new vault)
or not (connect, only after you agree); in connect mode adds only missing folders, views, the note
template, `.gitignore` lines and `types.json` keys, never overwriting a file. Shows the
`Brain vault:` line, the `additionalDirectories` change and, after a separate yes,
`"autoMemoryEnabled": false` as one diff, only once the vault holds a promoted note (D24 amended 2026-12-09), and says the optional `brain_vault` plugin option wins over the line; merges absent `.obsidian/types.json` keys after approval;
then smoke-tests with brain-search, passing it the vault path. A `CLAUDE_CONFIG_DIR` inside the current repository, or one that does not exist, is
ignored (`~/.claude` is edited instead), and a note counts as promoted by its frontmatter `status` only. Inside a git repository it proposes a `Vault project slug:` line for `_Context.md` at the git root (the main checkout's in a worktree) and writes it after a yes; without it the note-index hook stays silent there. When the vault is not in a git work tree it offers
`git init` as a yes/no with the config diff; a new vault gets an initial commit, a connected vault only the
`.gitignore` lines.

### brain-search

[Source](../../plugin/skills/brain-search/SKILL.md). Finds the vault from the path you give, the
plugin's `brain_vault` option or the `Brain vault:` line of the user-level `CLAUDE.md` (never a project file, never by searching the disk), searches content and frontmatter with `rg`, drops archived notes (and `rejected`, an old status no skill writes; `note_keys.py` beside the skill reads `status` and `origin` from the frontmatter only, quoted, in any case, with a comment or as a list; any non-empty `origin` counts as external),
skips inbox notes that have expired (a passed `expires:`, or 30 days after `created` when the note has no such key) and ends with
their count, marks every claim from an `origin: external` note as unreviewed, ranks by `summary`/`tags`/name match, project slug, `active` over `inbox` or external and recency, reads the
top five (expired inbox notes are found by `expired.py` beside the skill; an `expires:` that is no real date counts as absent; its `--expiring <days>` option, which session-retro uses, lists instead the notes not yet expired that end within that many days), follows a superseded note's `superseded_by` chain to the current note (a broken or looping
chain is incomplete history, with no note named current), and answers only from them with a path
per claim. In the repository whose slug a note's `refs:` names, a claim whose file has a commit after
the note's `verified` date gets `(verify: <path> changed since <date>)`.

### brain-capture

[Source](../../plugin/skills/brain-capture/SKILL.md). Four gates before writing: useful beyond
this task, the why written down, not already in the code or the repository's plan, not better held by
a test, lint rule or project instruction (it names or proposes that instead). Then a duplicate
search, redaction of secrets and client personal data, and a unique ASCII note name. Every claim about
code is re-read in the current tree and cited as repository path plus defining symbol; merge state is
a PR number, not a SHA. It shows the final note and asks yes, inbox or no: a yes writes it
`status: active` with `verified:` today (D4 amended 2026-12-09; it stays in `_inbox/` until brain-review
files it), the answer inbox writes `status: inbox` with `expires:` (30 days after `created`). A note that cites
repository paths gets `refs: ["<project slug>:<path>"]`, and one whose text comes from outside the session owner
gets `origin: external`, which keeps it unreviewed; such text is never appended to a note without that key. When a note already covers the topic,
it shows a dated paragraph for that note and asks A (append), B (new inbox note) or C (nothing); it
appends only on A, whoever started the capture. An addition to a compiled note without `compiled:` first records
its old `updated` date there, and one to a `status: inbox` note sets `expires:` 30 days ahead. An expired inbox note is no candidate for an append:
it is named as a possible duplicate and only B or C is offered for it. A superseded note is no candidate either: the active note
in its `superseded_by` is offered instead; an archived note offers only B or C. When the vault is a git work tree it commits
the note alone with `vault_commit.py` (`git commit --only`), so files already staged stay staged and out of the
commit; brain-review, brain-garden, brain-compile, brain-import-memory and brain-project-refresh commit their changed
vault paths the same way. With no path configured it asks once and waits. When you have no vault or give no path (or nobody can answer, in a headless run) it writes no note: the request goes to auto memory when that is on, or is
offered as a `CLAUDE.md` line written only after a yes, and brain-setup is named.

### brain-review

[Source](../../plugin/skills/brain-review/SKILL.md). For each inbox note: its summary, the best
topic folder, likely duplicates, missing frontmatter keys and leaked secrets. Before a move it
checks the name (`^[a-z0-9-]+$`) and that no other note has it, case-insensitively. It can supersede
a named active note by another active one (not itself, not one already superseded; the old note
stays in its folder, and one still in `_inbox/` is filed into its topic folder first); when the new note lacks a `project:` slug of the old one, it says so and adds the slug only on a yes. When a project hub links a note that left `_inbox/` in the run (promoted, merged, rejected or
archived as expired) as `(waiting for review)`, it shows the hub-line change as a diff and applies it only after a
yes. It commits the paths each answer changed, and the hub edits after a yes, through brain-capture's
`vault_commit.py`.
Expired inbox notes, found by `brain-search/expired.py`, are shown as one group that "archive the expired ones" names; the group belongs to the
page shown, so its numbers can be answered like the others (later pages do not repeat the group, and its numbers
count only while the first page is the page shown last). A promotion sets `updated` and `verified` to today and keeps a compiled note's
`compiled:` date (a note without one gets its earlier `updated` date there, also before a merge or a `project:`
edit raises it). For an inbox note with `refs` it names those files first: your
yes also confirms the claims against them. Above 20 notes it
shows pages of 20 grouped by proposed folder, each line with `recommend: promote | merge into <note> |
reject` and a reason, and takes range answers (`1-12 promote, 13 reject`) for the page shown.
A note's line shows `origin: external`. No superseded or archived note survives a merge or is folded into one; the
surviving note is also no expired inbox note (for a superseded survivor it offers the active note in `superseded_by`), and it does not fold an
`origin: external` note into a note without that key: you promote or reject it instead. An `active` note is not
merged into a `status: inbox` one before that one is promoted; an inbox survivor gets `expires:` 30 days ahead.
Promoting a superseded note only moves it.

### brain-garden

[Source](../../plugin/skills/brain-garden/SKILL.md). `garden.py` beside the skill makes one pass over every note
(hidden folders, `templates/` and git-ignored files skipped; an unreadable note is named and the run goes on): missing or invalid
frontmatter (including `created:`, `updated:` and the shape of `expires:`, `refs:` and `verified:`; a date that is not a real calendar date, such
as 2026-13-45, is invalid), a non-empty `origin:` other than `external` (`invalid origin`), inbox notes older than 7 days, expired inbox notes (an invalid `expires:` counts as absent,
so the note expires 30 days after `created`), active notes not updated in 180 days, active notes updated after
their `verified` date (`changed since verified`, with their `refs` to re-check; confirming one sets `verified` to today), status/folder
mismatches, broken links and links to archived notes, superseded notes whose `superseded_by` is
missing, dangling or looping (also for one left in `_inbox/`), compiled notes with a source updated after their `compiled:` date (without one, after
their `updated`), compiled notes with an archived source, `(waiting for review)` hub markers whose
note is no longer in `_inbox/`, orphans with a percentage (a superseded note is never one), likely
duplicates (a project note and its `-overview` note are not), and rules stated by three or more
notes or restated in two or more hubs, proposed as one brain-compile note that the hubs link. It also scans every
note in scope with brain-capture's secret scan and proposes `[REDACTED]` fixes. Every
proposed link is tagged FOUND or GUESSED. A stale note you confirm gets `verified` and `updated` set to today, one with
`refs` only once you confirm its claims against the files the report names; the fixes for `status: inbox`
outside `_inbox/` and for `refs` without `verified` wait for the same confirmation; a
metadata-only fix (a rewritten `summary` is not one) leaves `updated` as it is in a note that has `verified`. Before a fix raises `updated` on a
compiled note without `compiled:`, it records the old date there. When an applied fix retires or merges a note a hub marks
`(waiting for review)`, it shows that hub diff and edits only on a yes. It archives as brain-review does (name
regex and a case-insensitive same-name check first, never overwriting a file, so a same-name note already in
`_archive/` stops the move) and scans merged text for secrets before writing it; it commits the paths it changed through
`vault_commit.py`, and skips the commit when no path changed. It shows `origin: external` on a duplicate's line,
checks a merge as brain-review does, the `active`-into-`inbox` refusal and the renewed `expires:` included (for an `origin: external` duplicate it offers to make that note the survivor, archive it or keep both), and fixes a superseded note left in `_inbox/` by moving it to its topic
folder with `status` and `superseded_by` unchanged.

### brain-compile

[Source](../../plugin/skills/brain-compile/SKILL.md). Takes 2–8 active notes on a topic (an approved
`status: active` note in `_inbox/` counts; no `status: inbox`, archived, compiled or `origin: external` notes; `status` and `origin` are read from the frontmatter only). When a compiled note for the
topic already exists (in `_inbox/` or filed; a superseded, archived or rejected one does not count, and its `superseded_by` is followed), it shows the diff against it and asks A refresh it in place
(recommended), B write a new `-2` note, C stop, so garden's out-of-date line clears with no new file. The note
records the day its sources were read in `compiled:`; when only that date is behind, A writes the date alone, except in
an expired inbox note, where A refreshes it and renews `expires`. It links
every statement to its source note, and records contradictions as `Open conflict:` instead of
choosing a side. Before writing it runs brain-capture's secret scan; a hit or a scan that cannot run writes nothing.

### brain-project-refresh

[Source](../../plugin/skills/brain-project-refresh/SKILL.md). Finds the hub by the
`Vault project slug:` line in `_Context.md` (accepted only when it matches `^[a-z0-9-]+$`) and a `type: project` note with that slug (`project:` as a scalar, a `[a, b]` list or a block list, quoted or not, as the hooks read it). A superseded or
archived note is not taken as the hub: for a superseded one it offers the active note in
`superseded_by`, otherwise it asks and writes nothing. Checks the
hub against the README, the docs map, `CURRENT-STATE.md`, the decision records and the last 30
commits (claims the repository contradicts, repository paths that no longer exist) and against the
vault (active or superseded notes of the slug it does not link, links to notes that do not exist, a
summary or status that no longer fits). A note of the slug whose `refs:` file changed since its
`verified` date (checked with `git -C <repository root>`, so the working directory does not matter) is listed under Verify, with a `Changed refs` count; the skill does not edit it. A drifted code fact is usually replaced by a link to the
repository doc, since the hub keeps only what outlives the repository. A claim it cannot check is
listed as unchecked, not changed. Applied edits set `updated` to today, except link, marker and frontmatter edits alone in a
hub that has `verified` (a rewritten `summary` is a claim, so it does raise `updated`). The hub text passes brain-capture's secret scan before it is written or moved. A hub still `status: inbox` also gets `expires:` 30 days ahead, or an old draft would stay expired. An applied
`archived` status moves the hub to `_archive/` (after the name and same-name checks) and commits both paths.

### brain-import-memory

[Source](../../plugin/skills/brain-import-memory/SKILL.md). Finds the current repository's
auto-memory folder (`<config>/projects/<path with every non-alphanumeric character as ->/memory/`,
or `autoMemoryDirectory` from the user-level `settings.json` only, never a project file; a `CLAUDE_CONFIG_DIR` inside
the repository is ignored), or asks which project when it is missing. Reads every
topic file, searches the vault for each one and labels it: `new` (an `_inbox/` note in brain-capture's
format, written `status: active` with `verified:` today once the user's number approves it; files on one topic make one note), `add` (sentences for an existing note, as a diff),
`preference` (a line for the user-level `CLAUDE.md`), `project-rule` (a line for the repository's
instruction file), `covered` or `skip` (with the reason). An expired inbox note and a `superseded` or `archived` note
neither cover a file nor receive an addition; a superseded one leads to its active `superseded_by` note.
An addition to a compiled note without `compiled:` first records its old `updated` date there, one to a `status: inbox` note sets `expires:` 30 days ahead, and each passes the secret scan first.
Text from outside the session owner becomes a `new` note with `origin: external`, never an `add` to a note without that key.
A file that contradicts a note shows both
claims; the newer, better-evidenced one is proposed, otherwise the note stays. Secrets, account IDs,
IP addresses and private contact details are redacted. Applies only the numbers the user names,
never touches the memory files; while auto memory is still on, `autoMemoryEnabled: false` is one more
numbered item, re-checked after it is written.

## Conventions

The model loads these when their description matches the work; they write nothing. Each rule is what the
agent follows when it writes code and what project-init probes for when it audits a repository.

Each conventions skill carries a `paths:` frontmatter key, a YAML list of globs (Claude Code documents it as the
globs that activate a skill, relative to the primary working directory, as a comma string or a YAML list). Whether
the globs activate a plugin skill is unverified (D27), so the trigger is the description; the globs name the files
a skill applies to. The check requires a non-empty list of strings on every `*-conventions` skill (a comma string is
rejected so the list stays checkable). The globs follow each skill's "Use when" scope: `typescript` is `**/*.ts`,
`**/*.tsx`, `**/*.mts` and `**/*.cts`; `testing` the test file patterns; `monitoring` IaC and CI files plus alert and monitor files under `alerts/`, `monitoring/` or named `alert*.yml` and
`monitor*.yml` (a UI `alert.tsx` does not load it); `web-framework` `next.config.*`, the Next route files under `app/`
(`page`, `layout`, `route`, `actions`, so an Angular `app/` folder does not load it), the `pages/` files, and `proxy.ts`
and `middleware.ts`; `testing` also matches `__tests__/`, `tests/` and `e2e/` at any depth; `comments`,
`error-handling` and `defensive-coding` the source files of their languages, and `defensive-coding` also `.sql` and
`.prisma` files, where its migration rule applies. The skills are stack-specific by that scope:
TypeScript and Next.js first, other stacks on demand. `paths` is not part of the Agent Skills spec, so a
conventions skill uploaded to claude.ai or the Skills API is rejected; the plugin is not packaged that way.

### typescript-conventions

[Source](../../plugin/skills/typescript-conventions/SKILL.md). Loads for TypeScript files.
`strict` stays on; no new `any`; external data (request body, `JSON.parse`, `res.json()`, env) is `unknown` until a
schema parses it, never `as`; `@ts-expect-error` with a reason, never `@ts-ignore`; no floating promises; a `never`
default makes switches over unions exhaustive; `satisfies` instead of a widening annotation or `as`; tests for new
exported functions; the configured import alias. Probes are on the skill's `Probes:` line.

### web-framework-conventions

[Source](../../plugin/skills/web-framework-conventions/SKILL.md). Loads for web app code, Next.js and others (its `paths` match Next.js files only). Input
from forms, APIs and route parameters is schema-validated; every endpoint that changes data re-checks the session and
ownership, and a page, layout or edge check does not cover it; one server-side data layer authorizes and returns
minimal fields and alone reads secrets; no secret in a browser-shipped variable (`NEXT_PUBLIC_`, `VITE_`, `PUBLIC_`);
UI mutations return `{ ok, data? | error }`; analytics through the wrapper behind consent. Framework rules and
probes are in `references/<framework>.md` (`nextjs`: Server Components by default, every Server Action, inline ones
included, exported or not, is a public POST endpoint, `proxy.ts` is optimistic, a `server-only` Data Access Layer with DTOs, bracket params are input).

### error-handling-conventions

[Source](../../plugin/skills/error-handling-conventions/SKILL.md). Loads for error handling in
server and library code, in any language. An error raised while handling another keeps the original as
its cause; a typed result instead of a null or zero value as failure; one error envelope
`{ error: { code, message, details? } }` with a `SCREAMING_SNAKE_CASE` code and no stack trace;
never log and re-raise the same error; no swallowed error without a one-line comment saying why; exceptions are
not control flow. A convention the project documents wins over a rule here on shape and naming (the error
type, the envelope's field names, the logging library); it never permits a swallowed error, a lost cause or
internals in a response. Examples and probes for
TypeScript, Python, Go and PHP are in `references/<lang>.md` beside the skill.

### testing-conventions

[Source](../../plugin/skills/testing-conventions/SKILL.md). Loads for test files (`*.test.*`, `*.spec.*`,
`*_test.go`, `test_*.py`, `*_test.py`, `*_test.ts`, `*Test.php`, `tests/`, `e2e/`). A test pins the
contract, not current behavior; fixtures pin an absolute instant (`2030-01-01T08:00:00Z`); partial
module mocks built on the original; a regression test seen red before the fix; an instant the code compares with the
real clock gets a pinned clock or is made relative to now; a failure only in the full run on a shared database is
order-dependent; a handler captured from `process.once` has its registration asserted through `process.on`; no source
edits while e2e runs against a `next dev` server; the boundary that
could be wrong is not faked; failure messages show the missing record; no raised retries or
timeouts to hide a flaky test. A test of new behavior is seen red by running it against the unchanged
code; a test that pins existing behavior is seen red by a one-edit mutation undone by hand, never with
`git checkout`, `git restore` or `git stash`; the user is asked when auto mode refuses that edit. A convention the project documents wins on layout and tooling (file names,
the mock library, the fixture format); it never permits a regression test that was not seen red, a skipped
test or a raised retry.

### monitoring-conventions

[Source](../../plugin/skills/monitoring-conventions/SKILL.md). Loads for metrics, alerts,
SLOs and the infrastructure code that declares them (its `paths` match alert, monitoring and infrastructure files, not
application code; the log and health-check rules apply once it is loaded). Alert on symptoms, not causes; page on SLO burn rate where an
SLO exists; tune or remove an alert that fired three times without action; a runbook link on every paging alert;
`/health` without a database query, `/ready` for dependencies; structured log events with a request or trace ID; no
personal data or secrets in logs; the metric ships with the feature.

### defensive-coding-conventions

[Source](../../plugin/skills/defensive-coding-conventions/SKILL.md). Defect classes that ship past
review, used as checks on a change: the persistence condition equals the validation condition;
per-side-effect error isolation in webhook and event handlers; a state fix covers every writer and
a read-side security fix every reader (grep the field or model, not the function); a multi-outcome
status is not collapsed to a boolean; external input is shape-validated before computing; cost
inputs have no silent default; per-clone setup lives in a script; build artifacts are verified, not
only the exit code; migrations are forward-only unless the project says otherwise; numeric promises in docs are re-checked after a rewrite; an ordering constraint
carries its reason; a guard that greps a command matches both its raw lines and a view joined only
after a continuation; an idempotency key is claimed with a status; check and act share one transaction; `LIMIT` has an `ORDER BY`; cleanup covers
setup; redaction runs before truncation; money is integers in the smallest unit; only safe calls are
retried, in one layer; authorization reads server-held facts.

### comments-conventions

[Source](../../plugin/skills/comments-conventions/SKILL.md). Loads when writing or reviewing code comments in TypeScript, JavaScript, Python or shell files. No comment by
default (rename or extract first); never restate the next line or explain the change; a comment
only for a past bug, a directive with its reason, the reason a swallowed error is correct, or a non-obvious platform fact, in one line; a docstring
or JSDoc block only when a linter, a documentation generator or the project's own public API asks for it, stating what the
signature does not show; update or delete the comment with the code it describes. It governs only the comments the agent adds and leaves
existing ones alone, so project-init does not audit it.

## Related

- [functional-spec.md, Skills](../product/functional-spec.md#2-skills): what each skill does and never does without approval.
- [agents.md](agents.md#who-dispatches-each-agent): which skill dispatches which agent.
- [configuration.md](configuration.md): the lines and paths the skills read and write.
- [development.md, Adding or changing a skill](../development.md#adding-or-changing-a-skill): the contributor steps.
