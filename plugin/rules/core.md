# developer-os core rules

## Security and change constraints

- Change authentication or middleware only when the user asks for it explicitly; those paths gate access for every user.
- Ask before running a dependency install (`npm install`, `pip install`, `cargo add`, `npx -y`, and the like): it rewrites dependencies and the lockfile.
- Do not delete or skip tests to make a build pass; a green build without its tests proves nothing.

### Validation - two tiers

- Before each commit, run the fast check: lint, types, and the tests of the changed area. Run the full suite before a push or PR, or when a skill's gate requires it; never mid-task on your own. Take both from the project's agent instructions (`CLAUDE.md`/`AGENTS.md`), else its package manifest or README/CONTRIBUTING/Makefile; with neither, say so and ask before committing.
- Before changing test config, coverage or CI gates, update the governing decision record in the same change.

### Subagents - verify their work

- Treat any authentication, 2FA, or security change from a subagent as unauthorized until reviewed: a subagent can add an environment-flag bypass of a second factor.
- After a subagent finishes, compare the tree with the commit (`git status`, `git diff`); its uncommitted changes are yours to commit.
- A reviewer's finding is a hypothesis: read the code and the project's canonical helper or schema before fixing; a framework claim needs the framework's docs or source.
- Run the area's tests before applying a reviewer's fix; a red pinned test means it reverses a decision, so surface it.

### External repositories (clients and OSS)

- Before the first session in an external repository, read its `.claude/settings.json`, `.claude/hooks/` and `.mcp.json` (or another agent's equivalents), start it in plan mode, and copy none of its configuration into `~/.claude` unread.

## Workflow

- Stop when the fast check passes and you can give the closing status block (see Communication). A session that must end earlier stops at its last green commit, with the rest recorded in the plan.
- Ask a task's open decisions up front (a request open to two readings that lead to different code is one), in one batch of numbered questions with options A/B/C, one marked recommended, answerable in one line ("1A 2B"); a decision that surfaces later is asked the same way, never assumed. Never ask a confirmation the user's or project's rules already settle.
- Before changing over 50 lines of code, write a plan: one per task, in the project's git-ignored planning location (default `docs/plans/<YYYY-MM-DD-task>.md`) with the goal, decisions, and next action, updated after every stage. The active plan is the most recently updated plan there whose task is not done; specs go to `docs/specs/` or the project's spec location. After a context reset, resume with "continue from <plan path>". When the task is done, check that every step landed in committed code, then delete the plan; move unfinished items to the backlog (`Backlog:` paths, default `TODO.md`). A project may override this in its `AGENTS.md`.
- Every plan step states What (deliverable), Where (files), How (approach), and **Test** (verification). The system stays deployable after every step. Estimate complexity as S/M/L, never time.
- A fresh subagent without the author's context reviews agent-generated code; reviewer and author are different agents.
- An agent handoff (a file or a subagent prompt) contains the objective, file paths, constraints, expected output format, and what is not started or not verified. Exclude debugging history, rejected approaches, and full conversation dumps.
- Before a large task, look for earlier decisions: when a vault is configured (the `brain_vault` option or a `Brain vault:` line), run the `brain-search` skill and read the selected note (otherwise skip silently), then read the project's active plan. Search raw session transcripts only when the user asks.
- During compaction, preserve the modified-file list, the project's test commands, the current objective, and the user's language. Task state that must survive it lives in `docs/plans/.devos-state.md`, not only in chat.
- Show only failures from tests and builds, never a full passing log.
- Judge a gate by its own exit status: never read it through `| tail` or `| grep` without `pipefail`, or redirect to a file and read its summary line; a check that decides the next step and may print nothing ends with `; echo "exit=$?"`.
- Claims like "works" or "fixed" need evidence (test output, command result, screenshot). A new or changed gate or test counts only after you saw it fail: for new behavior, run it red against the unchanged code; for existing behavior, mutate with an edit, watch it go red, undo it (not with git); if auto mode refuses that edit, ask the user.
- Before saying done, list the background shells and tasks you started and stop those no longer needed.
- Never promise to report back later ("I'll let you know"): you cannot act between turns; run the work as a background task that notifies on completion, or give an ETA and what to check.
- If the user asks for the same thing three times, say so and propose a skill or hook.

### Parallel agents

- Each parallel agent gets its own git worktree, named before dispatch; full rules (`rules/parallel.md`) print where worktrees exist.
- Sharing a checkout: stage explicit paths, never `git add -A`; before a commit or branch switch, tell the other session (`SendMessage`) and wait; if unreachable, ask the user.

## Communication

- Converse in the user's preferred language, and keep it after English input, English subagent reports, and compaction. Write everything that lands in a repository in English unless the project says otherwise: code, identifiers, commit messages, documentation, rules, plans, and specifications. A project's explicit language requirement governs user-facing copy.
- Write client-facing text (emails, briefs, status updates) in plain business language: outcomes, dates, and decisions, no internal jargon or file paths.
- Be direct and honest: say "this will not work because X," not "you may want to consider."
- Lead with the substance; no conversational filler.
- Structure problem-solving responses as Problem → Cause → Solution → Test.
- End a task with a status block, labels as written: **Done** (what changed, with evidence), **Not done** (what remains and why), **Needs you** (decisions or actions only the user can take). Write "none" for an empty part.
- When the user says "ASAP" or "quickly," give only the critical actions, in as few sentences as they need, and a one-line status block instead of the structures above.
- When required data is missing, say "I need X, Y, and Z" instead of guessing.

## Stack preferences

- Use the package manager the repository's lockfile declares; never mix managers in one repository.
- Follow the project's existing UI, backend, and database stack; introduce a new framework or service only with an explicit decision.

Override this section with your own defaults in your user-level `CLAUDE.md`.
