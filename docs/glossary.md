---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-23
---

# Glossary

Terms used across the developer-os docs, skills and agents, with the meaning they carry here. A term with its own
reference page links there: agents in [reference/agents.md](reference/agents.md), rule files in
[reference/rules.md](reference/rules.md), output styles in [reference/output-styles.md](reference/output-styles.md).

| Term | Meaning |
|---|---|
| Skill | A set of instructions the agent loads when a request matches its description, such as code-review for "review my changes". |
| Agent | A separate Claude session with one job and its own tools, such as code-reviewer; the one that reviews code did not write it. |
| Hook | A script Claude Code runs at a fixed moment: a session start, before or after a tool call, at the end of a turn. |
| Guard | The hook that reads each command or file edit before it runs and asks you about the risky ones; it never blocks on its own. |
| Action skill | Any skill that is not read-only. It must end with `## Stop point` and `## Never`, even when, like bug-triage, deploy-checklist and client-reply, it writes nothing itself. |
| Read-only skill | A skill exempt from the `## Stop point`/`## Never` check (`read_only` in `scripts/check.sh`): brain-search, plan-status, setup-check, skill-usage and the `*-conventions` skills. It writes nothing in the repository, changes no git state and runs no `git worktree add`, `commit`, `push` or `merge`; the check fails one that does. |
| Conventions skill | A `*-conventions` skill with stack- or file-specific rules, loaded when its description matches the work; its `paths:` globs name the files it applies to (D27). |
| Stop point | An action skill's `## Stop point` section: where the skill stops and waits for the user. |
| Never section | An action skill's `## Never` section: what the skill must not do, whatever the request. |
| Plugin option | A setting declared in the plugin's `plugin.json` (`brain_vault`, the hook switches, `reviewer_model`, `verifier_model`), set in `/config` or the plugin's configuration dialog and read only from user-level settings. |
| Core rules | `plugin/rules/core.md`, printed into every session by the `SessionStart` hook. |
| Brain, vault | The user's Obsidian vault of Markdown notes, the agent's long-term memory. |
| `Brain vault:` line | `Brain vault: <absolute path>` (a leading `~` works) in the user-level `CLAUDE.md`; how skills find the vault when the optional `brain_vault` plugin option is unset. |
| Inbox note | A note an agent created in `_inbox/`. With the user's yes to its text at capture it is `status: active` and stays in `_inbox/` until brain-review files it; with the answer `inbox` it is `status: inbox`, unreviewed, a draft rather than a fact, and expires 30 days after `created` (its `expires:` date): brain-search then skips it and brain-review offers to archive it. |
| Promote | Move an inbox note the user names to a topic folder, as `status: active` (brain-review). |
| Archive | Move a note to `_archive/` with `status: archived`. The plugin's replacement for deletion. |
| Superseded note | A note replaced by a newer one: `status: superseded` and `superseded_by: "[[note]]"`, kept in its topic folder as history. |
| Compiled note | A brain-compile note synthesized from at least two active notes, with a `sources:` list, a `compiled:` date (the day the sources were read) and the `compiled` tag. |
| Stale note | An active note whose `updated` is more than 180 days old. |
| Orphan | A note outside `_inbox/` and `_archive/`, not superseded, that no wiki link targets. |
| FOUND / GUESSED | brain-garden's tag on a proposed link: stated in both notes, or inferred. "Apply all" covers only FOUND. |
| Vault project slug | The `project:` value for a repository's notes, recorded in its `_Context.md`. |
| P0–P3 | The single severity scale, as the skills and agents state it: P0 = exploitable security defect, data loss, or production down; P1 = wrong behavior on a common path; P2 = edge-case defect or meaningful maintainability risk; P3 = minor or cleanup. |
| Verdict | `APPROVE`, `COMMENT` (an open question decides P0/P1) or `REQUEST_CHANGES` (an open P0/P1). |
| Fresh verifier | An agent that did not produce a P0/P1 finding or one of up to five P2 correctness findings and sees only the claim, asked to disprove it: the read-only `verifier` agent. |
| Disputed | A finding the verifier refuted; listed with evidence, does not block the verdict or enter the backlog. |
| Fast check | Lint, types and tests of the changed area, run before every commit. |
| Full suite | The project's complete validation, run before a push or PR, or when a skill requires it; never mid-task on your own. The one term for what skills also call the gates, the whole gate, full validation or the repository-wide gate. |
| The check | This repository's `bash scripts/check.sh`: its full suite, run before every commit here and in CI. In a user's project, "check" alone is a backlog item's `Check` (below) or the fast check; say "fast check" or "full suite" for the two validation tiers, and keep "gate" for an approval a skill waits on. |
| Status block | The closing **Done / Not done / Needs you** block the core rules require. |
| Backlog | The todo and done files named by the `Backlog:` line (default `TODO.md`, `TODO-done.md`), with P0–P3 sections and implementation sessions. |
| `BASE-NN` | A backlog item ID created by project-baseline. |
| Item ID | A backlog item's category prefix and number (`SEC-03`), unique across the todo and done files. |
| Done when | A backlog item's acceptance criterion; never edited, only amended by an appended dated line. |
| Check | A backlog item's command that fails while its `Done when` does not hold. |
| Owner | The worktree an item was dispatched to, with the date (in a tracked backlog, also the `git config user.name`); written only by implement-backlog. |
| Awaiting | A backlog item's `Awaiting:` line: the item waits on the user (a manual check to confirm, a plan decision) and is not dispatched; written by implement-backlog, or by the user to hold an item. Confirming a check closes the item; approving a plan dispatches it. |
| Ready / waiting / awaiting you / claimed / orphaned | An open backlog item's one bucket, checked orphaned, waiting, awaiting you, claimed, ready: no open blocker, no `Awaiting` line and no owner / an open `Blocked by` / an `Awaiting` line / an owner of 7 days or less / an owner older than 7 days. |
| Final status | The first line of every agent report: `DONE`, `REVIEW`, `BLOCKED` (with an unblock owner) or `CONTINUING`. |
| Evidence checked | The files read and commands run that a reviewer lists under an `APPROVE` with no P0–P2. |
| State card | The task state the `SessionStart` hook prints after a compaction, resume or fork, from the state file and git. |
| State file | `docs/plans/.devos-state.md`, git-ignored, one `## <skill>` section per running skill; the source of the state card. |
| Surface | The public names in `plugin/SURFACE.txt`: skills, agents, output styles, hook events and scripts. |
| Active plan | The most recently updated plan in the planning location whose task is not done. |
| Nudge | The `Stop` hook's request to run session-retro after 30 tool calls since the start or the last retro, at a turn that ends a task. |
| Routine | A Claude Code cloud session on a schedule or API trigger; used optionally for phone capture and a weekly vault brief. |
| Eval, Δ | A `claude plugin eval` case; Δ is the with-plugin score minus the baseline score. |
| Lane | One task run in its own git worktree and branch: a parallel-lanes headless session or an implement-backlog delegate; only the orchestrator touches the base branch. |
| Orchestrator | The session that dispatches delegates or lanes, integrates their commits and alone touches the base branch; it implements no item while a delegate runs. |
| Delegate | A subagent implement-backlog dispatches for one backlog item, in its own worktree and branch, reporting a final status. |
| Unblock owner | Who must act on a `BLOCKED` report: `user`, `orchestrator` or the ID of the item it waits on. |
| Docs finding | A review finding that the change makes a doc false; fixed in the same batch. |
| Integration branch | Two meanings: the local branch the parallel branches merge into, in its own worktree (`integrate/<run>`, `batch-<batch>/integrate`), never in the main checkout; and the branch an `Integration branch: <name>` line of a project's `AGENTS.md`, `CLAUDE.md` or `_Context.md` names as the base pull requests target, which open-pr, pr-cycle and cleanup read. |
| Hub note | A project's note in the vault, `PROJECTS/<slug>.md`, found by its `Vault project slug:`; it keeps what outlives the repository, and brain-project-refresh updates it. |
| Untrusted head | A pull-request head from a fork or an author who is not `OWNER`, `MEMBER` or `COLLABORATOR` (or when either read fails); never checked out before the user says yes, and reviewed read-only. |
| `stale:` item | A backlog item implement-backlog's triage dropped (its `Where` is gone, its `Check` already passes, its `Evidence` no longer holds when the `Check` is the whole gate, an open PR touches it, or a decision contradicts it), reported as `stale: <ID> · <point> · <evidence>`. |
| `Manual:` Check | A `Check` with steps instead of a command, used only when no command can check the item; the item stays open until the user confirms. |
| `Not covered:` | The list, at the top of an audit-to-backlog backlog and report, of perspectives whose reviewer ended `BLOCKED`, failed or returned partial output. |
| Trusted head | A pull-request head pr-cycle found trusted in both trust reads, or one the user approved running; passed to code-review as a `Trusted head` line. |
| Planning location | Where plans live: default `docs/plans/<YYYY-MM-DD-task>.md`, git-ignored; a project's `AGENTS.md` may name another. |
| Plan-backed item | A backlog bullet that links or names one plan in the planning location whose open steps state `What`, `Where` and `Test`; implement-backlog takes it as one item named after the plan file. |
| Research map | spec's first reply: at most 15 lines naming the files the feature touches, the data flow, the existing tests and any vault note read, with the question whether it is right. |
| Residue | What a copy of the project template left unfilled, such as placeholders and the `EXAMPLE-01` backlog item; docs-sync reports it. |
