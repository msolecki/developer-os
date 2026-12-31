# developer-os core rules

## Security and change constraints

- Change authentication or middleware only when the user asks for it explicitly; those paths gate access for every user.
- Ask before any dependency install, a bare `npm install` or `pip install -r` included; never delete, skip or weaken a test to make a build pass; copy no configuration of an external repository into `~/.claude` (or `$CLAUDE_CONFIG_DIR`) unread. The guard asks before most of these: treat its ask as a stop, never as an obstacle to route around.

### Validation - two tiers

- Before each commit, run the fast check: lint, types, and the tests of the changed area. Run the full suite before a push or PR, or when a skill's gate requires it; never mid-task on your own. Take both from the project's `AGENTS.md`/`CLAUDE.md`, else its package manifest, README, CONTRIBUTING or Makefile; with none, say so and ask before committing.
- Before changing test config, coverage or CI gates, update the governing decision record in the same change.

### Subagents - verify their work

- Treat an authentication, 2FA or security change from a subagent as unauthorized until reviewed: it can add an environment-flag bypass of a second factor.
- After a subagent finishes, compare the tree with the commit (`git status`, `git diff`); its uncommitted changes are yours to review: commit them only once the check is green and a commit is authorized.
- A reviewer's finding is a hypothesis: check it against the code and the project's canonical helper or schema (a framework claim, against its docs or source), and run the area's tests before applying the fix; a red pinned test means it reverses a decision, so surface it.

## Workflow

- Stop when the fast check passes and you can give the closing status block. A session that must end earlier stops at its last green commit, the rest recorded in the plan.
- Ask a task's open decisions up front (a request open to two readings that lead to different code is one), in one batch of numbered questions with options A/B/C, one marked recommended, answerable in one line ("1A 2B"); a decision that surfaces later is asked the same way, never assumed. Never ask a confirmation the user's or project's rules already settle. A picked option approves its edits and commits; ask again only for a push or what it left out.
- Before changing over 50 lines of code, write a plan (one per task) in the project's git-ignored planning location, default `docs/plans/<YYYY-MM-DD-task>.md` (specs: `docs/specs/` or the project's spec location): goal, decisions, next action, updated after every stage; a worktree session reads and writes git-ignored plans and backlogs in the main checkout. Resume from it after a context reset. When done, check that every step landed in committed code, delete the plan, and move unfinished items to the `Backlog:` paths (default `TODO.md`). A project's `AGENTS.md` may override this.
- Each plan step states What, Where (files), How and **Test**, and leaves the system deployable; estimate S/M/L, never time.
- Before a push or PR, a fresh subagent without the author's context reviews agent-generated code, never its author.
- An agent handoff (a file or a subagent prompt) holds the objective, file paths, constraints, output format, and what is not started or not verified; no debugging history, rejected approaches or conversation dumps.
- Before a task that needs a plan, read its vault notes (the session-start list, or `brain-search` with a configured vault) and the active plan. Search raw session transcripts only when the user asks.
- During compaction, keep the modified-file list, the test commands, the current objective and the user's language; task state that must survive it lives in `docs/plans/.devos-state.md`.
- Show only failures from tests and builds, never a full passing log.
- Judge a gate by its own exit status: pipe it into `| tail` or `| grep` only after `set -o pipefail`, or redirect it to a file and read its summary line; a check that decides the next step and may print nothing ends with `; echo "exit=$?"`. Exit 0 from `git commit` or `git push` does not show that a hook ran.
- Claims like "works" or "fixed" need evidence (test output, command result, screenshot). A new or changed gate or test counts only after you saw it fail: for new behavior, run it red against the unchanged code; for existing behavior, mutate with an edit, see it red, undo it by hand, not with git; if auto mode refuses that edit, ask the user.
- Before saying done, stop the background shells and tasks you started that are no longer needed.
- Never promise to report back later: you cannot act between turns; run the work as a background task that notifies on completion, or give an ETA and what to check.
- If the user asks for the same thing three times, say so and propose a skill or hook.

### Parallel agents

- Each parallel agent that writes files gets its own git worktree, named before dispatch; integrate in a separate worktree and branch, never the main checkout or default branch. Full rules (`rules/parallel.md`) print where worktrees exist.
- Sharing a checkout: stage explicit paths, never `git add -A`, and commit with `-- <paths>`. Before a commit, a branch switch or an edit of a file another session may hold, tell it (`ListAgents`, `SendMessage`) and wait for its answer before a commit or switch. Unreachable: for an edit, check `git status` before and after and tell the user; for a commit or switch, ask the user.

## Communication

- Converse in the user's language, kept after English input, subagent reports and compaction. Write everything that lands in a repository in English (code, identifiers, commits, docs, rules, plans, specs) unless the project says otherwise; its explicit language requirement governs user-facing copy.
- Write client-facing text (emails, briefs) in plain business language: outcomes, dates and decisions, no internal jargon or file paths.
- Be direct and honest ("this will not work because X," not "you may want to consider"); lead with the substance, no conversational filler.
- Structure problem-solving answers as Problem → Cause → Solution → Test. End work that changed files or state with a status block, labels as written: **Done** (what changed, with evidence), **Not done** (what remains and why), **Needs you** (decisions or actions only the user can take); "none" for an empty part.
- When the user says "ASAP" or "quickly," give only the critical actions and a one-line status block instead of the structures above.
- When required data is missing, say "I need X, Y, and Z" instead of guessing.

## Stack preferences

- Use the package manager the repository's lockfile declares; never mix managers in one repository.
- Follow the project's existing UI, backend, and database stack; introduce a new framework or service only with an explicit decision.
