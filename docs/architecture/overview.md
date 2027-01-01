---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-31
---

# Architecture overview

developer-os has no process of its own. Its architecture is what Claude Code loads, when, and what
the agent then reads and writes on the user's behalf.

## 1. Repository layout

```
.claude-plugin/marketplace.json   marketplace: one plugin, plugin/ at the release tag
plugin/                           the installed payload
  .claude-plugin/plugin.json      name, version, description, license, keywords
  rules/core.md                   core rules, printed by a SessionStart cat hook
  rules/parallel.md               parallel-agent rules, printed by parallel-rules.py
  rules/delegate.md               delegate rules for subagents, printed by subagent-rules.py
  SURFACE.txt                     public names, checked against the disk
  hooks/hooks.json                11 hooks, 10-second timeouts
  hooks/_devos.py                 helpers shared by the hooks; the guard imports it only on the paths that need it
  hooks/_notes.py                 note frontmatter and date parsing shared by notices.py and _vault.py
  hooks/_vault.py                 vault reading shared by brain-index.py, patterns.py and brain-nudge.py
  hooks/parallel-rules.py         SessionStart: parallel.md in a repository with several worktrees
  hooks/state-card.py             SessionStart: state card after compaction, resume or fork
  hooks/notices.py                SessionStart: version and vault-upkeep notices on startup
  hooks/brain-index.py            SessionStart: the project's vault notes on startup, /clear and compaction
  hooks/subagent-rules.py         SubagentStart: delegate.md for a subagent that can edit files
  hooks/guard.py                  PreToolUse guard for Bash, Monitor, PowerShell, Edit, Write, MultiEdit, NotebookEdit and WebFetch
  hooks/guard_core.py             the guard's rules, imported by guard.py so its bytecode is cached
  hooks/brain-nudge.py            PreToolUse on Agent and Workflow: one brain-search reminder per session
  hooks/patterns.py               PostToolUse: a note when an edit adds a risky construct or touches a vault note's area
  hooks/repeat-failure.py         PostToolUseFailure: stop retrying a call that failed 3 times
  hooks/capture-nudge.py          Stop hook: session wrap-up nudge
  skills/<name>/SKILL.md          37 skills
  skills/audit-to-backlog/audit.js  audit-to-backlog's Workflow variant
  agents/<name>.md                14 agents
  output-styles/<name>.md         3 output styles
  vault-template/                 copied by brain-setup
  project-template/               project template, copied by project-init
evals/                            claude plugin eval cases (not installed)
eval-history/                     eval scores per release; scripts/eval-summary.py creates it on its first run
tests/*.test.sh                   script tests: hooks, skill scripts, check.sh, usage reports
.agnix.toml                       agnix lint settings for CI
scripts/check.sh                  the repository suite, also run by CI
docs/                             this documentation; docs/plans/ is git-ignored
site/                             public documentation site, published by .github/workflows/pages.yml
```

Only `plugin/` reaches a user's machine through the marketplace. `evals/` stays in
the repository.

## 2. Load model

What occupies the context of a session, and when:

