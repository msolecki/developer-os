---
name: setup-check
description: Use when the user asks to check the setup ("why do the hooks not run"); checks python3, rg, jq, gh login, git, the vault path, core rules and Claude Code, with a fix per gap. Read-only.
license: MIT
compatibility: "Claude Code"
allowed-tools: Bash(python3 -I "${CLAUDE_SKILL_DIR}/check.py" *)
---

# Setup check

Read-only. This skill runs one script that reads versions, two user-level files and the hook error log, then reports. It installs nothing, edits no setting and writes no file. The one outside call is `gh auth status`, which asks GitHub whether the stored login still works.

## 1. Run the check

```bash
python3 -I "${CLAUDE_SKILL_DIR}/check.py" --data "${CLAUDE_PLUGIN_DATA}"
```

If the script path still reads as a literal `${...}`, the script is `check.py` in this skill's base directory; use that absolute path. `--data` names the plugin data directory the hooks log their crashes to; when it is empty, the script falls back to `CLAUDE_PLUGIN_DATA`, then to `${TMPDIR:-/tmp}/developer-os-<uid>`, as the hooks do. If `python3` itself is not found or does not run (on macOS, `/usr/bin/python3` without the Command Line Tools is a stub that asks to install them), that is the answer: report the `python3` fix below and stop.

The script prints one line per check, `<status> <name>: <detail>`, with the status `ok`, `missing` or `warn`, and always exits 0. It reads the vault path from the user level only (the `brain_vault` option in the user-level `settings.json`, else the `Brain vault:` line in the user-level `CLAUDE.md`), never from a project file.

## 2. Report

Show every line as printed, then one fix per line that is not `ok`. Name the install command for the user's platform (Homebrew on macOS, the distribution's package manager on Linux and WSL) as text for the user to run; do not run it.

| Line | What breaks | Fix |
|---|---|---|
| `platform` warn | Native Windows is not supported: the hooks need a POSIX shell and a user id, and the guard does not see the PowerShell tool. | Run Claude Code inside WSL. |
| `python3` missing or older than 3.8 | Every hook except the core rules: parallel rules, state card, notices, note index, brain-search reminder, subagent rules, guard, patterns, repeat-failure and wrap-up nudge. Their command cannot start, so no plugin code runs; Claude Code shows at most a hook error, and the core-rules hook adds one line saying python3 is missing. This is the usual answer to "why do the hooks not run". | Install Python 3.8 or later so that `python3` is on `PATH` (on macOS, Homebrew or the Command Line Tools), then restart Claude Code. |
| `rg` missing | The skills that search with ripgrep: project-baseline, project-init, docs-sync, bug-triage, fix-pr and the brain skills. | Install ripgrep. |
| `jq` missing | brain-setup and brain-import-memory, which edit `settings.json` through `jq` (brain-setup also merges `types.json`), and session-retro's feedback step, which reads the repository from `plugin.json` with it. | Install jq. |
| `gh` missing | The pull-request skills (pr-cycle, fix-pr) and the open-PR check in session-retro. | Install the GitHub CLI. |
| `gh` older than 2.50 | merge-when-green, which reads `gh pr checks --json`. | Upgrade the GitHub CLI. |
| `gh auth` warn | The same skills: `gh` is there but has no working login. | The user runs `gh auth login` in their own terminal. |
| `git` older than 2.38 | A conflict preview with `git merge-tree --write-tree`, which older git lacks. | Upgrade git. |
| `vault` warn, not configured | The brain skills and the upkeep notices have no vault. | Type `/developer-os:brain-setup`. Optional: the rest of the plugin works without a vault. |
| `vault` missing | The configured path is not a readable directory (moved, unmounted or mistyped). | Correct the path with `/developer-os:brain-setup`, or mount or restore the directory. |
| `autoMemoryEnabled` warn | Claude Code's auto memory keeps a second, unreviewed store beside the vault. Advised only once the configured vault holds a promoted note (an active note outside `_inbox/` that the vault template did not ship, D24 amended 2026-12-09): without a vault the line is `ok` (not checked), since the vault is optional, and with a vault that holds none it is `ok` (advice held back). | `/developer-os:brain-setup` offers `"autoMemoryEnabled": false` in the user-level `settings.json`; with existing memory files, `/developer-os:brain-import-memory` first. A recommendation, not an error. |
| `claude` missing | The `claude` command is not on `PATH`, so parallel-lanes cannot start a lane. | Add the Claude Code CLI to `PATH`. |
| `claude` older than 2.1.353 | Nothing at once: CI tests developer-os on Claude Code 2.1.353, so an older release may lack a hook field, a skill field or a `claude plugin` check the plugin relies on. | Update Claude Code. |
| `hook errors` warn | A hook crashed in the last 7 days and failed open, so it skipped its work for that call; the line gives the count per hook with the error class and `file:line`. | Rerun the action with `DEVELOPER_OS_HOOK_TRACE=1` set to see the traceback, and report it with the line. |

Then check one thing no script can see, your own context: the core rules load as SessionStart hook output whose first line is `# developer-os core rules`. Say whether that heading is in this session's context (answer from what you were given, not from this file). Without it, no rule of the plugin applies in this session: the plugin is not enabled, hooks are off (`disableAllHooks` in a settings file, or a managed policy), or the session started before the plugin was installed; the fix is `/plugin` to enable it, `/hooks` to see what is registered, and a new session.

If every line is `ok` and the user asked why a hook does not run, say what the script cannot see: whether the plugin is enabled (`/plugin`), which hooks are registered (`/hooks`), that a `DEVELOPER_OS_<HOOK>=off` variable turns one hook off, and that with a pyenv or asdf `python3` shim a `.python-version` or `.tool-versions` file naming a version that is not installed stops every Python hook in its directory and below, so `python3 --version` belongs in the directory where they stopped.

Then give the one step no script can check, since it comes before a session starts: before the first Claude Code session in an external (client or OSS) repository, read its `.claude/settings.json`, `.claude/hooks/` and `.mcp.json` (and `.git/config`, `.git/info/attributes` and `.git/hooks/` when it came with its `.git` directory, as in an archive: they can name programs git runs; delete a `docs/plans/` there that is not the user's work, since no check can tell its files from the user's own) and start that session in plan mode, because its hooks run at session start, before any rule applies; copy none of its configuration into `~/.claude` unread (developer-os's `SECURITY.md`).

End with the count of `missing` and `warn` lines and "Nothing was changed."

## Stop point

After the report. Every fix is the user's to run or to ask for; do not start brain-setup or an install on your own.

## Never

- Never install, upgrade or configure anything, and never write a file or a setting.
- Never read the vault path from a project `CLAUDE.md`, a project `settings.json` or an environment variable.
- Never print file contents from the vault or from `settings.json`; the script's lines are the whole output.
