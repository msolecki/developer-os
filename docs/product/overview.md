---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-23
---

# Product overview

## The problem

An AI coding agent's defaults are not the habits of a careful engineer: it can run a destructive command
or install a dependency unasked, reviews its own code, commits without running the right checks, claims
"fixed" without evidence and forgets the user's language after compaction. It also starts every session
from zero: decisions made last week, the reason one library was rejected, the bug that took an afternoon
do not survive the session unless someone writes them down where the next session will look.

## What developer-os is

A Claude Code plugin, installed from this repository as a plugin marketplace, that adds two things, the
second of them optional:

1. **An engineering operating model.** A guard hook asks before the destructive commands it recognizes (it is
   not a security boundary), and code-review gives code the agent wrote to a reviewer agent that did not write
   it. Around them: core rules loaded into every
   session, workflow skills (review, spec, audit, backlog, PR cycle, triage, deploy checklist, docs sync,
   session wrap-up), conventions skills, fourteen agents (eleven specialists, an implementer, a collector and
   a verifier), three output styles and small hooks. The guard covers Bash, Monitor, PowerShell, Edit, Write,
   MultiEdit, NotebookEdit and WebFetch.
2. **Long-term memory in an Obsidian vault (optional).** Eight `brain-*` skills let the agent search the vault
   before a task, capture decisions and lessons into the vault's `_inbox/` while it works, and help
   the user review, garden and consolidate what was captured. The vault is plain Markdown; the agent
   reads and writes it with its own file tools. The user approves everything that becomes knowledge.

The plugin is Markdown and JSON plus ten Python 3 hook scripts (standard library only). There is no server, database,
stored index, binary or network call in the plugin's hooks. Nine skill scripts start other programs, only on your behalf:
`git` in brain-capture, brain-garden, docs-sync, session-retro, implement-backlog (two scripts) and parallel-lanes;
`gh auth status` (which asks GitHub whether the login works) and version checks in setup-check; in parallel-lanes also
the `claude -p` lanes you approved (through `sh`), each lane's check and the repository's `pre-commit` hook at
integrate, `caffeinate` on macOS, `ps` and `lsof`; and `git ls-files` and the screened backlog `Check`s (`sh -c`) in
audit-to-backlog's `run_checks.py`, used by its Workflow variant only; a script a `Check` runs must be tracked and
named with `--read`.

## Who it is for

- The primary user is a developer working alone or in a small team on several client and product
  repositories with Claude Code every day, who wants to be asked before a risky command and to have code
  reviewed by someone other than its author. Decisions that outlive sessions and repositories are an extra.

## Product principles

1. **The human approves what becomes knowledge.** The agent creates notes only in `_inbox/`, as
   `status: active` only after the user approved the text and as `status: inbox` otherwise; it edits, moves or
   archives any other note only after the user names it.
2. **Archive, never delete.** Retired, merged and rejected notes move to `_archive/` with
   `status: archived`.
3. **Propose, then act on a named yes.** Every skill that changes files, git state or anything
   outside the machine stops at a defined point and asks; silence or "looks good" is not approval.
   Each action skill states its `## Stop point` and `## Never` sections, and `scripts/check.sh`
   fails without them.
4. **Evidence over declaration.** Findings carry a file and line, reviews rate on one P0–P3 scale,
   blocking findings go to a fresh verifier, and "works" needs test output.