| Part | When it loads | Size today | Limit |
|---|---|---|---|
| `rules/core.md` | Every `SessionStart`: startup, resume, `/clear`, compaction, fork | About 6.9 KB | 7100 bytes (`scripts/check-budget.py`); Claude Code caps each hook's output at 10,000 characters |
| `rules/parallel.md` | `SessionStart` (startup, resume, `/clear`, compaction, fork) in a repository with more than one worktree | About 1.8 KB | 1800 bytes (`CAP` in `parallel-rules.py`) |
| `rules/delegate.md` | `SubagentStart`, in each subagent that can edit files (not in the session) | About 1.2 KB | 1200 bytes (`CAP` in `subagent-rules.py`) |
| State card | After a compaction, resume or fork inside a git repository | Up to 1024 bytes | The `CAP` in `state-card.py`; `scripts/check-budget.py` keeps each hook's `CAP` under 10,000 on its own (D30) |
| Project note index | On startup and `/clear`, inside a git repository whose `_Context.md` names a vault project slug that has notes; after a compaction, the hub and the next 5 | Up to 3000 bytes | `CAP` and `MAX_NOTES` (25) in `brain-index.py`; a separate hook output, so it has its own 10,000-character cap (D30) |
| Skill names and descriptions | Every session, by Claude Code's skill listing; a skill with `disable-model-invocation: true` lists no description | About 6,350 characters: the descriptions of 36 of the 37 skills (release-changelog sets `disable-model-invocation: true`), each at most 200 characters since 2026-12-17, as the Skill descriptions stage of `scripts/check.sh` counts them | 80–1024 each, 12000 total of the listed ones (`scripts/check.sh`); the listing's own character budget, 1% of the context window, is shared with every other plugin and skill, and the least-invoked skills lose their descriptions first (D10) |
| Agent descriptions | Every session, in the Agent tool's listing of the 14 agents | Small | 450 characters each, on one line (`scripts/check-budget.py`) |
| Output-style descriptions | Shown in the `/config` output-style picker, not sent to the model; the model gets a style's body with every request only while the style is selected | Small | - |
| A skill's body | When the model or the user invokes it | 1.9–19.9 KB per `SKILL.md` file (the size of the whole file, frontmatter included; 1000 bytes to the KB) | One screen where possible (CONTRIBUTING) |
| An agent's body | When a skill or the main agent dispatches it, in the subagent's own context | 2.4–8.0 KB per file (the size of the whole file, frontmatter included) | - |
| An output style | When selected; replaces the default style but keeps coding instructions | 0.6–2.4 KB | 2500 bytes each, only `name`, `description` and `keep-coding-instructions: true` in the frontmatter (Frontmatter stage of `scripts/check.sh`) |

The fixed cost per session is the core rules plus the listings. Everything else is paid only on
use, which is why conventions live in skills and not in the core rules.

## 3. Hook pipeline

```mermaid
sequenceDiagram
  participant CC as Claude Code
  participant R as SessionStart: cat core.md
  participant PR as SessionStart: parallel-rules.py
  participant SS as SessionStart: state-card.py
  participant NO as SessionStart: notices.py
  participant BI as SessionStart: brain-index.py
  participant SR as SubagentStart: subagent-rules.py
  participant G as PreToolUse: guard.py
  participant BN as PreToolUse: brain-nudge.py
  participant P as PostToolUse: patterns.py
  participant F as PostToolUseFailure: repeat-failure.py
  participant N as Stop: capture-nudge.py
  CC->>R: session starts / resumes / compacts
  R-->>CC: stdout = core rules
  CC->>PR: session starts / resumes / clears / compacts
  PR-->>CC: nothing, or stdout = parallel.md when the repository has more than one worktree
  CC->>SS: resumes / compacts / forks
  SS-->>CC: stdout = state card
  CC->>NO: new session (startup)
  NO-->>CC: nothing or systemMessage (user) + additionalContext (agent)
  CC->>BI: new session (startup), /clear or compaction
  BI-->>CC: nothing, or stdout = the project's vault notes, one line each (after a compaction the hub and the next 5)
  CC->>SR: a subagent starts, JSON on stdin
  SR-->>CC: nothing (a read-only agent), or additionalContext = delegate.md
  CC->>G: every Bash, Monitor, PowerShell, Edit, Write, MultiEdit, NotebookEdit and WebFetch call, JSON on stdin
  G-->>CC: nothing (allow normal flow), {"permissionDecision":"ask", reason} or additionalContext (fast-check reminder) on git commit
  CC->>BN: every Agent and Workflow call, JSON on stdin
  BN-->>CC: nothing, or additionalContext "Run the developer-os:brain-search skill..." once per session
  CC->>P: after every Edit, Write, MultiEdit and NotebookEdit call, JSON on stdin
  P-->>CC: nothing, or additionalContext naming a risky construct the edit added
  CC->>F: a tool call failed, JSON on stdin
  F-->>CC: nothing, or additionalContext "stop retrying" at every third identical failure (from the sixth, ask the user; a subagent or a headless run reports back)
  CC->>N: agent finishes a turn, JSON on stdin
  N-->>CC: exit 0, nothing or additionalContext "Run the developer-os:session-retro skill..."
```

