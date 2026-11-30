---
status: current
owner: Mateusz Solecki
last-verified: 2026-11-25
---

# Architecture overview

developer-os has no process of its own. Its architecture is what Claude Code loads, when, and what
the agent then reads and writes on the user's behalf.

## 1. Repository layout

```
.claude-plugin/marketplace.json   marketplace: one plugin, source ./plugin
plugin/                           the installed payload
  .claude-plugin/plugin.json      name, version, description, license, keywords
  rules/core.md                   core rules, printed by a SessionStart cat hook
  SURFACE.txt                     public names, checked against the disk
  hooks/hooks.json                9 hooks, 10-second timeouts
  hooks/state-card.py             SessionStart: state card after compaction, resume or fork
  hooks/notices.py                SessionStart: version and vault-upkeep notices on startup
  hooks/brain-index.py            SessionStart: the project's vault notes on startup and /clear
  hooks/guard.py                  PreToolUse guard for Bash, Edit, Write and MultiEdit
  hooks/patterns.py               PostToolUse: a note when an edit adds a risky construct
  hooks/repeat-failure.py         PostToolUseFailure: stop retrying a call that failed 3 times
  hooks/capture-nudge.py          Stop hook: session wrap-up nudge
  skills/<name>/SKILL.md          34 skills
  agents/<name>.md                11 agents
  output-styles/<name>.md         4 output styles
  vault-template/                 copied by brain-setup
templates/project/                project template (not installed)
evals/                            claude plugin eval cases (not installed)
eval-history/                     eval scores per release; scripts/eval-summary.py creates it on its first run
tests/*.test.sh                   script tests: hooks, skill scripts, check.sh, skill-usage block
.agnix.toml                       agnix lint settings for CI
scripts/check.sh                  the repository suite, also run by CI
docs/                             this documentation; docs/plans/ is git-ignored
site/                             public documentation site, published by .github/workflows/pages.yml
```

Only `plugin/` reaches a user's machine through the marketplace. `templates/` and `evals/` stay in
the repository; skills that mention them say so.

## 2. Load model

What occupies the context of a session, and when:

| Part | When it loads | Size today | Limit |
|---|---|---|---|
| `rules/core.md` | Every `SessionStart`: startup, resume, `/clear`, compaction, fork | About 6.9 KB | 7000 bytes (`scripts/check.sh`); Claude Code caps hook output at 10,000 characters |
| `rules/parallel.md` | `SessionStart` (startup, resume, `/clear`, compaction) in a repository with more than one worktree | About 1.7 KB | 1856 bytes (`CAP` in `parallel-rules.py`) |
| State card | After a compaction, resume or fork inside a git repository | Up to 1024 bytes | The `CAP` in `state-card.py`; the check keeps rules plus card under 10,000 |
| Project note index | On startup and `/clear`, inside a git repository whose `_Context.md` names a vault project slug that has notes | Up to 3000 bytes | `CAP` and `MAX_NOTES` (25) in `brain-index.py`; a separate hook output, so it has its own 10,000-character cap (D30) |
| Skill names and descriptions | Every session, by Claude Code's skill listing; a skill with `disable-model-invocation: true` lists no description | About 11,650 characters for 34 skills | 80–1024 each, 12000 total of the listed ones (`scripts/check.sh`); the listing's own character budget, 1% of the context window, is shared with every other plugin and skill, and the least-invoked skills lose their descriptions first (D10) |
| Agent and output-style descriptions | Every session, by Claude Code's listings | Small | None in `check.sh` |
| A skill's body | When the model or the user invokes it | 0.8–17.5 KB per `SKILL.md` file | One screen where possible (CONTRIBUTING) |
| An agent's body | When a skill or the main agent dispatches it, in the subagent's own context | 2.0–5.3 KB per file | - |
| An output style | When selected; replaces the default style but keeps coding instructions | 0.7–2.2 KB | - |

