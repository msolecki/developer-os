# <Project name>

<!-- Include ONLY project-specific information. Communication style, shared code style,
     workflow, and negative constraints come from the developer-os core rules (plugin) or your
     global instructions (~/.claude/CLAUDE.md); do not repeat them.
     Test every line: "Would deleting this make the agent produce errors?" If not, remove it.
     Domain knowledge needed only sometimes belongs in a project skill, not in this file.
     Write the current rule and its reason; history (dates, commits, deploy or run ids, phrasing like "until now") goes to the
     decision records (e.g. docs/decisions/ or a decision register). The evidence under "Likely agent mistakes here" stays, and so does a line with the provenance marker that developer-os:instruction-review defines.
     Name models by alias (sonnet, opus, haiku); full model ids live only in the configuration code.
     Cap output length (lines, bullets, sentences) only when a format or UI requires it, and name that reason.
     Write an approval gate as: never delete files or replace an existing file wholesale without a request; targeted edits needed for the task are fine.
     Every path and backticked file name in .claude/agents/*.md and .claude/skills/*/SKILL.md must exist; a docs check, when the project has one, covers them too.
     Delete a disabled agent instead of keeping .claude/agents/*.md.disabled; once committed, git keeps it.
     Target: fewer than 100 lines. Keep _Context.md as the short navigation signpost.
     CLAUDE.md only imports this file (`@AGENTS.md`), so edit here. -->

Read `_Context.md` first: it says where to look and holds the project's vault slug.

<!-- Projects with a UI keep DESIGN.md next to this file; delete the line below otherwise. -->
UI work: read `DESIGN.md` first; take every value from its tokens. While it has a `PLACEHOLDER-TOKENS` line they are samples: follow the app's own theme.

<!-- Optional: where audit-to-backlog writes and implement-backlog reads the backlog.
     Without this line they use TODO.md and TODO-done.md, in the developer-os:audit-to-backlog item format.
     e.g. Backlog: docs/backlog/TODO.md, docs/backlog/TODO-done.md -->

<!-- Optional: the planning and spec locations the skills read when the instructions name them.
     Without these lines plans go to docs/plans/ (git-ignored), and the spec skill proposes docs/specs/ and asks.
     e.g. Plans: docs/plans/
     e.g. Specs: docs/specs/ -->

## Project purpose

<!-- Two to four sentences: what it does, who it serves, UI language, and domain. -->

## Commands

Fast check (before each commit): <lint, types and tests of the changed area>
Full suite (before push/PR): <the whole test suite and build>

```bash
# Real dev, build, lint, type-check, test, and migration commands from the project manifest.
```

## Likely agent mistakes here

<!-- At most three mistakes an agent has actually made in this repository, each with its
     evidence. The docs-sync skill proposes them from history. Delete an item once a check
     or a rule prevents it.
     Form: "- the mistake and the correct action - evidence: commit <sha> or session, with its date" -->

## Stack

<!-- Technologies with versions, non-negotiable choices, and rejected tools with reasons. -->

## Architecture

<!-- Only non-obvious directories, data flow, and key patterns with file:line references.
     Link to details under docs/ instead of duplicating them inline. -->

## Project-specific conventions

<!-- Naming, API patterns, and validation rules that DIFFER from the user-level rules.
     API projects should be concrete: pagination default and maximum, cursor or offset,
     the deprecation signal at sunset, the date format, and the error envelope. -->

## Dependency policy

<!-- Three to five lines: how fast critical and high security patches land, whether
     applications pin exact versions, where a new dependency's rationale is recorded,
     and which licenses need review before adding. -->

## Anti-patterns (do NOT)

<!-- Concrete project prohibitions with reasons. Record deliberate deferrals explicitly,
     for example "X is a deliberate DEFER, not a defect," so audits do not reopen them. -->

## Invariants

<!-- Properties that must hold after every change (prices computed server-side, a
     platform-free core), each with the check or test that enforces it. -->

## Documentation

<!-- Docs map: docs/index.md routes a task to its doc; docs/CURRENT-STATE.md (verified at a
     commit), docs/pitfalls.md, docs/decisions/, docs/runbooks/, docs/reference/conventions.md,
     docs/specs/. -->
Behavior change = docs update in the same commit; the docs-sync skill reports drift.
