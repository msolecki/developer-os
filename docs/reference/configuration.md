---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-31
---

# Configuration reference

The plugin has no configuration file of its own at user level. It is configured through optional plugin options
and through lines and keys in files the user already has, which the skills read; the user may add a guard quiet
file and a project one optional file of guard rules. This page lists every one of them.

## User level

| Setting | Where | Read by | Written by |
|---|---|---|---|
| Plugin option `brain_vault` (optional, a directory) | `pluginConfigs` in the user-level `settings.json`, the only settings file the hooks read (they do not read managed settings); skills get the value Claude Code substitutes; Claude Code ignores project and local entries (D5) | All brain skills, the bug-triage, audit-to-backlog, spec, implement-backlog and session-retro skills, the core rule that runs brain-search before large tasks, and the notices, note-index, patterns, brain-nudge and guard hooks, before the `Brain vault:` line | The user, in the plugin's configuration dialog or `/config` |
| Plugin options `reviewer_model`, `verifier_model` (optional, strings, default empty) | `pluginConfigs` in the user-level `settings.json`; never a project's | The skills that dispatch `developer-os:code-reviewer` and `developer-os:verifier` (code-review, audit-to-backlog, through `${user_config.KEY}` in the skill text); a model name is passed as the Agent call's `model`, empty keeps the agent's own (sonnet); when the model is unavailable the dispatch is retried once without it and the user is told; a P0 or security finding's verifier stays on opus | The user, in the plugin's configuration dialog or `/config` |
| Plugin options `notices`, `brain_index`, `parallel_rules`, `delegate_rules`, `repeat_failure`, `capture_nudge` (optional, booleans, default on) | `pluginConfigs` in the user-level `settings.json`; never a project's | The hook of the same name; `false` turns it off like its `DEVELOPER_OS_*=off` switch ([hooks.md](hooks.md#environment-variables)); `brain_index` also turns off the vault notes patterns.py names at an edit and brain-nudge.py's brain-search reminder | The user, in the plugin's configuration dialog or `/config` |
| Guard quiet file: `{"quiet": ["gh-pr-merge"]}` | `${CLAUDE_CONFIG_DIR:-~/.claude}/developer-os-guard.json`; never a project's | The `PreToolUse` guard, which skips a quieted rule and runs its later checks; `protected`, `rules`, `hooks` and `slow` cannot be quieted ([hooks.md](hooks.md#user-level-quiet-file---developer-os-guardjson)) | The user; editing it asks |
| `Brain vault: <absolute path>` | `~/.claude/CLAUDE.md` only, or `$CLAUDE_CONFIG_DIR/CLAUDE.md` when that directory is outside the current repository; a leading `~` works; a project's `CLAUDE.md`/`AGENTS.md` is never read for it (D5) | All brain skills, unless you or a calling skill name the path; the core rule that runs brain-search before large tasks; the notices, note-index, patterns, brain-nudge and guard hooks | brain-setup, after approval |
| Vault in `permissions.additionalDirectories` | `~/.claude/settings.json` | Claude Code, so the vault can be read from any project | brain-setup, after approval |
| `"autoMemoryEnabled": false` (recommended, D24) | `~/.claude/settings.json`; `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1` in the environment wins over it | Claude Code: no auto-memory files are created or loaded; existing ones stay on disk | brain-setup, after a separate yes; brain-import-memory, as one of its numbered items; the `/memory` toggle writes the same key |
| Auto-memory folder | `~/.claude/projects/<project>/memory/`, or `autoMemoryDirectory` | brain-import-memory, which never edits or deletes it | Claude Code, while auto memory is on |
| `"outputStyle": "developer-os:<name>"` | Claude Code settings | Claude Code; a bare name silently falls back to the default style | The user |
| Rule overrides | `~/.claude/CLAUDE.md` | The model, alongside the core rules | The user |
| `DEVELOPER_OS_BRAIN_INDEX` | Shell environment | The `SessionStart` note-index hook, `patterns.py` and `brain-nudge.py`; `off` disables the list of the project's vault notes, the vault notes named at an edit and the brain-search reminder before an Agent or Workflow call ([hooks.md](hooks.md#sessionstart-on-startup-clear-and-compact---brain-indexpy)) | The user |
| `DEVELOPER_OS_CAPTURE_NUDGE`, `DEVELOPER_OS_CAPTURE_NUDGE_MIN` | Shell environment | The `Stop` hook ([hooks.md](hooks.md#environment-variables)) | The user |
| `DEVELOPER_OS_DELEGATE_RULES` | Shell environment | The `SubagentStart` hook; `off` disables the delegate rules for subagents ([hooks.md](hooks.md#subagentstart---subagent-rulespy)) | The user |
| `DEVELOPER_OS_GUARD_LOG` | Shell environment | The `PreToolUse` guard; `off` disables the ask log, a local record of which rule asked, without the command, and the crash log of every hook ([hooks.md](hooks.md#ask-log---asksjsonl)) | The user |
| `DEVELOPER_OS_HOOK_TRACE` | Shell environment | Every hook, through `_devos.crashed()`, and the `PreToolUse` guard; `1` prints a crash's traceback to stderr ([hooks.md](hooks.md#environment-variables)) | The user, or a hook test |
| `DEVELOPER_OS_PARALLEL_RULES` | Shell environment | The `SessionStart` parallel-rules hook; `off` disables the parallel-agent rules ([hooks.md](hooks.md#sessionstart---parallel-rules)) | The user |
| `DEVELOPER_OS_NOTICES` | Shell environment | The `SessionStart` notices hook; `off` disables the version and upkeep notices ([hooks.md](hooks.md#sessionstart-on-startup---noticespy)) | The user |
| `DEVELOPER_OS_PATTERNS` | Shell environment | The `PostToolUse` patterns hook; `off` disables the risky-construct note; the only switch of this hook, with no plugin option, unlike the other hooks ([hooks.md](hooks.md#environment-variables)) | The user |
| `DEVELOPER_OS_REPEAT_FAILURE` | Shell environment | The `PostToolUseFailure` hook; `off` disables the repeated-failure reminder ([hooks.md](hooks.md#environment-variables)) | The user |

brain-setup, brain-import-memory and the brain skills' vault lookup resolve the config directory
as `${CLAUDE_CONFIG_DIR:-$HOME/.claude}`, and ignore a `CLAUDE_CONFIG_DIR` inside the current repository, which a
project's settings can set (D5); brain-setup edits files in place, so symlinked config files stay symlinks.

## Project level

| Setting | Where | Read by | Default without it |
|---|---|---|---|
| `Backlog: <todo path>, <done path>` | Project `AGENTS.md` or `CLAUDE.md` | audit-to-backlog, implement-backlog, plan-status, project-baseline, project-init, docs-sync, spec, session-retro, bug-triage, incident-postmortem, the `SessionStart` hook (skips them as plans), the guard, `patterns.py` | `TODO.md`, `TODO-done.md`; audit-to-backlog and project-baseline ask before creating them and write the line, and bug-triage and incident-postmortem do as audit-to-backlog does |
| Planning location | Project `AGENTS.md` or `CLAUDE.md` | Core rules, plan-status, spec, session-retro, parallel-lanes | `docs/plans/<YYYY-MM-DD-task>.md`, git-ignored |
| Specification location | Project `AGENTS.md` or `CLAUDE.md` | spec | spec proposes `docs/specs/` and asks |
| Fast check and full suite commands | Project `AGENTS.md` or `CLAUDE.md` | Core rules, pr-cycle, fix-pr, implement-backlog, deploy-checklist, parallel-lanes | Derived from the package manifest, README, CONTRIBUTING or Makefile; otherwise the agent asks before committing |
| `Vault project slug:` | `_Context.md` | brain-search, brain-capture, brain-project-refresh and brain-import-memory, which read `_Context.md` at the repository root when the line is not in context; the note-index hook on startup, `/clear` and compaction; `patterns.py`, for the vault notes it names at an edit; docs-sync, which scaffolds the line in `_Context.md`; brain-setup, which proposes it and writes it after a yes | Empty `project:`; brain-project-refresh asks for the slug once, brain-import-memory proposes notes with an empty `project:` and asks |
| Docs root | `AGENTS.md` | docs-sync | `docs/` |
| Task state | `docs/plans/.devos-state.md` (fixed, even when the planning location is overridden) | The `SessionStart` hook after compaction, resume and fork | One `## <skill>` section each, written by implement-backlog, pr-cycle, audit-to-backlog and parallel-lanes; a skill rewrites or deletes only its section, and deletes the file only when no section is left; none |
| `TODO.md` item format | The backlog todo file | audit-to-backlog, project-baseline, implement-backlog, plan-status, spec (`FEAT-` items), project-init (`CONV-` items), session-retro (open items of a finished plan), bug-triage (`BUG-` items), incident-postmortem (`INC-` items) | `plugin/project-template/TODO.md` shows it |
| Guard rules: `{"ask": [{"command": ["make", "deploy"]}, {"path": "infra/prod/**"}]}` | `.claude/developer-os-guard.json` at the repository root; at most 50 entries and 16 KiB, literal command words and path globs only | The `PreToolUse` guard, which asks with one fixed reason before a matching Bash command or a matching Edit, Write, MultiEdit or NotebookEdit path. The file can only add questions; a malformed one adds none, and editing it asks ([hooks.md](hooks.md#project-rules---claudedeveloper-os-guardjson)) | No extra rule: the built-in categories alone |
| `DESIGN.md` | Repository root, for projects with a UI | Agents doing UI work (the template `AGENTS.md` line), project-baseline (beside a generated theme, also a decision record naming the token source of truth), docs-sync, code-review (a line the diff makes false) | project-baseline proposes it as a backlog item |

## Vault

| Item | Meaning |
|---|---|
| `_inbox/` | The only folder agents create notes in |
| `expires:` on an inbox note | brain-capture sets it to `created` plus 30 days. Once today is past it (or past `created` plus 30 days when the key is missing or not a real date), the `status: inbox` note is expired: brain-search and the note-index hook skip it, brain-garden reports it, brain-review lists it under `Expired` and archives it only on your yes, and the notices hook counts notes that expire within 7 days. Nothing is deleted; promotion removes the key, and an `active` note never expires. The 30 days are fixed, not a setting |
| `_archive/` | Retired notes, `status: archived` |
| `_views/*.base` | Obsidian Bases views: Inbox, Stale (active, `updated` older than 180 days), By project |
| `_reports/garden-log.md` | One line per brain-garden run, appended with consent; the notices hook reads its last line |
| `templates/note.md` | The note template (`status: active` for notes the user writes) |
| `.obsidian/types.json` | Property types: `created`, `updated` as date, `tags` as tags, `sources` as multitext |

Note frontmatter, folders and the four body headings: [workflow.md, Vault layout](../workflow.md#vault-layout).

## Related

- [hooks.md](hooks.md): each hook's input, output and environment variables.
- [agents.md](agents.md#model-overrides): how `reviewer_model` and `verifier_model` reach the agents.
- [rules.md](rules.md): the rule files the hook switches turn off.
- [templates.md](templates.md): the project and vault templates these settings refer to.
