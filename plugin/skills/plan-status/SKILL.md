---
name: plan-status
description: Use when the user asks where the work stands ("what is left", "where do we stand"); measured open, done and blocked counts from the plan and backlog, open decisions as A/B/C. Read-only.
license: MIT
compatibility: "Claude Code"
---

# Plan status

Read-only: never edit a plan, backlog, or any other file, and never run a test or build to get a number.

## 1. Find the sources

Read plans and backlog in the checkout [backlog-paths.md](../audit-to-backlog/references/backlog-paths.md) names (git-ignored ones are in the main checkout, also from a linked worktree), and say in the output which checkout that was when it is not the current one.

- Plans: the `*.md` files directly in the planning location the project's `AGENTS.md` or `CLAUDE.md` declares, otherwise `docs/plans/`. Every subdirectory of it other than `approved/`, `lanes/` and dot-directories (such as `.devos-audit/`, an open audit's reports) is a plan set: its `*.md` files are plans in the same format, steps counted per file, and the set is reported as the active plan set (name the directory and the files) when its newest file is newer than the newest not-done top-level plan or no such plan exists. The files the `Backlog:` line names and `.devos-state.md` (the state file) are not plans. The active plan is the most recently updated one whose task is not done (not marked done in its status section); list the other not-done plans by name.
- Backlog: a `Backlog: <todo path>, <done path>` line in the project's `AGENTS.md` or `CLAUDE.md`, otherwise `TODO.md` and `TODO-done.md`. A missing backlog is `none found`, not an error.
- If no plan exists, say so and report the backlog alone.

## 2. Count

Count, do not estimate. State the rule you used in the output.

- **Done:** `- [x]` items, or steps the plan's status section names as done.
- **Blocked:** open plan items or steps that say `blocked` (any case) or use a `[!]` or `[-]` box. Name each with its blocker. A backlog item's `Blocked by:` line does not count here; it decides ready or waiting below.
- **Open:** every other `- [ ]` item or step. Blocked items are not counted again as open.
- A plan line that only links a backlog ID (`- FEAT-03: …`) is counted in the backlog, not again in the plan.
- A backlog bullet that links or names a plan, outside the audit-to-backlog item format (a plan-backed item of `developer-os:implement-backlog`, open also as a plain `- ` bullet) counts as one open backlog item, under the `P0`–`P3` section it sits in, else a priority it names, else `P2`; its plan's steps count in the plan. Other plain bullets and indented lines are not items.
- An `EXAMPLE-01` item is the project template's example, residue and not work: leave it out of every count, bucket and list.
- A plan without checkboxes: count its steps (`### Step …` or numbered step headings) and classify each from the plan's own status text; a step with no status is open.
- Backlog: open items per `P0`–`P3` section in the todo file; items in the done file. Count each open item in exactly one bucket, first match wins: **orphaned** (an `Owner` dated more than 7 days ago), **waiting** (a `Blocked by` ID still open), **awaiting you** (an `Awaiting` line: a manual check or a plan decision the user owes), **claimed** (any other `Owner`), **ready** (the rest). The five add up to the open count. Name each orphaned item with its owner, and each awaiting item with its `Awaiting` line; for an orphaned item whose `Owner` path `git worktree list` still shows, add `worktree present: implement-backlog resumes it`; list the awaiting items among the decisions (section 3).

## 3. Decisions

Collect the questions the plan leaves open (an open-questions section, `Q`/`D` items without an outcome, open items that wait on the user). Keep the plan's IDs; otherwise number them 1, 2, 3. Give each two or three lettered options with a one-line consequence and mark one as recommended with the reason. At most five questions; the most blocking first.

## 4. Output

```
Plan: docs/plans/2026-10-14-search-index.md (rule: checkboxes)
Done 3 · Open 2 · Blocked 1
Blocked: "Deploy to staging" - waits on database credentials
Backlog: TODO.md - P0 0 · P1 2 · P2 4 · P3 1; done 9 · ready 3 · waiting 2 · awaiting you 1 · claimed 0 · orphaned 1
Orphaned: SEC-04 - Owner .worktrees/batch-2026-10-01-sec/sec-04 (2026-10-02)
Awaiting you: UX-02 - Awaiting: user confirmation since a1b2c3d (2026-10-10)
Next: "Add the reindex command"

1. Index storage? A) SQLite (recommended: no new service) B) Postgres C) in memory
2. Ship before the reindex command? A) yes B) no (recommended: the index goes stale)

Reply like "1A 2B".
```

Without open decisions, end with the next action instead of questions.