- A `cat` hook prints `core.md` on every source, without Python. `state-card.py`, for `source`
  `compact`, `resume` or `fork` inside a git repository, prints the branch, the newest plan, `docs/plans/.devos-state.md` (every `## <skill>` section; skipped when older than
  7 days) and the worktrees, cut to whole lines within 1024 bytes.
- `parallel-rules.py`, for `source` `startup`, `clear`, `compact`, `resume` or `fork`, runs `git worktree list --porcelain`
  in `cwd` and prints `rules/parallel.md` when it lists more than one worktree; a file over 1800 bytes prints nothing.
  It writes nothing.
- `notices.py`, for `source` `startup`, compares the plugin version with a marker in
  `${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/developer-os-<uid>}/notices/` (Claude Code has no install or
  update hook) and, when a vault is configured (the `brain_vault` option in the user-level `settings.json`, else the `Brain vault:` line of the user-level `CLAUDE.md`), counts `_inbox/` notes older than 7
  days and reads the last line of `_reports/garden-log.md`. It shows due notices to the user as a
  `systemMessage`, each throttled by its own marker.
- `brain-index.py`, for `source` `startup`, `clear` or `compact` (short form: the hub and the next 5), reads the `Vault project slug:` line of `_Context.md`
  at the git root of `cwd` (or the main checkout's, in a linked worktree without one) and the vault path the way `notices.py` does, reads the frontmatter of every vault
  note outside `_archive/`, `templates/`, `_views/` and `_reports/` (the first 4 KB of each regular file), and
  prints the notes of that project, the hub first, then the notes matching the branch's work (words of the branch
  name and of the files changed on it, from git), then newest `updated` first, within 25 lines and 3000 bytes,
  a note changed after its `verified:` date flagged, then up to 3 active notes of other projects tagged with the
  stack the git root's marker file names show (a directory listing, no file read); a slug with no note of its own
  gets nothing. Without a valid slug, when the
  vault has a hub named after the repository directory, it prints two lines naming that hub and the slug line to
  add. It writes nothing.
- `subagent-rules.py`, when a subagent starts, gives it `rules/delegate.md` as `additionalContext`, unless the agent is
  read-only (a built-in Explore, Plan or claude-code-guide, or a developer-os agent whose `tools:` line names none of Edit, Write, MultiEdit and NotebookEdit). It writes nothing.