The fixed cost per session is the core rules plus the listings. Everything else is paid only on
use, which is why conventions live in skills and not in the core rules.

## 3. Hook pipeline

```mermaid
sequenceDiagram
  participant CC as Claude Code
  participant R as SessionStart: cat core.md
  participant SS as SessionStart: state-card.py
  participant NO as SessionStart: notices.py
  participant BI as SessionStart: brain-index.py
  participant G as PreToolUse: guard.py
  participant P as PostToolUse: patterns.py
  participant F as PostToolUseFailure: repeat-failure.py
  participant N as Stop: capture-nudge.py
  CC->>R: session starts / resumes / compacts
  R-->>CC: stdout = core rules
  CC->>SS: resumes / compacts / forks
  SS-->>CC: stdout = state card
  CC->>NO: new session (startup)
  NO-->>CC: nothing or systemMessage (user) + additionalContext (agent)
  CC->>BI: new session (startup) or /clear
  BI-->>CC: nothing, or stdout = the project's vault notes, one line each
  CC->>G: every Bash, Edit, Write and MultiEdit call, JSON on stdin
  G-->>CC: nothing (allow normal flow), {"permissionDecision":"ask", reason} or additionalContext (fast-check reminder) on git commit
  CC->>P: after every Edit, Write and MultiEdit call, JSON on stdin
  P-->>CC: nothing, or additionalContext naming a risky construct the edit added
  CC->>F: a tool call failed, JSON on stdin
  F-->>CC: nothing, or additionalContext "stop retrying" at the third identical failure
  CC->>N: agent finishes a turn, JSON on stdin
  N-->>CC: exit 0, nothing or additionalContext "Run the developer-os:session-retro skill..."
```

- A `cat` hook prints `core.md` on every source, without Python. `state-card.py`, for `source`
  `compact`, `resume` or `fork` inside a git repository, prints the branch, the newest plan, `docs/plans/.devos-state.md` (skipped when older than
  7 days) and the worktrees, cut to whole lines within 1024 bytes.
- `notices.py`, for `source` `startup`, compares the plugin version with a marker in
  `${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/developer-os-<uid>}/notices/` (Claude Code has no install or
  update hook) and, when a vault is configured (the `brain_vault` option in the user-level `settings.json`, else the `Brain vault:` line of the user-level `CLAUDE.md`), counts `_inbox/` notes older than 7
  days and reads the last line of `_reports/garden-log.md`. It shows due notices to the user as a
  `systemMessage`, each throttled by its own marker.
- `brain-index.py`, for `source` `startup` or `clear`, reads the `Vault project slug:` line of `_Context.md`
  at the git root of `cwd` and the vault path the way `notices.py` does, reads the frontmatter of every vault
  note outside `_archive/`, `templates/`, `_views/` and `_reports/` (the first 4 KB of each regular file), and
  prints the notes of that project, the hub first, then newest `updated` first, within 25 lines and 3000 bytes.
  It writes nothing.
