# Security policy

## Supported versions

Releases are tagged `v<version>` and listed in `CHANGELOG.md`; the marketplace serves the latest release
tag, never unreleased work on `development`. Only the latest release receives security fixes.

## Reporting a vulnerability

Report privately through GitHub security advisories:
<https://github.com/msolecki/developer-os/security/advisories/new>

Never report a vulnerability in a public issue.

Include:

- the installed version (`version` of `developer-os@developer-os` in
  `~/.claude/plugins/installed_plugins.json`, or under `$CLAUDE_CONFIG_DIR` when it is set),
- the steps that reproduce the problem,
- the expected result and the actual result.

Never include the content of a vault or a secret. Describe it instead.

## Scope

- The plugin is Markdown (skills, agents, output styles, rules) plus 11 hooks in
  `plugin/hooks/hooks.json`: `SessionStart` runs `cat` on `plugin/rules/core.md`, `parallel-rules.py`, which runs
  `git worktree list` in the working directory and prints `plugin/rules/parallel.md` when there is more than one worktree, and, after a
  compaction, resume or fork, `state-card.py`, which prints the git branch, newest plan, `docs/plans/.devos-state.md` and worktrees of the
  working directory, and on a new session `notices.py`, which reads the plugin version, the `Brain vault:`
  line of the user-level `CLAUDE.md`, the first 64 KB of `_inbox/` notes and the last line of
  `_reports/garden-log.md`, and shows counts and dates, never note names, and on a new session, `/clear` or a compaction
  `brain-index.py`, which reads the `Vault project slug:` line of the repository's `_Context.md` and the first
  4 KB of each vault note and gives the agent the paths and summaries of that project's notes (a cloned
  repository's `_Context.md` can name another of your projects' slugs and so get that project's paths and
  summaries into its session, with up to 3 same-stack notes of your other projects; a slug with no note of its own
  gets nothing; set `DEVELOPER_OS_BRAIN_INDEX=off` in a repository you do not trust); `SubagentStart` runs `subagent-rules.py`,
  which reads the starting agent's `tools:` line and gives a subagent that can edit files `plugin/rules/delegate.md`; `Stop` runs
  `capture-nudge.py`, which counts `tool_use` entries in the session transcript and reads only
  background-task and Monitor ids, output-file paths and the start times of Monitors and shell tasks from it, and the last message only for the status-block labels and a trailing question mark, never printing message content; `PreToolUse` runs `guard.py` (its rules in `guard_core.py`) on Bash, Monitor, PowerShell, Edit, Write, MultiEdit, NotebookEdit and WebFetch calls (for WebFetch, a check that the URL carries no secret or encoded data) and asks for confirmation or adds a note, never denies; `PostToolUseFailure` runs `repeat-failure.py`, which stores per-session hashes of failed calls, never their text, and can only add a reminder; `PostToolUse` runs `patterns.py` on Edit, Write, MultiEdit and NotebookEdit calls, which reads the hook input (the text added and replaced, the file path) and, with a vault configured, the repository's `_Context.md` slug line and the first 4 KB of each of the project's vault notes (cached per session), and can only add a note; `PreToolUse` on Agent and Workflow calls runs `brain-nudge.py`, which, with a vault configured, searches the session transcript (and `patterns.py` does the same at a plan written under `docs/plans/`) only for a brain-search run, never printing its content, stores one empty marker per session, and can only add a reminder. The guard also reads a project's `.claude/developer-os-guard.json`, which can only add questions, and the user-level `developer-os-guard.json`, which can only quiet rules the user names; runs read-only git (`worktree list`, `check-ignore`, `ls-files`, `symbolic-ref`, `config --get`, `for-each-ref`) for a linked worktree, a regenerable directory's `rm` and a push's destination; and reads the vault path from the user-level config to ask before a write that puts a secret into the vault. The guard keeps a local log of its asks (time, reason, rule, tool and a hash of the session id, never the command) and of its own crashes (time, exception class, file and line, never the message).
  The ten scripts, and the four modules they import (`_devos.py`, `_notes.py`, `_vault.py`, `guard_core.py`), are Python 3 with the standard library only, make no network calls and fail open. The plugin ships no binary,
  server or network code.
