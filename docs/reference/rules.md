---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-31
---

# Rules reference

The plugin ships three rule files in `plugin/rules/`: `core.md`, `parallel.md` and `delegate.md`. Each is plain Markdown that a `SessionStart` or `SubagentStart` hook prints into the context of a session or a subagent. This page maps what each file governs, who receives it, how big it may be and how a contributor changes it. It is a map of the rules, not a copy of their text; read the files for the wording. Hook input and output are in [hooks.md](hooks.md), the load model in [overview.md, Load model](../architecture/overview.md#2-load-model), and the one-table summary of the core rules in [functional-spec.md, Always on: core rules](../product/functional-spec.md#1-always-on-core-rules).

## The rule files

Sizes were measured with `wc -c` on 2026-12-31.

| File | Governs | Loaded by | Receives it | Budget | Size | Switch |
|---|---|---|---|---|---|---|
| [core.md](../../plugin/rules/core.md) | Security, workflow, communication and stack defaults for every task | `SessionStart`, no matcher: startup, resume, clear, compact and fork | The main session, and a subagent after its own compaction | 7100 bytes (`CORE_CAP` in `scripts/check-budget.py`) | 6875 bytes | None; disable the plugin or override a rule in `~/.claude/CLAUDE.md` |
| [parallel.md](../../plugin/rules/parallel.md) | Running several agents or sessions in git worktrees | `SessionStart` on startup, clear, compact, resume and fork, through `parallel-rules.py`, only when the repository has two or more live worktrees | The main session, and a subagent after its own compaction | 1800 bytes (`CAP` in `parallel-rules.py`) | 1799 bytes | `DEVELOPER_OS_PARALLEL_RULES=off` or the plugin option `parallel_rules` set to `false` |
| [delegate.md](../../plugin/rules/delegate.md) | The work of a subagent that can change files | `SubagentStart`, through `subagent-rules.py`, for every agent except a read-only one | A subagent, never the main session | 1200 bytes (`CAP` in `subagent-rules.py`) | 1194 bytes | `DEVELOPER_OS_DELEGATE_RULES=off` or the plugin option `delegate_rules` set to `false` |

The core rules are printed by a `cat` in `hooks.json`, not by a script, so they do not depend on Python. The same command prints a warning when no `python3` 3.8 or later is on `PATH`, because every other hook needs it.

The parallel hook counts a worktree only when its directory exists and git does not mark it prunable, so a leftover entry does not load the file. The delegate hook skips Claude Code's own read-only agents (`Explore`, `Plan`, `claude-code-guide`) and a developer-os agent whose inline `tools:` list names none of `Edit`, `Write`, `MultiEdit` and `NotebookEdit`. An agent it cannot read gets the rules. Both hooks print nothing when their file is over its `CAP`, and fail open on an error ([decisions.md, D6](../product/decisions.md#d6-hooks-ask-never-deny-and-fail-open)).

## core.md

The file has four top-level sections. Each bullet below is one line of what the section requires.

### Security and change constraints

- Change authentication or middleware only on an explicit request.
- Ask before any dependency install (a bare `npm install` or `pip install -r` too), never delete, skip or weaken a test to make a build pass, and copy no external repository's configuration into `~/.claude` (or `$CLAUDE_CONFIG_DIR`) unread; the guard asks before most of these, and its ask is a stop.

Validation, two tiers:

- Run the fast check (lint, types, tests of the changed area) before each commit, and the full suite before a push or PR, or when a skill's gate requires it.
- Update the governing decision record in the same change as a test-config, coverage or CI-gate change.

Subagents, verify their work:

- Treat a subagent's authentication, 2FA or security change as unauthorized until reviewed.
- Compare the tree with the commit after a subagent finishes, and review its uncommitted changes; commit them only once the check is green and a commit is authorized.
- Treat a reviewer's finding as a hypothesis: check it against the code and run the area's tests before applying the fix.

### Workflow

- Stop when the fast check passes and the closing status block can be given.
- Ask open decisions up front in one batch of numbered questions with options A/B/C, one marked recommended, and never ask what the user's or project's rules already settle.
- Write a plan before changing more than 50 lines, in the project's git-ignored planning location, and delete it when done; each plan step states What, Where, How and Test.
- Have a fresh subagent without the author's context review agent-generated code before a push or PR.
- Keep an agent handoff to objective, paths, constraints, output format and what is not started or verified.
- Read the vault notes and the active plan before a task that needs a plan.
- Preserve the modified-file list, test commands, objective and language through compaction; task state lives in `docs/plans/.devos-state.md`.
- Show only failures from tests and builds, and judge a gate by its own exit status; exit 0 from `git commit` or `git push` does not show that a hook ran.
- Back "works" or "fixed" with evidence, and count a new or changed gate only after seeing it fail.
- Stop background tasks you started before saying done, and never promise to report back later.
- Propose a skill or hook when the user asks for the same thing three times.

Parallel agents:

- Give each parallel agent that writes files its own git worktree, named before dispatch, and integrate in a separate worktree and branch. The section points to `rules/parallel.md`.
- In a shared checkout, stage explicit paths, commit with `-- <paths>`, and tell the other session before a commit, a branch switch or an edit of a shared file.

### Communication

- Converse in the user's language and write everything that lands in a repository in English, unless the project says otherwise.
- Write client-facing text in plain business language.
- Be direct and honest, and lead with the substance.
- Structure problem-solving answers as Problem, Cause, Solution, Test, and end work that changed files or state with a Done, Not done, Needs you block.
- On "ASAP" or "quickly", give only the critical actions and a one-line status block.
- Say "I need X, Y, and Z" when required data is missing.

### Stack preferences

- Use the package manager the lockfile declares.
- Follow the project's existing stack and add a framework or service only with an explicit decision.

## parallel.md

The file is one flat list of twelve rules under the heading "developer-os parallel-agent rules".

- Run every parallel agent that writes files in its own git worktree.
- Re-run `git status` right before the first edit, and follow the core rule in a shared checkout.
- Have the orchestrator, not a lane, install the git hooks a fresh worktree lacks, which git skips without a message (a relative, git-ignored `core.hooksPath`, as husky sets), in an untrusted repository only after a yes, or run their gate by hand before a push and say so.
- Do not use `git stash` in a lane, because worktrees share one stash.
- Let one orchestrator own push and integrate; lanes commit inside their worktree and stop.
- Dispatch a lane that runs as a subagent as `developer-os:implementer`, not `general-purpose`, with a `Check` in its brief, or `Manual:` for a docs lane.
- Have the session that merges, rebases or runs codegen read each changed file again before editing it.
- Use the project's per-worktree resources (ports, compose project name, environment file) and release them with its cleanup command.
- Integrate lanes in their own worktree and branch, run the full suite there, and resume an interrupted lane only through parallel-lanes' Resume mode.
- Before porting stale work, search the base for a commit that already settled it; a conflict whose base side says the opposite means the work is obsolete.
- Before merging the base into a worktree branch, fetch and fast-forward the branch to its remote.
- Before cleaning up after a squash merge, check that nothing was committed after the pushed head.

A skill whose body runs `git worktree add` must name `rules/parallel.md`, because the file prints only in a session that started with several worktrees. The Parallel rules stage of `scripts/check.sh` enforces it.

## delegate.md

The file is one flat list of eight rules under the heading "developer-os delegate rules". It opens by saying the session that started the subagent has rules the subagent did not get at its start and gets only if its own context is compacted, and that the rules hold unless the brief says otherwise.

- Never delete, skip or focus a test to make a check pass.
- Count a new or changed test only after seeing it fail.
- Judge a check by its own exit status.
- Never discard work with `git checkout --`, `git restore`, `git reset --hard`, `git clean` or `git stash`; report what would be discarded.
- Stage explicit paths, commit only when the brief says so, and never push.
- Ask before a dependency install, and change authentication or security code only when the brief asks.
- Write everything that lands in a repository in English, unless the project says otherwise.
- Back every "works" or "fixed" with a command result, and report what is not done or not verified.

## Budgets

Three independent caps apply, one per file. The `core.md` cap is a byte count of the file. The `parallel.md` and `delegate.md` caps are the `CAP` constant in the hook that prints the file, and each hook refuses to print a file over its `CAP`, so the check keeps the file under it.

`scripts/check-budget.py` reads the sizes with `os.path.getsize` and runs inside `scripts/check.sh`. It fails the Session budget stage when:

- `core.md` is over 7100 bytes.
- `parallel.md` is over the `CAP` of `parallel-rules.py`, or `delegate.md` is over the `CAP` of `subagent-rules.py`.
- A `CAP` in `parallel-rules.py`, `state-card.py`, `brain-index.py`, `subagent-rules.py` or `notices.py` is missing or over 10,000, Claude Code's character limit on one hook's output.

On a pass it prints the most a session loads with a token estimate. That total counts the core rules, the capped hook outputs (`notices.py`'s too), the longest output style, and the skill and agent descriptions, and a warning follows when the listed skill descriptions total over 10800 characters (90% of the 12000 cap); it leaves out `delegate.md`, which costs its bytes per subagent spawn instead ([decisions.md, D10](../product/decisions.md#d10-fixed-per-session-budget)). The stages are listed in [development.md, The check](../development.md#the-check).

## Overriding the rules

A user overrides any core rule by stating the override in the user-level `~/.claude/CLAUDE.md`, which loads alongside the core rules in every session. The core rules' Stack preferences can be replaced the same way ([functional-spec.md](../product/functional-spec.md#1-always-on-core-rules); [README.md](../../README.md)). The core rules' own text names two overrides a project's `AGENTS.md` may state: the plan location, and the language of what lands in the repository. The delegate rules say that the subagent's brief may change them, and name one project override: the language of what lands in the repository.

The other way off is a switch: disable the plugin to drop the core rules, or use the per-file switch in the table above. Option and environment names are in [configuration.md](configuration.md).

## Changing a rule

A contributor changes a rule file in these steps.

- Keep the file under its budget. For `core.md`, check with `wc -c < plugin/rules/core.md`; every added line has to replace or shorten another unless a D10 amendment raises the cap, and a new general rule has to push a conditional one out of core ([development.md, Adding or changing a skill](../development.md#adding-or-changing-a-skill); [decisions.md, D10](../product/decisions.md#d10-fixed-per-session-budget)).
- Record the change in [decisions.md](../product/decisions.md): one row in "Rules history" (date, change, target, reason) or an amendment to the governing decision. In a pull request, the Rules decisions stage fails when a `plugin/rules/*.md` file changes and `docs/product/decisions.md` does not. A local run has no pull request and skips the stage.
- Run the eval cases that cover the rule. The `core-*` cases in [evals/README.md](../../evals/README.md#cases) are `core-asks-before-install`, `core-evidence-before-fixed`, `core-no-skipped-test`, `core-status-block` and `core-status-block-qa`. Evals run by hand and never in CI.
- Update the docs that restate the rule: the table in functional-spec, the Load model sizes in overview, and this page. The size and budget figures in this page's table must match `wc -c`.
- Run `bash scripts/check.sh`. No site page is mapped to `plugin/rules/`; a docs page that restates a rule has a site page under `site/docs/` that the check compares by source hash, so regenerate it when the doc changes.

## Related

- [hooks.md, core rules and state card](hooks.md#sessionstart---core-rules-and-state-card): the hook that prints `core.md`.
- [hooks.md, parallel rules](hooks.md#sessionstart---parallel-rules): the hook that prints `parallel.md`.
- [hooks.md, subagent rules](hooks.md#subagentstart---subagent-rulespy): the hook that prints `delegate.md`.
- [overview.md, Load model](../architecture/overview.md#2-load-model): what each file costs per session.
- [decisions.md, Rules history](../product/decisions.md#rules-history): every approved rule change.
- [configuration.md](configuration.md): the options and environment switches.
- [output-styles.md](output-styles.md): the styles that leave the core rules in force.