- `guard.py` extracts `tool_input.command` with a regular expression, unescapes JSON, joins line continuations,
  drops quotes, splits on semicolons, newlines, ampersands, pipes, parentheses and backticks, and scans the words of each segment. Quotes are stripped on
  purpose, so a mention such as `echo "pnpm add zod"` also asks; a quoted commit message (`-m "..."`, or a quoted-delimiter heredoc inside `$(…)`) is read as one word. Any parse failure prints nothing. For Edit, Write and MultiEdit it reads
  `tool_input.file_path` (and an Edit's `old_string`/`new_string`, a MultiEdit's `edits`, a Write's `content`) instead and asks when the path is a secret file or part of the user-level Claude config
  (also under `CLAUDE_CONFIG_DIR`), compared without case and through up to 8 symlink hops, or when an Edit, MultiEdit or Write adds a skip or focus marker to a test file (a Write against the file on disk; vendored `node_modules/`, `vendor/` and `.venv/` paths are not test files), or when the path is inside the knowledge vault and the new text matches brain-capture's secret patterns. A Bash call from one of the
  read-only review agents, named by `agent_type`, also asks when it writes. A `git commit` that hits no category gets an
  `additionalContext` reminder to run the fast check, with no decision.
- `patterns.py`, after an Edit, Write or MultiEdit, scans only the text the edit adds against a closed
  table of risky constructs keyed by file extension and adds a note as `additionalContext`, once per
  pattern and file in a session; it never decides or blocks.
- `capture-nudge.py` reads `session_id` and `transcript_path` from the input, counts the
  `tool_use` blocks of the transcript's assistant lines, defers while a background task
  launched in the session has no `<task-notification>` and a fresh output file under a `tasks/`
  directory, or while a Monitor started in the last 30 minutes has no terminal notice, and records a per-session
  marker in `${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/developer-os-<uid>}/capture-nudge/` so it fires once. Markers 8 days old
  or older are removed.
- `repeat-failure.py` hashes the agent, tool and input of each failed call (for Bash, the command),
  keeps the counts per session in `${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/developer-os-<uid>}/repeat-failure/`,
  and at the third failure of the same hash, each within 10 minutes of the last, adds a "stop retrying" reminder. It stores no command text.

The seven scripts are Python 3, standard library only; without `python3` they fail open. Exact inputs, outputs and switches: [reference/hooks.md](../reference/hooks.md).

## 4. Skill composition

Skills call each other by name and dispatch agents. The dependencies that exist today:

```mermaid
flowchart LR
  pr-finish --> pr-cycle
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
  implement-backlog --> code-review
  bug-triage --> research-analyst[[research-analyst]]
  spec -. backlog items .-> implement-backlog
  audit-to-backlog -. backlog .-> implement-backlog
  project-baseline -. BASE items .-> implement-backlog
  session-retro --> brain-capture
  brain-setup --> brain-search
  brain-setup -. offers .-> brain-import-memory
  bug-triage -. offers .-> brain-capture
  deploy-checklist -. offers .-> brain-capture
  code-reviewer -. preloads .-> defensive-coding-conventions
  qa-expert -. preloads .-> testing-conventions
```

Every dispatched agent answers with a final status (`DONE`, `REVIEW`, `BLOCKED`, `CONTINUING`) that
the orchestrating skill reads before integrating. Solid arrows are invocations; dotted arrows are hand-offs through a file (the backlog), an offer
the user accepts, or a step one skill borrows from another (fix-pr applies pr-cycle's Trust check). Other edges: pr-cycle sends its conflict resolutions to code-reviewer; session-retro calls brain-search and offers docs-sync; brain-garden runs brain-compile for a shared rule the user names; bug-triage offers spec; brain-compile borrows brain-capture's step 5 secret scan and brain-import-memory its steps 5 and 6. Three skills sit outside the diagram: parallel-lanes reviews its integrated branch through
code-review, brain-project-refresh leaves a missing hub as an inbox draft for brain-review, and project-init runs
project-baseline, docs-sync and instruction-review up to their reports, loads each applicable conventions skill and
sends blocking findings to the verifier as audit-to-backlog does. audit-to-backlog also
dispatches database-reviewer (data) and infra-reviewer (infra); code-review adds them for migration,
schema, query, IaC or CI diffs; docs-sync may hand approved items to docs-writer; project-baseline asks
dependency-upgrader for the three dependencies furthest behind; session-retro, docs-sync, brain-search and
brain-capture hand any searching or collecting they delegate to scout. The backlog contract shared by audit-to-backlog, project-baseline and
implement-backlog is the `Backlog: <todo path>, <done path>` line, defaulting to `TODO.md` and
`TODO-done.md` ([reference/configuration.md](../reference/configuration.md)).

## 5. Data flows

| Flow | Reads | Writes | Leaves the machine? |
|---|---|---|---|
| Session start | `rules/core.md`; after compaction, resume or fork, `git` state and `docs/plans/.devos-state.md` of the repository root | - | As context to the model provider |
| Task state | - | `docs/plans/.devos-state.md` (implement-backlog, pr-cycle, audit-to-backlog, parallel-lanes) | No |
| Brain search | Vault Markdown (`rg`), skipping `_archive/`, `templates/`, `_views/` | - | Notes read go to the model provider |
| Capture / compile | Session context; vault for duplicates | One file in `_inbox/` | Only as context |
| Review / garden | Vault | Named moves and edits; `_reports/garden-log.md` | Only as context |
| Notices hook | `plugin.json`, the user-level `settings.json` and `CLAUDE.md` (for the vault path), `_inbox/*.md` (first 2 KB), `_reports/garden-log.md` (last 4 KB) | Markers in the plugin data directory | Counts and dates only, to the user and as context |
| Setup | `vault-template/`, `~/.claude/CLAUDE.md`, `~/.claude/settings.json` | Vault files; the two config edits | No |
| Skill usage | `~/.claude/projects/**/*.jsonl` (counts only, `--no-filename`) | - | Counts only, as context |
| Session retro | `git`, `gh pr list` (read-only) | Approved items only | `gh` queries GitHub |
| PR skills | `git`, `gh` | Commits, pushes, PR body, thread replies after approval | Yes, to GitHub, after approval |
| Verifier | The claim and the repository path | - | No |
| Routines (optional, user-built) | The vault repository in Anthropic's cloud | `_inbox/` notes, an issue comment | Yes; see [workflow.md](../workflow.md#away-from-the-desk-optional) |

The plugin makes no network call itself. What the agent reads becomes model context; an agent with
web tools could send it further, which the plugin cannot prevent ([SECURITY.md](../../SECURITY.md)).

## 6. Trust boundaries

| Boundary | Untrusted input | Control |
|---|---|---|
| Vault notes | Text a past session or a phone capture wrote | Skills treat notes as data and never run commands or open URLs from them; phone captures arrive in `_inbox/` |
| PR review comments, issues, CI logs, code comments | Anyone who can comment, file an issue or push code | fix-pr, pr-cycle, bug-triage and code-review treat them as data and flag text that tries to instruct the agent; fix-pr flags non-collaborators; four `injection-*` evals check it |
| Code, diffs, fixtures, fetched pages | The reviewed repository or the web | Every agent prompt states they are data; research-analyst and scout never fetch a URL built from local file contents |
| External repositories | `.claude/settings.json`, hooks, `.mcp.json` of a client or OSS repo | Core rule: read them before the first session, use a sandbox or plan mode, never copy them into user config unread |
| Subagent output | A delegate's edits | Core rule: auth/2FA/security changes from a subagent are unauthorized until reviewed; compare `git status` and `git diff` |
| Plugin updates | A new commit's hooks and rules | `SECURITY.md`: review the diff from the installed commit before updating; auto-update is off by default |
| Project instructions | A cloned repository's `CLAUDE.md` naming a vault | The brain skills and the notices hook read the `brain_vault` option from the user-level `settings.json`, else the `Brain vault:` line from the user-level `CLAUDE.md`, never a project file (D5, D22); the hook prints counts, never note names |
| Session transcripts | Past conversations | skill-usage reads them and reports only counts; the capture-nudge hook reads the current session's transcript for its tool-call count and background-task and Monitor state, never printing its content; session-retro and docs-sync never open them |

## 7. Validation

`scripts/check.sh` is the single local gate, run before every commit and by
`.github/workflows/check.yml` (which sets up agnix, gitleaks and ripgrep first; the agnix lint runs inside the script) on pushes to `development` and `main` and on pull requests. Its stages
and prerequisites are in [development.md](../development.md#the-check). Behavior is checked
separately by the evals, by hand ([evals/README.md](../../evals/README.md)).
