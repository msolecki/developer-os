---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-23
---

# Agents reference

This page lists what the frontmatter of each plugin agent sets, which skill dispatches it, how the hooks treat
read-only and writing agents, how a dispatcher reads a report, how the model options apply, and what a contributor
changes to add an agent. The product summary of each agent (its role, tools and closing lines) is in
[functional-spec.md, section 3](../product/functional-spec.md#3-agents); this page does not repeat it.

## Frontmatter fields

Every agent is a file `plugin/agents/<name>.md`. The values below are read from each file's frontmatter.

| Agent | Model | Effort | maxTurns | Tools | Preloaded skills | Other |
|---|---|---|---|---|---|---|
| [architecture-reviewer](../../plugin/agents/architecture-reviewer.md) | sonnet | default | 100 | Read, Grep, Glob, Skill | none | none |
| [code-reviewer](../../plugin/agents/code-reviewer.md) | sonnet | default | 100 | Read, Bash, Glob, Grep, Skill | `developer-os:defensive-coding-conventions` | none |
| [database-reviewer](../../plugin/agents/database-reviewer.md) | sonnet | default | 100 | Read, Bash, Glob, Grep, Skill | none | none |
| [dependency-upgrader](../../plugin/agents/dependency-upgrader.md) | sonnet | default | 100 | Read, Grep, Glob, Bash, WebFetch, WebSearch | none | none |
| [docs-writer](../../plugin/agents/docs-writer.md) | sonnet | default | 100 | Read, Grep, Glob, Bash, Edit, Write | none | none |
| [frontend-reviewer](../../plugin/agents/frontend-reviewer.md) | sonnet | default | 100 | Read, Grep, Glob, Skill | none | none |
| [implementer](../../plugin/agents/implementer.md) | sonnet | default | 150 | Read, Grep, Glob, Bash, Edit, Write, Skill, Monitor | `developer-os:defensive-coding-conventions`, `developer-os:testing-conventions` | none |
| [infra-reviewer](../../plugin/agents/infra-reviewer.md) | sonnet | default | 100 | Read, Bash, Glob, Grep, Skill | `developer-os:monitoring-conventions` | none |
| [performance-engineer](../../plugin/agents/performance-engineer.md) | sonnet | default | 100 | Read, Bash, Glob, Grep, Skill | none | none |
| [qa-expert](../../plugin/agents/qa-expert.md) | sonnet | default | 100 | Read, Grep, Glob, Bash, Write, Edit, Skill | `developer-os:testing-conventions` | none |
| [research-analyst](../../plugin/agents/research-analyst.md) | sonnet | default | 100 | Read, Grep, Glob, WebFetch, WebSearch | none | none |
| [scout](../../plugin/agents/scout.md) | sonnet | low | 60 | Read, Grep, Glob, Bash | none | none |
| [security-auditor](../../plugin/agents/security-auditor.md) | opus | high | 100 | Read, Grep, Glob, Bash, Skill | `developer-os:defensive-coding-conventions` | none |
| [verifier](../../plugin/agents/verifier.md) | sonnet | high | 40 | Read, Grep, Glob | none | `omitClaudeMd: true` |

Each file also has `name`, which equals the file name, and a one-line `description` of at most 450 characters.

- `model`: the model the agent runs on. A dispatching skill can pass another `model` in its Agent call; see [Model overrides](#model-overrides).
- `effort`: Claude Code's effort level for the agent. "default" means the file sets none. Only scout (`low`), security-auditor (`high`) and verifier (`high`) set it.
- `maxTurns`: the turn cap. At the cap Claude Code returns the agent's output marked partial, and audit-to-backlog then names the missing perspective (decision D25 in [decisions.md](../product/decisions.md)).
- `tools`: the tools the agent can call. It decides which hook rules apply; see [Read-only and writing agents](#read-only-and-writing-agents). `Skill` lets the agent load a conventions skill by name.
- `skills`: skills whose text is preloaded into the agent's context at start.
- `omitClaudeMd`: when true, the user's, project's and local `CLAUDE.md` stay out of the agent's context. It needs Claude Code 2.1.271 or later (D33). Only verifier sets it, so it sees the claim and the code (an amendment dated 2026-11-08 in [decisions.md](../product/decisions.md)).

## Who dispatches each agent

A skill names an agent as `developer-os:<name>` in its text, and the References stage checks that the name exists
([development.md, The check](../development.md#the-check)). The skills below dispatch the agents. Agents run only
when dispatched; the "on request" rows are not dispatched by any skill.

| Agent | Dispatched by | When and with what brief |
|---|---|---|
| architecture-reviewer | audit-to-backlog | The types and arch perspectives, in one brief that names both and gets a report section for each |
| code-reviewer | code-review, audit-to-backlog, pr-cycle, implement-backlog and open-pr (through code-review) | code-review: when this session wrote the code under review and the brief has no `Untrusted head` line, with a neutral brief (diff, spec, rubric, no author or rationale). audit-to-backlog: the correctness perspective, and the tests perspective with a testing brief that writes nothing; the two are separate dispatches. pr-cycle: the PR review and the review of conflict resolutions and fix commits. implement-backlog: the batch diff, because the delegates' code counts as written in this session. open-pr: the committed diff against the base before a push of agent-written code, unless a passing review from the session covers it |
| database-reviewer | code-review, audit-to-backlog | code-review: a diff that touches a migration, a schema definition or the query layer. audit-to-backlog: the data perspective, skipped without a database |
| dependency-upgrader | project-baseline, project-init | One dispatch per dependency, for at most the three furthest behind, after the user says yes to the upgrade question; the steps of a `DONE` report go into the backlog item's Fix and its estimate into Size, and after any other report the probe's Fix and Size stay and the item notes the blocker. project-init turns that question into one numbered item |
| docs-writer | docs-sync | Approved documentation items that span more than three docs, when none of those docs has uncommitted changes; the skill applies `.gitignore` and instruction-file items itself. The brief holds only the approved documentation items with evidence; the skill then compares the diff with the items hunk by hunk |
| frontend-reviewer | audit-to-backlog | The ui and a11y perspectives, in one brief, skipped without a user interface |
| implementer | implement-backlog, the main session under `rules/parallel.md` | Every delegate, one per item, with `model: "sonnet"` for S and M items and the session's model for L items and items marked hard; the brief follows implement-backlog's `references/brief.md`. `rules/parallel.md` sends it a lane that runs as a subagent, docs-writer's included when the lane must commit inside its worktree |
| infra-reviewer | code-review, audit-to-backlog | code-review: a diff that touches IaC or a CI workflow. audit-to-backlog: the infra perspective, skipped without either |
| performance-engineer | audit-to-backlog | The performance perspective; when the data perspective also runs, the brief says so |
| qa-expert | none | No skill dispatches it; use it on request |
| research-analyst | bug-triage | A hypothesis that turns on library or vendor behaviour, with any issue or log text inside the untrusted-data fence |
| scout | brain-search, brain-capture, session-retro, docs-sync, project-init, skill-usage | Searching and collecting instead of a general-purpose agent: brain-search and brain-capture (the vault and duplicate search), session-retro (searching and collecting), docs-sync (the step-3 probes in a large repository), project-init (one scout per conventions skill in a parallel sweep, at most six, each brief with the probes written out). skill-usage runs as a forked scout through `context: fork` and `agent:` in its frontmatter |
| security-auditor | code-review, audit-to-backlog | code-review: a diff that touches authentication, sessions, permission checks, middleware, tenant scoping, cryptography, deserialization or an outbound request built from input. audit-to-backlog: the security perspective |
| verifier | code-review, audit-to-backlog, project-init, pr-cycle, implement-backlog | A fresh verifier per P0 or P1 finding and per P2 correctness finding (at most five P2s), given only the claim; `opus` for a P0 or security finding. project-init verifies its conventions findings as audit-to-backlog does. pr-cycle uses it alone on an untrusted head. implement-backlog uses it for the spec convergence check |

The audit workflow script, [audit.js](../../plugin/skills/audit-to-backlog/audit.js), dispatches the same review
agents, scout and verifier for audit-to-backlog when it runs as a workflow. It also groups duplicate findings with the
verifier agent, on sonnet: that step reads text a reviewer wrote after reading the repository, so it gets no shell and
no write tool. No agent runs a reviewer-written
`Check`: the script returns those that passed its read-only allowlist, and the session runs them with
[run_checks.py](../../plugin/skills/audit-to-backlog/run_checks.py). For a scope of `.` the script dispatches each review agent once per top-level
directory (and once for the root files), asking scout to list the directories when the caller passes no `dirs`. At
most 12 directories get reviewers; the others, and names with a character outside `[A-Za-z0-9._@+/-]`, are named in
`notCovered`.

audit-to-backlog decides trust before dispatching: a repository that is not trusted gets an `Untrusted repository`
line in every brief, so reviewers read and inspect only; your own project gets `Trusted repository: yes`, without which
security-auditor runs no installed local scanner. security-auditor, qa-expert and performance-engineer state the
`Untrusted repository` limits in their own files.

The review skills never send a perspective to a general-purpose agent: it runs on the session's model with no review
contract (audit-to-backlog). The same holds for searching and collecting, which goes to scout.

## Read-only and writing agents

The guard and the `SubagentStart` hook read the agent's identity. Both are described in [hooks.md](hooks.md); this section only groups the agents.

Read-only by guard set: code-reviewer, database-reviewer, dependency-upgrader, infra-reviewer, performance-engineer, scout and security-auditor. They have Bash and no file-writing tool. They are the guard's `READ_ONLY` set.

Read-only by tools: architecture-reviewer, frontend-reviewer, research-analyst and verifier. They have no Bash and no file-writing tool, so they are not in `READ_ONLY` and the guard has no Bash call of theirs to check.

research-analyst and dependency-upgrader have a web tool (`WebFetch`) next to Read, so they rely on their body rule against sending contents anywhere and on the guard's `leaks()` heuristic, which misses a patient leak (see "Known egress misses" in [hooks.md](hooks.md)).

dependency-upgrader runs no package manager command that executes the repository's code or sends an environment value to a registry the repository names: every pnpm command takes `--ignore-pnpmfile`, and its file lists per tool when not to run it (yarn when a `.yarnrc*` sets `yarnPath`, `yarn-path`, `plugins` or a registry or auth key, npm with an `.npmrc`, cargo with a `.cargo/config*` or `rust-toolchain*` file, Bundler always, and so on). It reads the lockfile instead, and returns `BLOCKED` when the plan cannot be made without such a command. This is a body rule; the guard does not enforce it.

Writing: docs-writer, implementer and qa-expert. They have Bash and a file-writing tool, and form the guard's `WRITERS` set. Their limits are:

- docs-writer edits documentation files only, never `CLAUDE.md` or `AGENTS.md` unless the prompt names them, and never commits, also under `isolation: worktree`, where the caller copies the files out.
- qa-expert writes tests only when the prompt asks for them, and never edits production code. So it does not run the breaking edit that sees a characterization test red: it names the one-line mutation and leaves that run to the caller.
- implementer works only in the worktree its brief names, commits there with explicit paths, and never pushes, merges, rebases, switches branches or stashes. The one file it writes outside the worktree is a script outside the repository that changes into the worktree, prints `pwd` and runs the `Check`: a separate `cd` call does not last to its next Bash call. Only the screened `Check` and the project's own test, lint, type-check and build commands go into it, because the guard does not read a script. Any other command runs directly and names the worktree (`git -C`, `pnpm -C`, an absolute path or the tool's own option); one that cannot is not run but reported. Before the change it sees the `Check` fail: a "no such file" or "no tests found" for a file the step creates counts as red, and so does a "not found" for a test id whose file lacks the test the step adds, or a name-filtered vitest or jest `-t` run that exits 0 with all tests skipped. An `L` item without an approved plan gets a plan only, returned in the body of its `REVIEW` report.

How the hooks treat each group:

- The `PreToolUse` guard asks when a Bash call inside a read-only agent writes files, changes git state, or sends data off the machine (rules `readonly` and `egress`). The agent is read from `agent_type`, which is `developer-os:<name>`; the same command in the main session or another agent is not asked. See [the guard](hooks.md#pretooluse-on-bash-monitor-powershell-edit-write-multiedit-notebookedit-and-webfetch---guardpy), the rows "Write inside a read-only agent" and "Egress from a read-only or writer agent".
- In a writing agent the guard asks on a git write or on a flag that rewrites files (rule `agentgit`), except implementer's `git add` of explicit paths and `git commit` without `-a`. An Edit, a Write or a Bash redirect outside the agent's role asks too (rule `scope`): docs-writer outside documentation or on `CLAUDE.md` or `AGENTS.md`, qa-expert outside tests, implementer on `CLAUDE.md` or `AGENTS.md`. A command that sends data off the machine asks as in a read-only agent (rule `egress`). See the rows "Git state in a writer agent", "Write outside a writer agent's role" and "Egress from a read-only or writer agent" in the same guard section.
- Any subagent, writing or not, asks before `git push`, `merge`, `rebase`, `switch`, `gh pr create` and `gh pr merge` (rule `delegate`), so the orchestrating session does them.
- The `SubagentStart` hook gives `plugin/rules/delegate.md` as context to every subagent that can change files. It skips the built-in `Explore`, `Plan` and `claude-code-guide` agents and every `developer-os:` agent whose inline `tools:` line names none of Edit, Write, MultiEdit and NotebookEdit. So docs-writer, implementer and qa-expert get the rules, and the other plugin agents do not. See [SubagentStart](hooks.md#subagentstart---subagent-rulespy).

The guard's agent sets and the agents' `tools:` lines are tied by a check; see [Adding or changing an agent](#adding-or-changing-an-agent).

## Report contract

[functional-spec.md, section 3](../product/functional-spec.md#3-agents) gives the four final statuses, the P0-P3
scale and the closing line of each agent. The scale is defined in the [glossary](../glossary.md). This section adds how
the contract is enforced and read.

- Every agent file has a `## Final status` section with the four bullets `DONE`, `REVIEW`, `BLOCKED` and `CONTINUING`; the Agents stage fails without them.
- Every reviewer agent (an agent with an `## Output contract` that writes out the severity scale) carries one backlog-items clause word for word, so audit-to-backlog gets the same fields from each: category ID, `Where`, `Problem`, `Evidence`, `Fix`, `Size`, `Done when` and `Check`.
- A dispatching skill sends a report without a status line back once. audit-to-backlog treats a second miss as `BLOCKED` with `Unblock owner: orchestrator`; code-review makes the verdict `COMMENT` naming the blocker for any report that does not start with `DONE`.
- verifier's second line is its answer. `UNDECIDED` is a complete answer and goes with `DONE`; the caller keeps the finding with an `Unverified:` line and does not retry.
- scout returns everything inline, after the status line, as a list with a `file:line` or URL for each fact, then one `Not found:` line. A label the brief defines as a lookup on counts or fields (a verdict table with its conditions) is not a judgment: scout applies it and reports the label.
- research-analyst leads with the answer, labels an uncited claim `ASSUMPTION:` and ends with what it could not establish.
- implementer reports the commit sha, the changed files and the `Check` output before and after, then anything left undone and every deviation from the brief. For every check it claims, it quotes the `exit=` line the command printed or the check's own summary line, never a background notification's exit code, and beside it the `pwd` line that shows where the check ran.
- docs-writer reports one line per changed file with its code evidence, then open questions and the `git status --short --ignored` state of its edits. It treats a count in prose as a claim: counted on disk, or replaced by the names, and it runs the project's docs check after its edits and reports the result.
- frontend-reviewer labels each finding MEASURED or INFERRED, as performance-engineer does.

## Model overrides

Two plugin options, `reviewer_model` and `verifier_model`, set the `model` of the Agent call that dispatches
`developer-os:code-reviewer` and `developer-os:verifier`. Both are optional strings, empty by default.

- A model name is passed as the Agent call's `model`. Empty keeps the agent's own model, sonnet.
- When the dispatch fails because the model is unavailable, the skill dispatches once more without `model` and tells the user which model was unavailable.
- A P0 finding's verifier, and a security finding's, runs on `opus` whatever `verifier_model` says.
- code-review reads the options through `${user_config.reviewer_model}` and `${user_config.verifier_model}` in its Model options; audit-to-backlog reads them through the same two placeholders in its Delegate step, and in its Workflow variant passes the resolved names to `plugin/skills/audit-to-backlog/audit.js` as the `reviewerModel` and `verifierModel` args (a name made of plain characters; empty, an unexpanded `${...}` or anything else is ignored). The workflow sets them as the `model` of its `code-reviewer` dispatches (correctness and tests; `security-auditor` and the other reviewers keep their own model) and of its non-P0, non-security verifiers, and retries a failed reviewer or verifier once without the configured model (a reviewer only when one is configured); its result names a dropped reviewer model and the reviewers in `modelDropped`, which the session passes on. It does not report a dropped verifier model. pr-cycle (its conflict-resolution review), implement-backlog (the spec convergence verifier) and project-init (the verifier of its convention findings) dispatch with code-review's Model options.
- No option exists for the other agents; they run on the model in their frontmatter unless a caller passes `model`, as implement-backlog does for implementer.

The options live in `pluginConfigs` of the user-level `settings.json`; see [configuration.md](configuration.md) for where
they are read and written.

## Adding or changing an agent

1. Create `plugin/agents/<name>.md` with `name` equal to the file name, a one-line `description` of at most 450 characters, `tools`, `model` and `maxTurns`. Add `effort`, `skills` or `omitClaudeMd` only when the agent needs them.
2. Give it a `## Final status` section with the four statuses. A reviewer agent that writes out the severity scale also needs the shared backlog-items clause and the same P0-P3 wording as the glossary.
3. Put the agent in the guard's agent sets in `plugin/hooks/guard_core.py`: an agent with Bash and no file-writing tool belongs in `READ_ONLY`, and one with Bash and a file-writing tool in `WRITERS`. The docstring's list of read-only agents must match `READ_ONLY`. For a writing agent, define its role in `out_of_scope()`.
4. Add `agent <name>` to `plugin/SURFACE.txt`.
5. Add the agent's section to `site/agents.html`: an `<h2 id="<name>">` with Tools, Model and Turn cap facts that equal the frontmatter, and its chip on the landing page (`agents.html#<name>`).
6. Update the agent table in [functional-spec.md](../product/functional-spec.md#3-agents) and this page. Counts written as digits or as a number word before "agents" or "subagents" must match the disk; the Counts stage reports any that do not.
7. Run `bash scripts/check.sh`. The Agents, Surface, Chips, Counts, Session budget, References and Site stages cover the steps above.

The stages are described in [development.md, The check](../development.md#the-check) and the site pages in
[development.md, The site](../development.md#the-site). The skill equivalent is
[Adding or changing a skill](../development.md#adding-or-changing-a-skill).

## Related

- [functional-spec.md, Agents](../product/functional-spec.md#3-agents): the role, tools and closing line of each agent.
- [hooks.md](hooks.md): the guard and the `SubagentStart` hook.
- [configuration.md](configuration.md): the `reviewer_model` and `verifier_model` options.
- [skills.md](skills.md): the skills that dispatch the agents.
- [glossary.md](../glossary.md): the severity scale, verdicts and fresh verifier.