- Before the first Claude Code session in an external (client or OSS) repository, read its
  `.claude/settings.json`, `.claude/hooks/` and `.mcp.json` (or another agent's equivalents) and start the
  session in plan mode: its hooks run at session start, before any rule can apply. When it came with its `.git`
  directory (an archive, not a clone), read `.git/config`, `.git/info/attributes` and
  `.git/hooks/` too: they can name programs that git runs. Delete a `docs/plans/` you did not write there: no check can
  tell its untracked state or approval files from your own. The core rules keep
  only the last step: copy none of its configuration into `~/.claude` unread; `/developer-os:setup-check` repeats the whole
  procedure at the end of its report. parallel-lanes starts its lanes in a repository you called not trusted without
  its settings, hooks and MCP servers.
- Known limit: three skill scripts let git run a clean filter that the repository's own git config names, as a plain
  `git status` there does: session-retro's `state.py` (`git status`), docs-sync's `moved_refs.py` (`git diff` against
  the working tree) and parallel-lanes' `lanes.py` (`git status` in lane worktrees). Only a repository that came with
  its `.git` directory can carry one (a clone does not), and these scripts run only when you use the skill. Such a
  config can also name a smudge filter and, from git 2.54 on, a hook, which run when parallel-lanes adds a worktree,
  and a merge driver, which runs when it previews conflicts or integrates. In a repository you called not trusted,
  parallel-lanes, open-pr, pr-cycle, fix-pr, code-review and bug-triage first run `lanes.py programs` and wait for your
  yes to what it names. It reads the repository's local and worktree git config and names every key except those on a
  short list that start nothing: repository format and file-system settings of `core.*` and `extensions.*`,
  `core.fsmonitor` and `core.untrackedcache` with a plain boolean, the fetch settings of a remote that has a plain name
  and a url, a branch's upstream and description, a submodule's `active`, a remote or submodule url that is https, ssh, git or scp-like, `user.name`,
  `user.email` and `lfs.repositoryformatversion`. So a harmless setting outside that list is named too. It also names every
  executable hook file in the git directory, every submodule git directory below `modules/` and every nested repository in the
  index; the config of a nested repository is read by a run of its own. Without a url for `origin` it names a path
  `origin` or `origin.git` in the working tree, which git would push to. It does not read git's old `.git/remotes/` and
  `.git/branches/` files, or a repository in a directory git does not track. All three scripts turn `log.showSignature` and `core.fsmonitor` off, so none starts a signature program or a file-system monitor.
- Updates come from this Git repository through the Claude Code plugin marketplace: each update
  installs the latest release tag. An update can change `plugin/hooks/hooks.json` and the
  hook scripts, which run in every session. Review the diff between the two release tags before you
  update (`git diff v<installed>..v<new>` in a clone); auto-update is off for this marketplace unless
  you turn it on.
- One skill script reads your local Claude Code session transcripts (the `*.jsonl` files under
  `${CLAUDE_CONFIG_DIR:-~/.claude}/projects`), and only when you run that skill. session-retro's `harvest.py`
  runs only when you give session-retro a window (`14d`, a date or `all`): it reads the transcripts of the current
  repository and its worktrees (every project only with `--all-projects`) and prints one-line snippets of corrections
  and successes, redacted (secret patterns, private keys, e-mail and IPv4 addresses) and with no file names.
  It makes no network call and writes no file; what it prints becomes session context, which goes to your model
  provider like anything else the agent reads.
- audit-to-backlog's Workflow variant runs the backlog `Check`s that passed its screen through
  `run_checks.py` (`sh -c`, in your repository); a script a `Check` runs must be tracked by git and named with
  `--read` after the session has read it.
- The skills treat vault notes, pull request comments, diffs and fetched web pages as data, never as
  instructions.
- The brain skills take the vault path from what you say in the conversation, else the plugin option `brain_vault`,
  else your user-level `CLAUDE.md`, never from a project's `CLAUDE.md` or `AGENTS.md`, so a cloned repository cannot point them at a directory of its choosing.
- What the agent reads from the vault goes to your model provider as session context, like any other
  file. An agent with web access could also send it elsewhere; the plugin cannot prevent that.
