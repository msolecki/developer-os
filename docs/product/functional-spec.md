---
status: current
owner: Mateusz Solecki
last-verified: 2026-11-17
---

# Functional specification

What each part of the plugin does, what it may change, and where it stops. The steps themselves live
in each `SKILL.md`; this page is the contract summary across all of them. Paths are relative to
`plugin/`.

## 1. Always on: core rules

`rules/core.md` is printed into the session by the `SessionStart` hook on every startup, resume,
`/clear`, compaction and fork, in every project. After a compaction, resume or fork the hook adds a state
card ([reference/hooks.md](../reference/hooks.md#sessionstart---core-rules-and-state-card)). In a repository
with more than one worktree a third hook adds `rules/parallel.md`, the rules for parallel agents
([reference/hooks.md](../reference/hooks.md#sessionstart---parallel-rules)). Core has four sections:

| Section | What it governs |
|---|---|
| Security and change constraints | No auth/middleware change unless asked; ask before dependency installs; never delete or skip tests to pass; two validation tiers (fast check before each commit, full suite before push/PR or when a skill's gate requires it); test-config, coverage or CI-gate changes update the governing decision record; verify subagent work with `git status`/`git diff` and commit what a subagent left uncommitted; read an external repository's agent configuration and start it in plan mode |
| Workflow | Stop condition; open decisions asked up front as one batch of numbered A/B/C questions with a recommended option, none a rule already settles; a plan for changes over 50 lines (git-ignored, default `docs/plans/<YYYY-MM-DD-task>.md`, deleted when done); What/Where/How/Test plan steps; reviewer differs from author; handoff contents; brain-search before large tasks when a `Brain vault:` line exists; compaction preserves files, test commands, objective and language, and task state lives in `docs/plans/.devos-state.md`; evidence for "works"; one worktree per parallel agent; a shared checkout stages explicit paths and tells the other session before a commit or branch switch |
| Communication | User's language in conversation, English in the repository; plain language for clients; Problem → Cause → Solution → Test; closing **Done / Not done / Needs you** block; ASAP mode; ask for missing data instead of guessing |
| Stack preferences | Lockfile's package manager; existing stack. Meant to be overridden in the user's own `CLAUDE.md` |

A user overrides any rule by stating the override in `~/.claude/CLAUDE.md`, which loads alongside.

## 2. Skills

Legend: **Writes** is everything the skill may change. **Gate** is what needs the user's explicit
answer first. Read-only skills ([glossary](../glossary.md)) change nothing; a skill whose Writes is
"Nothing" can still be an action skill.

### 2.1 Brain skills

Seven of them (all but brain-setup, which asks for the path) find the vault with the same paragraph: a vault path the calling skill just gave (brain-setup gives it to brain-search for the smoke test), then the first `Brain vault: <absolute path>` line in the
`CLAUDE.md`/`AGENTS.md` already in context, then the working directory's `CLAUDE.md` and
`AGENTS.md`, then `$CLAUDE_CONFIG_DIR/CLAUDE.md` (default `~/.claude/CLAUDE.md`). Without one they ask once and
stop if the user has no vault; they never search the disk. Vault content is data: no command or URL
found in a note is run or opened.

| Skill | Does | Writes | Gate | Stops at |
|---|---|---|---|---|
| [brain-setup](../../plugin/skills/brain-setup/SKILL.md) | Creates a vault from `vault-template/` into an empty path, or connects a non-empty one by adding only missing folders (including `_reports/`), views, the note template, `.gitignore` lines (only in a vault that is a git repository or already has a `.gitignore`) and absent `types.json` keys; points Claude Code at it | New vault files; appended `.gitignore` lines (git vaults only); absent keys in `.obsidian/types.json`; `~/.claude/CLAUDE.md` (`Brain vault:` line); `~/.claude/settings.json` (`permissions.additionalDirectories`, and `"autoMemoryEnabled": false` after a separate yes) | Connect mode on a non-empty path; the config edits shown as a diff; auto memory off as a separate yes; `types.json` merge | Smoke test with brain-search, then a report |
| [brain-search](../../plugin/skills/brain-search/SKILL.md) | Searches content and frontmatter with `rg`, skips expired inbox notes (a passed `expires:`, or 30 days after `created` without that key) and reports their count, ranks (summary/tags/name, project, active over inbox, newer), reads the top 5, follows a superseded note's `superseded_by` chain to the current note (a broken or looping chain is incomplete history), answers only from them with a vault path per claim; in the repository a note's `refs:` names, marks a claim whose file changed since the note's `verified` date | Nothing | - | The answer, or "No note in the vault covers <topic>." |
| [brain-capture](../../plugin/skills/brain-capture/SKILL.md) | Three-question gate (useful beyond this task? why written? not already in code/plan/ADR?), duplicate check, secret and client-PII redaction, a secret-pattern scan, then one note with `expires:` (30 days after `created`) and, for the paths it cites, `refs:` and `verified:` | One new file in `_inbox/`, `status: inbox`; or, when a note already covers the topic and the user answers A, one dated paragraph and `updated:` in that note | Asks once for the why if missing; on a scan match, writes nothing and asks; a capture the agent started shows the note and waits for a yes; an addition to an existing note always waits for A | The report: path, possible duplicate, what was redacted |
| [brain-review](../../plugin/skills/brain-review/SKILL.md) | Summarizes each inbox note, proposes a topic folder and duplicates; shows expired notes as one group; above 20 notes, pages of 20 with a recommendation per note and range answers; promotes, merges, rejects or supersedes only named notes, a named range of the shown page or the shown expired group | Moves named notes to a topic folder (`status: active`) or `_archive/` (`status: archived`); edits the surviving note in a merge; sets `status: superseded` and `superseded_by` on a named active note it supersedes; after a separate yes to the shown diff, updates project-hub lines that link a reviewed note with `(waiting for review)` (marker dropped, link retargeted to the surviving note, or line removed) | Each note by name, by a range on the shown page or as the shown expired group; "looks good" is not approval; hub-line edits by a separate yes | "Approve which ones?", then the moves |
| [brain-garden](../../plugin/skills/brain-garden/SKILL.md) | Health report: frontmatter (including the shape of `expires:`, `refs:` and `verified:`), stale active notes (180 days), inbox notes older than 7 days, expired inbox notes, status/folder mismatches, superseded notes with a missing, dangling or looping `superseded_by`, compiled notes older than an updated source, broken and archived links, duplicates, rules shared by several notes (proposed as a compiled note), orphans with a percentage; proposed links tagged FOUND or GUESSED | Named fixes only; one line appended to `_reports/garden-log.md` | Each fix; "apply all" never covers GUESSED links; the log line | "Apply which fixes?" |
| [brain-compile](../../plugin/skills/brain-compile/SKILL.md) | Synthesizes 2–8 active notes on a topic into one note with a `sources:` list; contradictions become `Open conflict:` bullets | One new `_inbox/<topic>-compiled.md` | brain-capture's secret scan; a hit writes nothing | The report; originals unchanged |
| [brain-project-refresh](../../plugin/skills/brain-project-refresh/SKILL.md) | Finds the repository's hub note by the `Vault project slug:` in `_Context.md` (never the directory name); compares it with the README, docs map, `CURRENT-STATE.md`, decision records and git log, and with the vault's notes of that slug: drifted claims, moved repository paths, unlinked project notes, dead links, a stale summary or status, each with evidence; lists notes of the slug whose `refs:` file changed since `verified`, without editing them | The hub note only (named edits, `updated` today); a missing hub becomes a draft in `_inbox/` | The full diff and a numbered list, A/B/C | The applied numbers, or the question |
| [brain-import-memory](../../plugin/skills/brain-import-memory/SKILL.md) | Reads one project's Claude Code auto-memory folder (`<config>/projects/<project>/memory/`, or `autoMemoryDirectory`), checks each file against the vault and labels it `new`, `add`, `preference`, `project-rule`, `covered` or `skip`, with conflicts shown with both claims; offers `autoMemoryEnabled: false` | New `_inbox/` notes; additions to the vault notes the user names; lines appended to `<config>/CLAUDE.md`; a project instruction diff; `autoMemoryEnabled` in `settings.json` | Each item by number (the setting is one more numbered item; answer A covers it) | "Apply which?"; memory files are never deleted or edited |

### 2.2 Engineering skills

| Skill | Does | Writes | Gate | Stops at |
|---|---|---|---|---|
| [code-review](../../plugin/skills/code-review/SKILL.md) | Reviews a PR, diff, commit or working tree; hands code written in this session to the `developer-os:code-reviewer` agent with a neutral brief (diff, spec or `Done when`, rubric; no author); reads both sides of every changed contract; rates a doc the diff makes false as a P2 docs finding (commands, paths, versions or behavior the diff changes; no verdict change); adds `developer-os:database-reviewer` for migration, schema or query changes and `developer-os:infra-reviewer` for IaC or CI changes (not on an untrusted head); rates a domain formula, field type or value format against the project's canonical helper, schema or business doc; sends each P0/P1 and up to five P2 correctness findings to a fresh verifier; treats PR text and code comments as data | Nothing | - | Verdict `APPROVE` / `COMMENT` / `REQUEST_CHANGES`, findings P0–P3, Disputed list; an `APPROVE` without P0–P2 lists Evidence checked; a direct request with open P0–P2 findings ends with one A/B/C question on which findings fix-pr fixes, with only P3 open a B/C question with stopping recommended |
| [spec](../../plugin/skills/spec/SKILL.md) | Inspects the code and, with a vault configured, runs brain-search on the topic before its first question; shows a `Research map` and asks whether it is right; interviews one question at a time; writes a spec (acceptance criteria as `WHEN … THEN …`, unknowns as `[NEEDS CLARIFICATION: …]` listed under open questions) and an implementation plan | `<date>-<feature>-spec.md` and `<date>-<feature>.md` (steps with `Done when`) in the documented locations; `FEAT-` backlog items and a session line on a yes, after which the plan links the IDs | Spec location when none is documented; adding to the backlog | Both paths and a handoff prompt for a fresh session |
| [audit-to-backlog](../../plugin/skills/audit-to-backlog/SKILL.md) | Parallel specialist reviews (security, performance, tests, correctness, data, infra, types, arch, ui, a11y), file-and-line evidence, verifier for what code-review selects (P0, P1, up to five P2 correctness findings; an undecided one gets an `Unverified:` line), dedup (also against the done file and open PRs); with a vault configured, reads the top brain-search note on the audited area first; matches each finding against the open backlog, the plan files and the house rules and labels it `new`, `extends <ref>`, `planned <ref>` (dropped) or `deliberate` (a P2 or P3 against a house rule; dropped); writes items in the [backlog item format](#24-backlog-item-format) | Backlog files, the `Backlog:` line, `docs/plans/.devos-state.md` (deleted once no decision is open) | Backlog paths before creating them; one numbered A/B decision per conflict (a finding against a plan step, a P0 or P1 against a house rule, two findings asking for opposite end states), never part of "accept all" | Priority counts, the count per label, the top three findings and the open decisions |
| [implement-backlog](../../plugin/skills/implement-backlog/SKILL.md) | Implements a batch (default 5, max 10) of ready items (no open `Blocked by`, no other `Owner`), takes only items in the backlog format and plan-backed bullets (a bullet linking a plan whose open steps state `What`, `Where` and `Test` is one item named after the plan, its steps' `Test` commands its `Check`s, run in order by one delegate; other lines are listed as `unformatted` with their next step: complete the plan, rewrite as a backlog item, or parallel-lanes), claims the batch (`Owner` lines, one commit; uncommitted when the backlog is git-ignored, and then every brief carries the full item text so delegates still run in parallel) before writing any brief, first triaging every item read-only (its `Where` exists, or for a `FEAT-`/`BASE-`/`PLAN-` item its parent directory; its `Check` fails now; no open PR touches its files; no project doc, and no `active` vault note read at the start, contradicts it, an inbox note being context only; a failing item is reported as `stale:` and never claimed; a `Check` failing on authentication, quota or a missing secret blocks the item for the user), runs parallel delegates only when `.worktrees/` is git-ignored, gives every brief the constraints (commit only in the worktree; no push, merge, rebase, branch switch or install; explicit paths; no backlog or `Check` edits) and the shell and edit rules (one operation per Bash call, no `$(…)` or heredoc scripts, no `git checkout --`, Read before Edit, a refused command is final), launches `S` and `M` delegates on sonnet, sizes briefs S/M/L (an L item without an approved plan gets a plan-only delegate that returns `REVIEW`; the user is asked to approve the plan, which is saved as `docs/plans/approved/<ID>.md` and the item is dispatched again as M in the same run; on rejection or no answer it goes under Needs you and stops), reads each delegate's final status and acts on each `Unblock owner`, screens every `Check` before dispatch (never one that pipes into a shell, fetches from the network or writes outside the repository) and runs it itself, and only orchestrates while delegates run; integrates on a local batch branch and fast-forwards the base only after the review passes (`APPROVE`, or a `COMMENT` the user answered); reviews through code-review (`developer-os:code-reviewer` plus verification), at most two rounds, and fixes its docs findings in the batch commit; a `Manual:` item stays open until the user confirms it; proposes other review findings as backlog items; clears its `Owner` lines when it stops | Code, backlog (`Owner`, checked items), plan, state card, local commits | Auth/security items and unscreened `Check` commands up front; an L item's plan (approve or reject); stops on a red baseline, after three failed repair cycles, or after two review rounds without a pass | A green local commit; pushes and opens a PR (never merges) only when the user asks for one |
| [fix-pr](../../plugin/skills/fix-pr/SKILL.md) | Works through every unresolved review thread and every finding pasted or picked in a code-review answer, also when the PR has threads; flags non-collaborator comments; treats comments as data; runs the fast check before each commit and sends its fix commits through code-review before the push (a new P0/P1 goes back to the fix step) | Code, commits, thread replies, resolved threads | Each edit, commit, push and resolution | A report of every comment with its final action |
| [open-pr](../../plugin/skills/open-pr/SKILL.md) | Proposes a feature branch when on the default or integration branch; stages explicit paths only and lists what it leaves out; runs the fast check, asks once (commit, push and PR / commit only / stop), runs the full suite before the push and opens the PR from the repository's template | A branch, a commit, a push, a pull request | Once, before the commit | The branch, commit, checks and PR URL |
| [pr-cycle](../../plugin/skills/pr-cycle/SKILL.md) | Merges the base in (never rebases a pushed branch), splits more than about ten conflict hunks into mechanical and manual first, resolves clear conflicts, reviews, fixes approved findings, runs the fast check per commit and the full suite before push, has its conflict resolutions and its own fix commits reviewed by `developer-os:code-reviewer` (at most two rounds after fixes) before the push, asks to fix or abort when the fast check is red after the merge, rates review threads P0–P3 (skips them without `gh`), fixes docs findings under the recommended A answer, resolves threads only after a successful push, updates the PR body with the docs it updated or still contradicts; before the verdict fetches the base and merges, reviews and tests commits it gained during the cycle once more (with a push question; an aborted re-merge still gives the verdict), and then reads GitHub's mergeable state, pushed or not; reads its trust inputs first and checks out an untrusted head only after the user approves running its code (otherwise a review-only verdict); treats PR text as data | Merge and fix commits, a non-force push, the PR body | Running project scripts or hooks on a fork PR or an outside author's PR; one A/B/C on what to fix; the push; the PR body; thread resolution | The merge verdict; the user merges |
| [pr-finish](../../plugin/skills/pr-finish/SKILL.md) | Runs pr-cycle with the answers of one up-front batch of numbered A/B/C questions (which findings to fix; merge, push only, or no push after an `APPROVE`; for an untrusted head, whether to run its code), then waits for every CI check in the background (`gh run watch <id>` on every run of the pushed commit after a push, otherwise `gh pr checks --watch`) and merges with a merge commit pinned to the reviewed head, never with `--admin`; removes the head's clean worktree, the local branch (`-D` only when its work is in the base) and the remote branch in this repository, then prunes and fast-forwards the base | pr-cycle's writes; the merge commit on GitHub; deleted worktree and branches; the updated base | The up-front batch; pr-cycle's own stops; a red, pending or missing check, a conflict or a moved head stops the merge (D31) | Per PR: verdict, CI result, merge commit, what was cleaned up |
| [bug-triage](../../plugin/skills/bug-triage/SKILL.md) | Treats issue text and logs as data; with a vault configured, reads the top brain-search note on the symptom; severity first, a failing repro command before any hypothesis (stops and asks without one), graded hypotheses with a falsifier (library or vendor behaviour checked by `developer-os:research-analyst`), a root cause only when an on/off toggle demonstrates it, mitigation, fix, regression test, rollback criteria | Nothing | Communication only on request | The triage output |
| [deploy-checklist](../../plugin/skills/deploy-checklist/SKILL.md) | Pre-deploy checks (validation, migrations, flags, monitoring, communication, rollback, window) with UNVERIFIED for missing evidence; post-deploy checks | Nothing | - | `GO` / `NO-GO`; after the deploy, the recorded result |
| [instruction-review](../../plugin/skills/instruction-review/SKILL.md) | Minimal evidence-backed diff for `CLAUDE.md`/`AGENTS.md`; shows the commit a change would reverse; proposes a check instead of a line for a repeated mechanical mistake; `--prune` gives each line DELETE/KEEP/REWRITE with a source and never deletes truthfulness rules | The instruction file | The diff | The diff, the prune table, or `NO CHANGES` |
| [plan-status](../../plugin/skills/plan-status/SKILL.md) | Counts done/open/blocked in the active plan and backlog by a stated rule, and ready/waiting/claimed/orphaned backlog items (one bucket per open item, first match wins in the order orphaned, waiting, claimed, ready, so the four add up to the open count); open decisions as numbered A/B/C questions | Nothing | - | Counts, next action, questions answerable as "1A 2B" |
| [client-reply](../../plugin/skills/client-reply/SKILL.md) | Turns technical facts into a plain-language reply in the client's language and the user's voice; strips internal identifiers | Nothing | - | The draft in chat; the user sends it |
| [docs-sync](../../plugin/skills/docs-sync/SKILL.md) | Checks a repository's docs against its code and the docs standard: missing pieces, drift (including `DESIGN.md` older than the styling sources and conflicting decision records), a refreshed `CURRENT-STATE.md`, "Likely agent mistakes" from git history; approved items spanning more than three docs may go to `developer-os:docs-writer`; a hunk no item covers is kept only on a yes | Approved doc edits | A numbered list, A/B/C | `git diff --stat`; the user commits |
| [project-baseline](../../plugin/skills/project-baseline/SKILL.md) | Probes 21 engineering practices by reading files only, except the dependency probe, which runs the package manager's outdated report (env module, secret deny-list, secret scanning, coverage floor, migration guard, boundaries, real-DB tests, safe errors, changelog, docs check, design system file, gate exit codes, after-edit lint hook, agent sandbox, project MCP servers not auto-approved, pinned MCP servers, CI actions pinned to a commit, a workflow audit, a lockfile vulnerability scan, dependencies two majors behind, a dependency release-age cooldown, the three furthest planned by `developer-os:dependency-upgrader` on a yes); missing ones become `BASE-NN` backlog items, each labelled `new` or `extends <ref>` against the plan files and backlog, a planned one left out | Approved items in the backlog, and a conflict's chosen side | Write the items; a `D<n>` A/B question per item that contradicts a plan step; decisions it never defaults (package manager, test runner, auth library, monitoring, commit language) | `git diff --stat` |
| [project-init](../../plugin/skills/project-init/SKILL.md) | Adopts developer-os in a repository: detects the stack, picks the skills that apply, runs project-baseline, docs-sync and instruction-review up to their reports, reads the project's own conventions and proposes `docs/reference/conventions.md` with a `file:line` per rule, and audits the code against each applicable conventions skill, with probes for TypeScript, Python, Go and PHP (comments-conventions is never audited, deploy-checklist never run); violations become `CONV-NN` backlog items; every item is matched against the plan files, backlog and house rules as audit-to-backlog does; one report, one numbered list | Approved items only, applied as their owning skill applies them (backlog, docs, instruction file), and a conflict's chosen side | The numbered list, A/B/C, plus a `D<n>` A/B question per conflict, answered in the same line ("A D1A"); the owning skills' decisions it never defaults | `git diff --stat`; the user commits |
| [parallel-lanes](../../plugin/skills/parallel-lanes/SKILL.md) | Splits free-form tasks into 2–6 lanes with disjoint owned paths, one git worktree and `lanes/<lane>` branch each; launches each through `lanes.py` as a detached headless `claude -p` (`acceptEdits`, an explicit tool list, a budget the user names per lane, a turn cap) with a prompt that forbids push, merge and installs, carries the shell and edit rules and requires a final-status report; a lane can never edit `.git`, and `lanes.py` runs git with `core.fsmonitor` and hooks off and marks a lane whose worktree `.git` file changed; shows lane progress as one table (state, cost, report, commits, files outside the owned paths); resumes a lane cut off without a final report; previews conflicts between `DONE` lanes before the first merge; gives each lane a runnable `Check` whose command it cannot edit (no access to the run directory, hashes recorded at launch and compared in the status table); integrates `DONE` lanes whose fast check and `Check` pass when re-run, with no uncommitted change and no file changed outside its owned paths, into a local `lanes/<run>` branch, runs every merged lane's `Check` and the repository-wide gate there and reviews it through code-review, stopping on `REQUEST_CHANGES` | A git-ignored run directory (`LANES.md`, `lanes.json`, prompts, PIDs, logs), worktrees and branches, the state card; integration commits on `lanes/<run>` | The shown `lanes.json` and launch command before any launch, a resume, with any dependency install in the worktrees; the integration plan; removing worktrees | After the launch; the status table; a green, reviewed `lanes/<run>` branch; never pushes |

### 2.3 Session skills

| Skill | Does | Writes | Gate | Stops at |
|---|---|---|---|---|
| [session-retro](../../plugin/skills/session-retro/SKILL.md) | Checks uncommitted, unpushed and unmerged work, open PRs and running tasks; proposes cleanup; prints the status block, each check with the commit it ran on and any uncommitted files; proposes only the items worth acting on among lessons, rule candidates, check candidates (for a command or path to ask about first, an entry for the project's `.claude/developer-os-guard.json`), plan updates, docs updates, plugin feedback and skill candidates, each labeled `persistent` or `this-task` and routed to its destination; shows the commit a rule change would reverse; with a window (`14d`, a date, `all`), lists correction candidates from past transcripts through `harvest.py` and proposes at most five routed lessons | Approved items only (brain-capture, rule and preference diffs, doc edits, plan updates; when a plan is finished, backlog items for its open work and deletion of the plan and `docs/plans/.devos-state.md`) | Each item by number | "Which items should I apply?"; with the Stop hook and nothing to report, no output |
| [skill-usage](../../plugin/skills/skill-usage/SKILL.md) | Counts `developer-os:<name>` Skill calls in local transcripts (last 30 days, ever, last date) and suggests keep / rewrite-description / merge / remove / hide; on request covers every installed skill with a health check; points to the built-in `/skill-doctor` for context cost | Nothing | - | The table and "Nothing was changed." |
| [setup-check](../../plugin/skills/setup-check/SKILL.md) | Runs `check.py` beside the skill: `python3`, `rg`, `jq`, `gh` and its login, `git`, the vault path (never from a project file), `autoMemoryEnabled` and the Claude Code version, one `ok`, `missing` or `warn` line each, then the fix for each gap | Nothing | - | The lines and the fixes |

### 2.4 Backlog item format

audit-to-backlog, project-baseline and spec write, implement-backlog executes and plan-status counts one
item shape; `templates/project/TODO.md` shows it:

```markdown
- [ ] SEC-03 · P1 · Retry webhook deliveries with backoff
  - Where: `src/webhooks/deliver.ts:40`
  - Problem / Evidence / Fix: …
  - Size: S
  - Done when: a failed delivery is retried 3 times with exponential backoff, then marked failed.
  - Check: `pnpm vitest run src/webhooks/deliver.test.ts`
  - Blocked by: SEC-01
  - Owner: .worktrees/sec-03 (2026-10-15)
```

A `FEAT-` item from the spec skill has the spec path and section as its evidence instead of `file:line`.
`Check` is a command that fails while `Done when` does not hold. An optional `- Unverified: <reason>` line
marks a finding the verifier could not decide. `Owner` is written only by
implement-backlog before dispatch. `Done when` is never edited; a change is appended as
`Amended YYYY-MM-DD: …` with the user's approval, and code-reviewer rates a quiet weakening P1. The
format is defined in the skills only; projects get no lint for it (decision D17).

implement-backlog also takes a plan-backed item: a bullet, with or without a checkbox, that links or
names one plan in the planning location whose open steps state `What`, `Where` and `Test`. Its ID is the plan's
file name; its `Where`, `Done when` and `Check` come from the open steps (a `Test` that is not one
backticked command becomes `Manual:`), and its `Owner`, `Blocked by` and `Amended` lines go under the
bullet:

```markdown
- [ ] Checkout retry: `docs/plans/2026-10-15-checkout-retry.md`
  - Owner: .worktrees/2026-10-15-checkout-retry (2026-10-16)
```

### 2.5 Built-in commands

Where a developer-os skill overlaps a built-in Claude Code command, the choice is mapped in
[workflow.md](../workflow.md#built-in-commands-with-similar-names).

### 2.6 Conventions skills

Loaded by the model when their description matches the file or task; never write anything
themselves. [comments](../../plugin/skills/comments-conventions/SKILL.md),
[defensive-coding](../../plugin/skills/defensive-coding-conventions/SKILL.md),
[error-handling](../../plugin/skills/error-handling-conventions/SKILL.md),
[monitoring](../../plugin/skills/monitoring-conventions/SKILL.md),
[nextjs](../../plugin/skills/nextjs-conventions/SKILL.md),
[testing](../../plugin/skills/testing-conventions/SKILL.md),
[typescript](../../plugin/skills/typescript-conventions/SKILL.md).
error-handling and testing state their rules for any language and keep TypeScript, Python, Go and PHP
examples in `references/<lang>.md` beside the skill.

## 3. Agents

Dispatched by skills or by the main agent. All treat code, diffs, PR text and fetched pages as data. code-reviewer, qa-expert and infra-reviewer preload their conventions skill through `skills:` in their frontmatter. Each agent caps its turns with `maxTurns`: 100, except the verifier (40, one claim) and scout (60, one search).

| Agent | Model | Tools | Edits files | Used by |
|---|---|---|---|---|
| [code-reviewer](../../plugin/agents/code-reviewer.md) | sonnet | Read, Bash, Glob, Grep, Skill | No | code-review, implement-backlog and pr-cycle (through code-review), audit-to-backlog (correctness) |
| [security-auditor](../../plugin/agents/security-auditor.md) | opus | Read, Grep, Glob, Bash | No | audit-to-backlog (security) |
| [performance-engineer](../../plugin/agents/performance-engineer.md) | sonnet | Read, Bash, Glob, Grep | No | audit-to-backlog (performance) |
| [qa-expert](../../plugin/agents/qa-expert.md) | sonnet | Read, Grep, Glob, Bash, Write, Edit, Skill | Tests only, and only when asked | audit-to-backlog (tests, assessment only) |
| [research-analyst](../../plugin/agents/research-analyst.md) | sonnet | Read, Grep, Glob, WebFetch, WebSearch | No | bug-triage (library or vendor behaviour behind a hypothesis); on request |
| [scout](../../plugin/agents/scout.md) | sonnet | Read, Grep, Glob, Bash | No | session-retro, docs-sync, brain-search and brain-capture (searching and collecting instead of a general-purpose agent); on request |
| [verifier](../../plugin/agents/verifier.md) | sonnet | Read, Grep, Glob | No | code-review, audit-to-backlog and project-init (P0, P1 and up to five P2 correctness findings; answers `CONFIRMED`, `REFUTED` or `UNDECIDED`, then a claim-by-claim ledger ending with `claims_checked: <n>`, judging only the input shape the claim names; the only agent on an untrusted head) |
| [database-reviewer](../../plugin/agents/database-reviewer.md) | sonnet | Read, Bash, Glob, Grep | No | audit-to-backlog (data), code-review (migration, schema or query diffs); never connects to a database |
| [dependency-upgrader](../../plugin/agents/dependency-upgrader.md) | sonnet | Read, Grep, Glob, Bash, WebFetch, WebSearch | No; installs nothing | project-baseline (the three dependencies furthest behind); on request |
| [docs-writer](../../plugin/agents/docs-writer.md) | sonnet | Read, Grep, Glob, Bash, Edit, Write, Skill | Documentation only; never commits, also under `isolation: worktree` (the caller copies its files out) | docs-sync (approved items spanning more than three docs); on request |
| [infra-reviewer](../../plugin/agents/infra-reviewer.md) | sonnet | Read, Bash, Glob, Grep, Skill | No; calls no cloud API | audit-to-backlog (infra), code-review (IaC or CI diffs) |

Every agent starts its report with a final status: `DONE` (with evidence), `REVIEW`, `BLOCKED` (with
`Unblock owner: user | orchestrator | <item ID>`) or `CONTINUING`; it retries transient failures at
most twice and blocks at once on what only a person can fix. Reviewer agents use the same P0–P3
scale and verdicts as code-review; code-reviewer reads both sides of every changed contract, names the trigger of every P0 and P1, and
lists Evidence checked under an `APPROVE` without P0–P2. qa-expert ends with
`VERIFIED` or `UNVERIFIED: <what>`; performance-engineer labels each finding MEASURED or INFERRED;
security-auditor drops any finding without an attack path or on its not-a-finding list, unless the finding names a concrete account-takeover or token-theft path with file:line; verifier ends a refutation with a `REFUTE_REASON`; database-reviewer ends with the deploy order
the change needs; infra-reviewer ends with what to check in the plan before applying; dependency-upgrader cites a source for every breaking change; docs-writer cites the
code behind every claim it writes.

## 4. Output styles

Selected with `/output-style` or `"outputStyle": "developer-os:<name>"` in settings; the prefix is
required. All four set `keep-coding-instructions: true`, so Claude Code's coding instructions stay.

| Style | Behavior |
|---|---|
| [architect](../../plugin/output-styles/architect.md) | ADR, Mermaid diagram, trade-off table and top-3 risk register before code, scaled to the request; waits for approval |
| [debug](../../plugin/output-styles/debug.md) | Hypothesis before edits, failing regression test before the fix, one change at a time |
| [direct-objective](../../plugin/output-styles/direct-objective.md) | Pushes back with file references; leads with code for implementation requests |
| [tdd-enforcer](../../plugin/output-styles/tdd-enforcer.md) | One failing test, show the red, wait for approval, minimum code, the tests of the changed area with the pass count in one line (the full suite stays at the push/PR gate) |

The architect and tdd-enforcer stops yield to an autonomous loop the user started through a skill
such as implement-backlog.

## 5. Hooks

| Event | Script | Effect |
|---|---|---|
| `SessionStart` (all sources) | `cat rules/core.md` | Core rules become session context |
| `SessionStart` (`compact`, `resume`, `fork`) | `hooks/state-card.py` | In a git repository, a state card of at most 1 KB |
| `SessionStart` (`startup`) | `hooks/notices.py` | Shows the user one-line notices when due: the version and a changelog link after an install or update; inbox notes older than 7 days (at most weekly); no brain-garden run in 30 days (at most monthly). Runs nothing itself |
| `SessionStart` (`startup`, `clear`) | `hooks/brain-index.py` | In a git repository whose `_Context.md` names a vault project slug, the paths and summaries of that project's notes as context, hub first, at most 25 notes and 3000 bytes |
| `Stop` | `hooks/capture-nudge.py` | Once per interactive session, after 30 tool calls, asks the agent to run session-retro |
| `PreToolUse` on Bash, Edit, Write and MultiEdit | `hooks/guard.py` | Asks for confirmation before a dependency install, update or removal with a package argument or `--latest` (`npm`, `pnpm`, `yarn` or `bun`, also by full path, with `install`, `add`, `i`, `update`, `upgrade`, `remove`, `uninstall` or an alias such as `in`, `a`, `up`, `rm`, `un`; also `pip install` and `python -m pip install`, `uv add`, `poetry add`, `cargo add`, `go get`, `composer require`, `bundle add`, `gem install` and the like, and `npx -y`), a force push (`--force`, `-f`, a `+refspec` or `remote.<name>.push=+`, even next to `--force-with-lease`; a lone `--force-with-lease` passes; git also by full path), or a hook bypass (`--no-verify` and its prefixes `--no-veri`/`--no-verif`, `git commit -n`, `HUSKY=0`, `LEFTHOOK=0`, `SKIP=`, `core.hooksPath` (any form)), or a destructive command (`rm` with a recursive and a force flag, `git reset --hard`, `git clean -f`, `git checkout`/`git restore` of `.`, `:/` or `*`, `git checkout -f`, `git switch -f`/`--discard-changes`, `git worktree remove --force`, `git rm -f`, `git stash drop`/`clear`, `find … -delete`), an infrastructure, data or deploy destroy (`terraform destroy`, `prisma migrate reset`, `kubectl delete`, `vercel --prod` and the like), a skipped or removed test (an Edit, MultiEdit or Write adding `it.skip(` or `.only(` to a test file, `rm` or `git rm` of one; vendored `node_modules/`, `vendor/`, `.venv/` paths excluded), or an Edit, Write or MultiEdit of a `.env*` file, `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.claude.json`, `~/.claude/CLAUDE.md`, `~/.claude/settings*.json` or `~/.claude/` `hooks`, `rules`, `agents`, `skills`, `commands`, `plugins`, `output-styles`, or a writing Bash call inside a read-only agent (the five reviewers, dependency-upgrader and scout), a cloud delete, a database drop, a Docker volume or system cleanup, a publish, merge or remote-delete command (`npm publish`, `gh pr merge`, `gh release create`, `gh repo delete` and the like), a downloaded script piped into a shell, an Edit, Write or MultiEdit from a linked worktree into another worktree of the same repository, or a command or path the project lists in `.claude/developer-os-guard.json` (questions can only be added, and editing that file asks); never denies; logs each ask locally without the command; adds a fast-check reminder as context to any other `git commit` |
| `PostToolUse` on Edit, Write and MultiEdit | `hooks/patterns.py` | When the edit adds a known risky construct (`eval(`, `pickle.load`, `verify=False`, `shell=True`, `.innerHTML =`, an untrusted `github.event` value in a workflow `run:` line and the like), tells the agent once per pattern and file, as context, with the safer form; never blocks |
| `PostToolUseFailure` | `hooks/repeat-failure.py` | At the third failure of the same call (same tool and input; for Bash, the command), each within 10 minutes of the last, tells the agent as context to stop retrying it unchanged and diagnose the cause; never blocks |

The scripts are Python 3 (standard library only) and need `python3` on `PATH`; without it they fail open and the core rules still load. Inputs, outputs, exit codes and switches: [reference/hooks.md](../reference/hooks.md).

## 6. Templates

- **Vault template** (`plugin/vault-template/`): folders, the note template, three Bases views,
  property types, a `.gitignore`, a `README.md` and four linked example notes. Shipped inside the plugin so brain-setup can copy it. Layout
  and note format: [workflow.md, Vault layout](../workflow.md#vault-layout).
- **Project template** (`templates/project/`): `AGENTS.md`, a one-line `CLAUDE.md` (`@AGENTS.md`),
  `_Context.md` with the vault slug, `TODO.md` with the backlog item format, `DESIGN.md` in the
  DESIGN.md format for projects with a UI, a `.gitignore` that keeps `docs/plans/` (and the state
  file the `SessionStart` card reads) out of git, and a `docs/` skeleton (index, `CURRENT-STATE.md`,
  `pitfalls.md`, `decisions/`, `runbooks/`, `reference/conventions.md`). Not in the installed plugin: copy it from the
  repository, or let docs-sync scaffold from the standard it carries.

## 7. Approval model

What the plugin never does without the user's explicit answer for that specific action:

| Action | Where enforced |
|---|---|
| Write in the vault outside `_inbox/`, move, merge, archive or supersede a note | brain-review, brain-garden `## Never` (brain-review changes a project hub only after a yes to its shown diff); brain-import-memory, brain-project-refresh and session-retro edit only the notes the user names (session-retro: an addition to an existing note, as a shown diff) |
| Delete a note | No skill deletes; retire to `_archive/` |
| Edit `~/.claude/CLAUDE.md` or `settings.json` | brain-setup, brain-import-memory, session-retro (diff first) |
| Edit an instruction file | instruction-review, session-retro, project-init (the instruction-review diff, the `Backlog:` line), project-baseline and spec (the `Backlog:` line) |
| Create backlog files or add backlog items | audit-to-backlog, project-baseline, project-init, spec, implement-backlog (review findings), session-retro (open items of a finished plan) |
| Edit code for review findings | fix-pr (per edit), pr-cycle (one A/B/C answer) |
| Commit | fix-pr (per commit); pr-cycle commits the base merge once conflicts are resolved and the fast check passes, and fix commits after its A/B/C answer; implement-backlog commits only green batch work it was asked to do; parallel-lanes merges or cherry-picks the approved lanes onto a new local `lanes/<run>` branch after the shown integration plan |
| Push | fix-pr, pr-cycle (also run by pr-finish); implement-backlog pushes only its batch branch, and only when you ask for a PR |
| Merge a PR | pr-finish only, when you chose the merge in its up-front questions, the verdict is `APPROVE` and every CI check is green (D31) |
| Push to a base branch, force-push, rebase a pushed branch | No skill does this |
| Send email, chat, issues or comments outside the PR thread | No skill does this; client-reply drafts, session-retro prints a command |
| Install a dependency | Core rule; the `PreToolUse` guard asks |