5. **One fact in one place.** Code facts and plans stay in the repository; lessons that outlive a
   repository go to the vault; user preferences go to `~/.claude/CLAUDE.md`. Claude Code's auto memory is
   a second, unreviewed store, so the recommended setup turns it off and brain-import-memory moves
   what it holds into the vault (D24;
   [workflow.md, Where knowledge belongs](../workflow.md#where-knowledge-belongs)).
6. **Small fixed cost per session.** The core rules are capped at 7100 bytes and the skill
   descriptions at 12000 characters in total, because both load into every session.
7. **No runtime.** Anything that would need a process, a schedule or the network is either left to
   Claude Code itself (routines, the marketplace) or not built. Vault upkeep is not scheduled: a
   startup hook reminds you when it is due, and you run it (D22).

## Scope

In scope for the first release:

| Component | Count | Source |
|---|---|---|
| Brain skills | 8 | `plugin/skills/brain-*` |
| Engineering skills | 20 | `plugin/skills/` |
| Session skills | 2 (session-retro, setup-check) | `plugin/skills/` |
| Conventions skills | 7 (`*-conventions`) | `plugin/skills/` |
| Agents | 14 | `plugin/agents/` |
| Output styles | 3 | `plugin/output-styles/` |
| Hooks | 11 (five on `SessionStart`, one on `SubagentStart`, one on `Stop`, two on `PreToolUse` (the guard and the brain-search reminder), one on `PostToolUse`, one on `PostToolUseFailure`) | `plugin/hooks/hooks.json` |
| Rules | 3 files: core rules for every session, delegate and parallel rules ([rules reference](../reference/rules.md)) | `plugin/rules/` |
| Vault template | 1 | `plugin/vault-template/` |
| Project template | 1 | `plugin/project-template/` |
| Eval cases | one directory per case | `evals/` (in the repository, not in the installed plugin) |

The README lists every component by name ([What's inside](../../README.md#whats-inside)); the
[functional specification](functional-spec.md) gives each one's contract.

Out of scope, on purpose:

- A CLI, installer, updater, daemon, index or search engine ([decisions D1](decisions.md#d1-plugin-only)).
- Any automatic write to the vault outside `_inbox/`, and any automatic promotion of a note.
- Sending anything: no email, chat, issue or PR comment is posted by a skill on its own.
  `client-reply` drafts; `session-retro` prints a `gh issue create` command for the user to run.
- Codex or any agent other than Claude Code (removed 2026-10-24, [decisions D21](decisions.md#d21-claude-code-only)).
- Running evals in CI.

## How it is distributed

- Install: `/plugin marketplace add msolecki/developer-os`, then
  `/plugin install developer-os@developer-os`. The marketplace (`.claude-plugin/marketplace.json`)
  points at `plugin/` in the release tag.
- The marketplace serves the latest release tag; `development`, the integration branch, runs ahead of it, and
  `main` changes only by a release.
- License: MIT. No paid tier, no telemetry.

## Status

Release 0.6.0; an install gets the latest release tag, not unreleased work on `development`. See [CHANGELOG.md](../../CHANGELOG.md) for what each
release changed.

## Primary risks

| Risk | Effect | Mitigation today |
|---|---|---|
| Rules and descriptions grow until they crowd the context | Every session pays for them | Byte and character caps in the Session budget and Skill descriptions stages of `scripts/check.sh` |
| A skill's description does not match how the user asks | The skill never fires | Trigger phrases in descriptions, `trigger-*` evals, Claude Code's `/skill-doctor` |
| An update changes the hooks, which run in every session | Unreviewed code runs in the user's shell | Hooks are short Python 3 scripts, standard library only, with tests; `SECURITY.md` asks users to review each update's diff |
| An unreviewed agent note is treated as fact | Wrong knowledge spreads | `status: active` only after the user approves the note's text; brain-search marks inbox claims as unreviewed |
| Vault content reaches the model provider | Client context leaves the disk | Redaction in brain-capture; privacy rules in [workflow.md](../workflow.md#privacy) |
| Past session transcripts are read | Text from earlier conversations enters a session | Only one skill script reads the local transcripts under `~/.claude/projects`, and only when you run it: session-retro's `harvest.py`, only with a window argument, prints redacted one-line snippets from the current repository's sessions. It makes no network call; the output reaches the model provider only as session context ([SECURITY.md](../../SECURITY.md#scope)) |