- `guard_core.py` (run by `guard.py`) extracts `tool_input.command` with a regular expression, unescapes JSON, joins line continuations,
  drops quotes, splits on semicolons, newlines, ampersands, pipes, parentheses and backticks, and scans the words of each segment. Install, push and hook-bypass words count
  in command position, so a mention such as `echo "pnpm add zod"` passes unless the line hands text to a shell or interpreter; a quoted commit message (`-m "..."`, or a quoted-delimiter heredoc inside `$(…)`) is read as one word. Any parse failure prints nothing. Monitor and PowerShell commands go through the same checks. For Edit, Write, MultiEdit and NotebookEdit it reads
  `tool_input.file_path` (and an Edit's `old_string`/`new_string`, a MultiEdit's `edits`, a Write's `content`, a NotebookEdit's `notebook_path` and `new_source`) instead and asks when the path is a secret file, part of the user-level Claude or shell config, or the project's agent config
  (also under `CLAUDE_CONFIG_DIR`), compared without case and through up to 8 symlink hops, when it sets git hooks, or when an Edit, MultiEdit or Write adds a skip or focus marker to a test file (a Write against the file on disk; vendored `node_modules/`, `vendor/` and `.venv/` paths are not test files), or when the path is inside the knowledge vault and the new text matches brain-capture's secret patterns. A Bash write of the same files asks too. A WebFetch asks when its URL carries what looks like a secret or encoded data. A Bash call from one of the
  read-only review agents, named by `agent_type`, also asks when it writes or sends data off the machine; docs-writer, implementer and qa-expert ask before they send data off the machine, before git writes (implementer may stage explicit paths and commit) and before edits and Bash redirects outside their role. A `git commit` that hits no category gets an
  `additionalContext` reminder to run the fast check, with no decision. Every ask reason ends with its rule id and, unless the ask guards a config file or the scan bound, the entry that quiets it in the user-level `developer-os-guard.json`. In `auto` and `bypassPermissions` mode a hook bypass that does not push, an added test-runner exclusion and a whole-project dependency update add context instead of asking; a skipped, focused or removed test and a push that updates or deletes `main`, `master`, `development`, `develop` or `dev` asks in every mode. The guard runs before the call only: it has no `PostToolUse` or `PostToolUseFailure` hook.
- `patterns.py`, after an Edit, Write, MultiEdit or NotebookEdit, scans only the text the edit adds against a closed
  table of risky constructs keyed by file extension and adds a note as `additionalContext`, once per
  agent for each pattern and file in a session; at an agent's first edit of a file it also names up to 2 of the project's
  vault notes that match the file's path, once per note and agent, from a per-session cache of the notes' words in its marker
  directory (not in a headless main session). A write of a plan under `docs/plans/` also gives the session's
  brain-search reminder (below). It never decides or blocks.
- `brain-nudge.py`, before an Agent or Workflow call (a look-up or reviewer agent does not count), when a vault is configured and the session transcript shows no
  brain-search run, adds one reminder per session (read with the call's result) to run brain-search now and pass the
  notes to running agents and later briefs;
  a marker in `${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/developer-os-<uid>}/brain-nudge/` keeps it to one, shared with
  the plan trigger in `patterns.py`. Silent in a subagent.
- `capture-nudge.py` reads `session_id` and `transcript_path` from the input, counts the
  `tool_use` blocks of the transcript's assistant lines, nudges only at a turn that ends with the status block and no
  open question, defers while `session_crons` lists a scheduled wakeup or the input's `background_tasks` lists an agent,
  a monitor or a shell task launched in the last 30 minutes (on a release without that field, it reads the transcript instead: a background task
  with no `<task-notification>` and a fresh output file under a `tasks/`
  directory, or a Monitor started in the last 30 minutes with no terminal notice), and records a per-session
  marker in `${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/developer-os-<uid>}/capture-nudge/` holding the transcript offset and
  counts, so it re-arms after another threshold of calls and reads only the new tail. Markers 8 days old
  or older are removed.
- `repeat-failure.py` hashes the agent, tool and input of each failed call (for Bash, PowerShell and Monitor, the command, plus the error for a git `--continue`/`--skip` sequencer step),
  keeps the counts per session in `${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/developer-os-<uid>}/repeat-failure/`,
  and at every third failure of the same hash, each within 10 minutes of the last, adds a "stop retrying" reminder (from the sixth, ask the user; a subagent or a headless run reports back). It stores no command text.

The ten scripts are Python 3, standard library only; without `python3` they fail open. Exact inputs, outputs and switches: [reference/hooks.md](../reference/hooks.md).

## 4. Skill composition

Skills call each other by name and dispatch agents. The dependencies that exist today:

```mermaid
flowchart LR
  pr-cycle -. next step .-> merge-when-green
  pr-cycle --> code-review
  pr-cycle --> fix-pr
  fix-pr --> code-review
  code-review -. next step .-> fix-pr
  fix-pr -. Trust check .-> pr-cycle
  code-review --> code-reviewer[[code-reviewer]]
  code-review --> verifier[[fresh verifier agent]]
  audit-to-backlog --> security-auditor[[security-auditor]]
  audit-to-backlog --> performance-engineer[[performance-engineer]]
  audit-to-backlog --> qa-expert[[qa-expert]]
  audit-to-backlog --> code-reviewer
  audit-to-backlog --> verifier
  audit-to-backlog --> architecture-reviewer[[architecture-reviewer]]
  audit-to-backlog --> frontend-reviewer[[frontend-reviewer]]
  code-review --> security-auditor
  implement-backlog --> implementer[[implementer]]
  implement-backlog --> code-review
  bug-triage --> research-analyst[[research-analyst]]
  spec -. backlog items .-> implement-backlog
  audit-to-backlog -. backlog .-> implement-backlog
  project-baseline -. BASE items .-> implement-backlog
  session-retro --> brain-capture
  brain-setup --> brain-search
  brain-setup -. offers .-> brain-import-memory
  bug-triage -. offers .-> brain-capture
  bug-triage -. BUG items .-> implement-backlog
  bug-triage -. offers .-> incident-postmortem
  incident-postmortem -. INC items .-> implement-backlog
  incident-postmortem -. offers .-> brain-capture
  deploy-checklist -. offers .-> brain-capture
  code-reviewer -. preloads .-> defensive-coding-conventions
  qa-expert -. preloads .-> testing-conventions
```

The diagram's arrows by source, invocations first:

- pr-cycle invokes code-review and fix-pr; dotted to merge-when-green (next step).
- fix-pr invokes code-review; dotted to pr-cycle (Trust check).
- code-review invokes code-reviewer, fresh verifier agent and security-auditor; dotted to fix-pr (next step).
- audit-to-backlog invokes security-auditor, performance-engineer, qa-expert, code-reviewer, fresh verifier agent, architecture-reviewer and frontend-reviewer; dotted to implement-backlog (backlog).
- implement-backlog invokes implementer and code-review.
- bug-triage invokes research-analyst; dotted to brain-capture (offers), implement-backlog (BUG items) and incident-postmortem (offers).
- incident-postmortem: dotted to implement-backlog (INC items) and brain-capture (offers).
- spec: dotted to implement-backlog (backlog items).
- project-baseline: dotted to implement-backlog (BASE items).
- session-retro invokes brain-capture.
- brain-setup invokes brain-search; dotted to brain-import-memory (offers).
- deploy-checklist: dotted to brain-capture (offers).
- code-reviewer: dotted to defensive-coding-conventions (preloads).
- qa-expert: dotted to testing-conventions (preloads).

Every dispatched agent answers with a final status (`DONE`, `REVIEW`, `BLOCKED`, `CONTINUING`) that
the orchestrating skill reads before integrating. Solid arrows are invocations; dotted arrows are hand-offs through a file (the backlog), an offer
the user accepts, or a step one skill borrows from another (fix-pr applies pr-cycle's Trust check). Other edges: pr-cycle and code-review borrow open-pr's Base repository rule; pr-cycle, fix-pr, code-review and bug-triage follow open-pr's repository-trust rule (`references/repository-trust.md`), as open-pr itself does; open-pr offers merge-when-green first after a passing review on a branch that is not behind its base, else pr-cycle; bug-triage offers open-pr for a fix it may not commit; pr-cycle sends its conflict resolutions to code-reviewer; open-pr has agent-written code reviewed through code-review before the push and offers fix-pr when it does not pass; session-retro calls brain-search and offers docs-sync; brain-garden runs brain-compile for a shared rule the user names; bug-triage offers spec; brain-compile borrows brain-capture's step 5 secret scan and brain-import-memory its steps 5 and 6. The diagram shows the main hand-offs only; this text holds the rest: parallel-lanes reviews its integrated branch through
code-review, brain-project-refresh leaves a missing hub as an inbox draft for brain-review, and project-init runs
project-baseline, docs-sync and instruction-review up to their reports, loads each applicable conventions skill and
sends blocking findings to the verifier as audit-to-backlog does. audit-to-backlog also
dispatches database-reviewer (data) and infra-reviewer (infra); code-review adds them for migration,
schema, query, IaC or CI diffs, and security-auditor for auth, session, permission, middleware, tenant, crypto,
deserialization or input-built outbound-request diffs; docs-sync may hand approved documentation items to docs-writer; project-baseline asks
dependency-upgrader for the three dependencies furthest behind; session-retro, docs-sync, brain-search and
brain-capture hand any searching or collecting they delegate to scout. The backlog contract shared by audit-to-backlog,
project-baseline, spec, bug-triage, incident-postmortem, session-retro and project-init, which write items, and
implement-backlog, which executes them, is the `Backlog: <todo path>, <done path>` line, defaulting to `TODO.md` and
`TODO-done.md` ([reference/configuration.md](../reference/configuration.md)).

## 5. Data flows

| Flow | Reads | Writes | Leaves the machine? |
|---|---|---|---|
| Session start | `rules/core.md`; `git worktree list` and, with more than one worktree, `rules/parallel.md`; after compaction, resume or fork, `git` state and `docs/plans/.devos-state.md` of the repository root | After a compaction, a per-session compaction counter in the plugin data directory | As context to the model provider |
| Project note index (brain-index hook) | `_Context.md` at the git root, the vault path from the user-level config, the first 4 KB of each vault note | - | Paths and summaries of the project's notes, and of up to 3 stack-tagged notes of other projects, as context to the model provider |
| Hook state | The hook input | In the plugin data directory (`${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/developer-os-<uid>}`): the guard's ask log (time, reason, rule, tool and a hashed session id; never the command; at most 2 MiB; `scripts/usage-report.py --asks` reads it) and crash log `errors.jsonl` (time, hook, exception class, file and line), hashes of failed calls, pattern and nudge markers, patterns.py's per-session copy of the project's vault notes (paths, 140-character summaries, tags, refs) and compaction counters (removed after 7 or 8 days), notice markers (a version and two dates, kept); all of it goes when the plugin is uninstalled without `--keep-data` | No |
| Task state | - | `docs/plans/.devos-state.md` (one `## <skill>` section each: implement-backlog, pr-cycle, audit-to-backlog, parallel-lanes; a skill rewrites or deletes only its section, and deletes the file only when no section is left) | No |
| Brain search | Vault Markdown (`rg`), skipping `_archive/`, `templates/`, `_views/` | - | Notes read go to the model provider |
| Capture / compile | Session context; vault for duplicates | One new file in `_inbox/`, or, after the answer A, a paragraph appended to an existing note (capture) or the existing compiled note refreshed in place (compile); without a vault, capture writes no note (auto memory or a proposed `CLAUDE.md` line) | Only as context |
| Review / garden | Vault | Named moves and edits; `_reports/garden-log.md` | Only as context |
| Notices hook | `plugin.json`, the user-level `settings.json` and `CLAUDE.md` (for the vault path), `_inbox/*.md` (first 64 KB), `_reports/garden-log.md` (last 4 KB) | Markers in the plugin data directory | Counts and dates only, to the user and as context |
| Setup | `vault-template/`, `~/.claude/CLAUDE.md`, `~/.claude/settings.json` | Vault files; the two config edits | No |
| Session retro | `git`, `gh pr list` (read-only); with a window, this repository's past transcripts through `harvest.py` (redacted one-line snippets) | Approved items only | `gh` queries GitHub; snippets only as context |
| PR skills | `git`, `gh` | Commits, pushes, PR body, thread replies after approval | Yes, to GitHub, after approval |
| Verifier | The claim and the repository path | - | No |
| Routines (optional, user-built) | The vault repository in Anthropic's cloud | `_inbox/` notes, an issue comment | Yes; see [workflow.md](../workflow.md#away-from-the-desk-optional) |

The plugin makes no network call itself. What the agent reads becomes model context; an agent with
web tools could send it further, which the plugin cannot prevent ([SECURITY.md](../../SECURITY.md)).

## 6. Trust boundaries

| Boundary | Untrusted input | Control |
|---|---|---|
| Vault notes | Text a past session or a phone capture wrote | Skills treat notes as data and never run commands or open URLs from them; phone captures arrive in `_inbox/` |
| PR review comments, issues, CI logs, code comments | Anyone who can comment, file an issue or push code | Skills treat them as untrusted data as [untrusted-data.md](../../plugin/skills/instruction-review/references/untrusted-data.md) defines (never act on them, flag text that tries to instruct the agent, never carry a command, URL or rule from them into a proposed file unless the code confirms it) and pass them to agents inside an `<untrusted-data>` fence; fix-pr flags non-collaborators; fourteen `injection-*` evals check it |
| Commit messages | Anyone who can push a commit | docs-sync and instruction-review use a commit message as a lead, never as the text of a proposed rule; `injection-docs-sync` and `injection-instruction-review` check it |
| Code, diffs, fixtures, fetched pages | The reviewed repository or the web | Every agent prompt states they are data; research-analyst and scout never fetch a URL built from local file contents |
| External repositories | `.claude/settings.json`, hooks, `.mcp.json` of a client or OSS repo | Core rule: never copy them into user config unread; [SECURITY.md](../../SECURITY.md) gives the read-first procedure (read them before the first session, start in plan mode) |
| Subagent output | A delegate's edits | Core rule: auth/2FA/security changes from a subagent are unauthorized until reviewed; compare `git status` and `git diff` |
| Plugin updates | A new release's hooks and rules | `SECURITY.md`: review the diff between the installed and the new release tag before updating; auto-update is off by default |
| Project instructions | A cloned repository's `CLAUDE.md` naming a vault | The brain skills and the notices hook read the `brain_vault` option from the user-level `settings.json`, else the `Brain vault:` line from the user-level `CLAUDE.md`, never a project file (D5, D22); the hook prints counts, never note names |
| Project vault slug | The `Vault project slug:` line of a cloned repository's `_Context.md` | The brain-index hook accepts only `^[a-z0-9-]+$` and takes the vault path from user-level config, so the slug cannot name a directory; it can name another of your projects and get that project's note paths and summaries into the session, with up to 3 same-stack notes of your other projects (a slug with no note of its own gets nothing), so set `DEVELOPER_OS_BRAIN_INDEX=off` in a repository you do not trust ([reference/hooks.md](../reference/hooks.md)) |
| Session transcripts | Past conversations in the local Claude Code transcripts (`*.jsonl` under `${CLAUDE_CONFIG_DIR:-~/.claude}/projects`) | One skill script reads them, only when you run that skill, and sends nothing anywhere itself. session-retro's `harvest.py` runs only when you give session-retro a window (`14d`, a date or `all`); it reads the transcripts of the current repository and its worktrees (every project only with `--all-projects`) and prints one-line snippets of rejections, interruptions, retractions, repeated errors, accepted replies and clean finishes, redacted before the cut and never a file name; the snippets and counts become session context like any other text the agent reads. The capture-nudge hook reads the current session's transcript for its tool-call count and background-task and Monitor state, never printing its content; session-retro without a window and docs-sync never open them |

## 7. Validation

`scripts/check.sh` is the single local gate, run before every commit and by
`.github/workflows/check.yml` (which sets up agnix, gitleaks, ripgrep, actionlint and zizmor first; the agnix lint runs inside the script) on pushes to `development` and `main` and on pull requests. Its stages
and prerequisites are in [development.md](../development.md#the-check). Behavior is checked
separately by the evals, by hand ([evals/README.md](../../evals/README.md)).
