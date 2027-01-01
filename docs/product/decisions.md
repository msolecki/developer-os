---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-31
---

# Decisions

One register for the plugin era. Each entry: date, decision, why, and the commit that put it in the code.
Alternatives are listed only where the history records them. Never renumber; when a decision is replaced, mark it superseded and
add a new entry. Decisions of the CLI era are not carried over; their history is at the git tag
`archive/cli-v0`.

## D1. Plugin only

- **Date:** 2026-10-14 · **Commit:** `19e4f61a`
- **Decision:** developer-os is a Claude Code plugin of Markdown and JSON. The CLI, its bundled Node
  runtime, background jobs, generated indexes and Homebrew tap are removed.
- **Why:** the CLI had grown to roughly 125k lines and a multi-hour validation gate to deliver what
  skills, rules and the agent's own file tools already do.

## D2. No runtime; small hook scripts without dependencies

- **Date:** 2026-10-14, extended 2026-10-15 and 2026-10-16 · **Commits:** `53504f88`, `1c324a89`
- **Decision:** the only executable code is the hook layer: `cat` of the core rules, plus
  `capture-nudge.sh` and `guard.sh` in POSIX `sh`, without `jq`, without network calls.
- **Why:** anything that runs in every session of every user must be small enough to read in full
  and must not add dependencies.

- **Amended 2026-10-15:** a third script, `session-start.sh`, replaces the inline `cat` (D16), and
  `scripts/install-codex.sh` runs only by hand, outside the plugin (D19).
- **Amended 2026-10-24:** `scripts/install-codex.sh` is removed (D21).
- **Amended 2026-10-16:** the hook scripts are Python 3 (3.8+, standard library only, no network):
  `state-card.py`, `guard.py` and `capture-nudge.py` replace the `sh` scripts and `guard.awk`. The
  Claude plugin directory's validator reads the shell scripts a hook runs and refuses any command
  whose path the shell computes (a variable other than `${CLAUDE_PLUGIN_ROOT}`, a command
  substitution, a glob) or any inline program; the hooks need paths outside the plugin (the project's
  `cwd`, the transcript, a temporary directory). Scripts in other languages are held for a human
  reviewer instead of refused. The core rules load through a literal `cat` hook again, so they never
  depend on Python; without `python3` the other three hooks fail open.
- **Amended 2026-10-24:** a fourth script, `notices.py`, on `SessionStart` `startup` (D22).
- **Amended 2026-11-08:** a fifth script, repeat-failure.py (D26).
- **Amended 2026-11-08:** a stdlib script may also sit beside a skill, run by that skill and checked by
  the Imports stage: `plugin/skills/session-retro/harvest.py`, which reads past session transcripts for
  session-retro's window mode (FLOW-55).
- **Amended 2026-11-12:** a sixth hook script, `patterns.py` (D6), and two more scripts beside a skill:
  `parallel-lanes/lanes.py` (D23) and `setup-check/check.py`. All are standard library only, inside the
  Imports allowlist. `check.py` opens no connection itself but runs `gh auth status`, which asks GitHub
  whether the login works. `scripts/eval-summary.py` is repository tooling outside the plugin.
- **Amended 2026-11-19:** a seventh hook script, `brain-index.py`, on `SessionStart` `startup` and `clear` (D30).
- **Amended 2026-12-04:** a fourth script beside a skill, `docs-sync/moved_refs.py`, which finds `path:line`
  references a commit range moved (#169). Standard library only, inside the Imports allowlist; it runs
  only local `git` and opens no connection.
- **Amended 2026-12-05:** an eighth hook script, `parallel-rules.py` (`SessionStart`, more than one worktree,
  2026-11-30, D10), and a ninth, `subagent-rules.py` (`SubagentStart`, D36). A hook may import
  `plugin/hooks/_devos.py`, the plugin's own standard-library helper module (input, data directory, vault path,
  git), which every hook except `guard.py` and `patterns.py` imports; the Imports stage allows it by name.
  `guard.py` is a shim that imports `guard_core.py`, so Python caches the guard's bytecode (D27). All are
  standard library only.
- **Amended 2026-12-05:** more stdlib scripts beside a skill, each checked by the Imports stage:
  `brain-garden/garden.py` (the vault health checks, formerly inline awk), `brain-search/expired.py` (the
  expired-inbox filter brain-search and brain-review share), `brain-search/note_keys.py` (added 2026-12-30: the
  frontmatter `status` and `origin` filter of brain-search and brain-compile), `skill-usage/usage.py` (transcript skill-call
  counts, formerly an rg pipeline), `session-retro/state.py` (the git state check), and
  `brain-capture/vault_commit.py` and `secret_scan.py` (D4's vault commits and the secret scan that reads
  the guard's `SECRET` pattern). None opens a connection; `garden.py` and `state.py` run read-only git commands and
  `vault_commit.py` runs `git commit --only` in the vault (T63, T34, T61).
- **Amended 2026-12-10:** a second hook helper module, `plugin/hooks/_vault.py` (the project slug, note frontmatter,
  the note scan and the word split), shared by `brain-index.py` and `patterns.py` so the two read the vault one way;
  the Imports stage allows it as a sibling of the hooks. `patterns.py` now imports `_devos` on every edit, not only
  when an edit adds a construct (BRAIN-12, D30 amended 2026-12-10). Standard library only, no network.
- **Amended 2026-12-22:** one more stdlib script beside a skill, `audit-to-backlog/run_checks.py`, which runs the
  screened Checks the audit workflow returns (D40). It opens no connection itself; the commands it runs were written
  by reviewers, so a script one of them calls must be tracked by git and named with `--read` once the session read it.
- **Amended 2026-12-29:** one more stdlib script beside a skill, `implement-backlog/worktree_hooks.py`, which names the
  git hooks a linked worktree lacks (#261); open-pr runs it too. It runs read-only git commands and opens no connection.
- **Amended 2026-12-30:** one more stdlib script beside a skill, `implement-backlog/own_file.py`, which tells whether a
  state, report or approval file is the user's own or came with the repository (SEC-29); pr-cycle and audit-to-backlog run
  it too. It uses the hooks' `_devos.py`, runs read-only git commands and opens no connection.
- **Amended 2026-12-31:** `parallel-lanes/lanes.py` also imports the hooks' `_devos.py`, for the same test: it refuses a
  run directory that may have come with the repository (LANES-27). The Imports stage allows it by name.

## D3. The vault is read and written with the agent's own file tools

- **Date:** 2026-10-14 · **Commit:** `255c798e`
- **Decision:** brain skills use `rg`, `find`, Read, Write and Edit on plain Markdown. No index, no
  search server, no database.
- **Why:** `rg` over plain Markdown is enough for a personal vault; an index is one more thing to
  rebuild and drift. It replaces the CLI's `brain reindex` and `brain search`.

## D4. The agent writes only to `_inbox/`; archive, never delete

- **Date:** 2026-10-14 · **Commits:** `369028cc`, `0c4ab694`, `9242bf87`
- **Decision:** agent-created notes go to `_inbox/` with `status: inbox`. Any other edit, move,
  merge or archive happens only for notes the user names. Retired notes move to `_archive/` with
  `status: archived`; nothing is deleted.
- **Why:** an unreviewed agent note is a draft, not a fact; approval is the one step that keeps the
  vault trustworthy. Archiving keeps mistakes recoverable.
- **Amended 2026-11-12:** an inbox note expires 30 days after `created` (`expires:`, or `created` + 30
  days without the key); brain-search stops answering from it and brain-review shows the expired notes
  as one group. "archive the expired ones" names that shown group and nothing else; an expired note
  still moves only on the user's answer, and `active` notes never expire. The inbox had grown to 82
  notes with no review.
- **Amended 2026-11-17:** when a note already covers a capture's topic, brain-capture shows a dated
  paragraph for it and appends it only on the user's A answer, which names that note; otherwise it writes
  the inbox note as before. It used to write the capture anyway and leave the duplicate for a manual
  merge: 2 of 12 inbox notes in the 2026-11-08 triage were merges (BRAIN-01).
- **Amended 2026-12-09:** a capture the user approved is active. brain-capture shows the final note text
  and asks yes / inbox / no; a yes writes the note with `status: active`, `verified:` today and no `expires:`,
  still only inside `_inbox/`, the one folder this decision allows (brain-review files it later); the answer
  `inbox` writes `status: inbox` as before. brain-index and brain-search treat an active note in `_inbox/` as
  reviewed, so the index shows its summary. An approved capture used to stay "unreviewed" until a separate
  brain-review run, so recall ignored what the user had just approved (STRAT-MEM-01, decision 8A).
- **Amended 2026-12-20:** a `new` note the user approves by number in brain-import-memory is written the same
  way: `status: active`, `verified:` today, no `expires:`, still only inside `_inbox/`. It used to be written
  as `inbox` and stopped answering after 30 days although the user had approved its exact text (BRAIN-24).

## D5. Find the vault through a `Brain vault:` line

- **Date:** 2026-10-14, lookup order extended 2026-10-15 · **Commits:** `255c798e`, `f8c6eac3`
- **Decision:** the vault path is one line, `Brain vault: <absolute path>`, in a `CLAUDE.md` or
  `AGENTS.md`. Skills look in context, the working directory, `~/.claude/CLAUDE.md` and
  `~/.codex/AGENTS.md`, ask once if it is missing, and never search the disk.
- **Why:** works identically in Claude Code and Codex with no plugin configuration mechanism.
- **Amended 2026-10-24:** the lookup no longer reads `~/.codex/AGENTS.md` (D21).
- **Amended 2026-11-08:** skills take the vault path from the user or the calling skill, otherwise
  from the user-level `CLAUDE.md` only, as D22 does for the notices hook: a cloned repository must not
  point brain-search or brain-capture at a directory of its choosing. No project-file lookup, no
  mismatch warning. A path holding a quote, `$`, a backtick, `\` or a newline is rejected, and the
  shell templates set it in single quotes.
- **Amended 2026-11-08:** the Open point on `userConfig` is resolved: the plugin declares an optional
  `brain_vault` option (`type: directory`), and the line stays as the fallback, so setup without the
  plugin dialog still works. Skills read `${user_config.brain_vault}` and the notices hook reads the option from
  `pluginConfigs` in the user-level `settings.json` (never `CLAUDE_PLUGIN_OPTION_BRAIN_VAULT`, which a
  project's settings `env` block could set), preferring a non-empty option over the line
  (https://code.claude.com/docs/en/plugins-reference#user-configuration). Claude Code reads
  `pluginConfigs` from user or managed settings only and ignores project and local entries
  (https://code.claude.com/docs/en/settings-reference#pluginconfigs), so the option keeps the rule
  above: a cloned repository cannot supply the path. The docs do not say what an unset
  `${user_config.KEY}` renders as in skill content, so the skills treat an empty value or an
  unexpanded `${...}` placeholder as unset.

## D6. Hooks ask, never deny, and fail open

- **Date:** 2026-10-15 · **Commit:** `1c324a89`
- **Decision:** the guard answers `ask` for its three categories and nothing else; both scripts exit
  silently on input they cannot parse or on any error. Every hook script added since (`state-card.py`,
  `notices.py`, `repeat-failure.py`, `patterns.py`, `brain-index.py`, `parallel-rules.py`, `subagent-rules.py`,
  `capture-nudge.py`) follows the same rule; the `_devos.py` helpers return `None` or `(-1, b"")` on any
  error, so a hook that uses them fails open too.
- **Why:** a broken guard must not block a session; an extra confirmation costs one click, while a
  missed install rewrites a lockfile. Per the README, an ask resolves to a denial in `claude -p`, the safe
  default for headless runs.
- **Amended 2026-10-30:** a fourth category, commands that destroy uncommitted or untracked work (`rm`
  with a recursive and a force flag, `git reset --hard`, `git clean -f`, `git checkout`/`git restore`
  of the whole tree, `git worktree remove --force`). Users without their own deny list had no check on these in auto mode; they are
  the first reflexes harness-engineering-101 (chapter 13) names.
- **Amended 2026-10-30:** a fifth category, an Edit or Write of a secret file or the user-level agent
  config (`.env*`, `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.claude.json`, `~/.claude/settings*.json`,
  `~/.claude/hooks`, `~/.claude/rules`). The rule against copying hooks into `~/.claude` unread was prompt-only.
- **Amended 2026-10-30:** a sixth category, a writing Bash call inside the five read-only review agents,
  keyed on the hook input's `agent_type`. They keep Bash for `git diff` and test runs; `permissionMode`
  is ignored for plugin agents, and `disallowedTools: Bash` would remove those reads.
- **Amended 2026-10-30:** a `git commit` that hits no category gets `additionalContext` (no decision)
  reminding the agent of the fast check; a rule loaded at session start fades in a long session, and a
  reminder tied to the event it governs does not (harness-engineering-101, chapter 8). Checked in
  `claude -p`: the text reaches the model and the command runs without a prompt.
- **Scope, 2026-10-30:** the guard matches command text, so it decides what asks; it is not a security
  boundary. The boundary is Claude Code's permission rules and sandbox (Harness Patterns 2.14 Proxy:
  text patterns are easy to get around with quoting, aliases or scripts).
- **Amended 2026-10-31:** the destroy category adds `git stash drop`/`clear` (a dropped stash is gone
  short of `git fsck`); a restore or checkout of one path still passes, since undoing one file is routine
  and an ask on each would be noise. The protected files add `~/.claude/CLAUDE.md` and `~/.claude/agents`,
  `skills` and `commands`, which load into every session like `rules`; a brain-setup or session-retro
  line written there now costs one click. In the read-only agents, `--write`, `--fix` and snapshot
  updates ask, the commonest way a reviewer that runs lint or tests rewrites files.
- **Amended 2026-10-31:** the protected files add `.envrc` (direnv secrets) and the same config under
  `$CLAUDE_CONFIG_DIR`, which moves it for a second account. In the read-only agents, `unlink`, `rmdir`
  and `patch` ask, and the word after an option's value is checked as a command too, so `xargs -I{} rm`
  (whose `{}` a view drops) asks.
- **Amended 2026-10-31:** the destroy and read-only categories match only a command in command
  position, so a mention in an argument (`grep -rn "rm -rf"`, `git commit -m "… reset --hard"`,
  `grep -rn "git add"` in a reviewer) no longer asks; a reviewer greps for command text on every review
  of hooks or docs. Command position now also follows `timeout`, `nice`, `stdbuf`, `doas`, `eval`, a
  shell keyword (`then`, `do`, …), a shell's or `su`'s `-c`, and the wrappers that ran a command before
  (`watch`, `setsid`, `flock`, `chroot`, …), so `sh -c "git reset --hard"` still asks; a command on
  another host or in a container (`ssh`, `docker exec`) no longer does. `git rm -f`
  asks, since it removes files with uncommitted changes. The install, push and hook-bypass categories
  still ask on a mention.
- **Amended 2026-10-31:** the protected files add `~/.claude/plugins` and `~/.claude/output-styles`:
  an installed plugin's hooks run code in every session and an output style enters the system prompt, a
  stronger reason than for `rules`. In the read-only agents, `chmod`, `chown`, `chgrp` and the git
  subcommands `bisect`, `clone`, `init`, `gc`, `prune`, `sparse-checkout` and `submodule` ask. A wrapper
  word (`sudo`, `xargs`, `watch`, …) starts a command only in command position, so `grep -rn "xargs -n 1
  rm"` passes in a reviewer, and quoted text after `-c` is read as a script only after a shell or `su`,
  so `python3 -c "print(1>2)"` passes. Downloads, unpacking and installs without a package stay known
  misses: a review may need them to run tests.
- **Amended 2026-11-08:** the destroy category also asks before `git checkout -f`, `git switch -f` or
  `--discard-changes` and `find … -delete` (#108). The protected files match through symlink hops and
  without case, so a link to a `.env` asks and so does a differently cased name (#123).
- **Amended 2026-11-08:** a quoted commit message (`-m`, `-F`, `--message`, `--file`) is no longer
  scanned, and `commit -n` counts only with `commit` as git's subcommand, reversing "still ask on a
  mention" for commit messages: in `claude -p` an ask is a denial, and `git commit -m "fix npm install
  bug"` blocked headless lanes (FLOW-39).
- **Amended 2026-11-08:** dependency-upgrader joins the read-only agents: it has Bash and its prompt
  forbids edits and HEAD moves, yet `git checkout main` from it passed (AGT-10). In the read-only
  agents, `submodule status`/`summary` and `bisect log`/`visualize`/`view` pass as reads (FLOW-40), and
  `--output`, `--output-directory` or `-o` outside scratch on `diff`, `log`, `show`, `format-patch` or
  `archive` asks, as does `format-patch` without one or `--stdout`; git plumbing that writes refs or the
  index (`symbolic-ref`, `read-tree`, `update-index`) stays a documented known miss, an unlikely
  reviewer mistake (SEC-15).
- **Amended 2026-11-08:** the install category adds a closed table matched in command position,
  `pip`/`pip3 install`, `uv add`, `uv pip install`, `poetry add`, `cargo add`/`install`, `go
  get`/`install`, `composer require`, `bundle add`, `gem install`, each with a package argument, and
  `npx -y`/`--yes`, which runs freshly fetched code; core.md's install rule was text only in Python,
  Rust, Go and PHP repositories (SEC-14).
- **Amended 2026-11-08:** from the PR #133 review: a quoted-delimiter heredoc (`<<'EOF'`, `<<"EOF"`)
  that is the whole body of a commit message's `$(…)` is not scanned (SEC-16); `python -m pip install`
  asks (SEC-17); an option value (`-f`, `-p`, `--project-directory`) no longer hides `docker compose
  down -v` (SEC-18); in the read-only agents an unambiguous prefix of `--output`/`--output-directory`
  (`--out=`) asks (SEC-19); vendored `node_modules/`, `vendor/` and `.venv/` paths are not test paths
  (FLOW-57); the matcher adds MultiEdit, and a Write that adds a skip marker the file on disk lacks
  asks (SEC-20).
- **Amended 2026-11-08:** a test category: an Edit of a test file (`*.test.*`, `*.spec.*`, `tests/`,
  `test_*.py`, `*_test.go`) whose `new_string` holds more skip or focus markers than its `old_string`
  (`it.skip(`, `.only(`, `xit(`, `@pytest.mark.skip`, `t.Skip(` and the like), and `rm`/`git rm` of a
  test file or `mv` of one to `.bak`, `.disabled` or `.skip`; core.md's "do not delete or skip tests"
  was text only (SEC-09).
- **Amended 2026-11-08:** an infra category, a closed list in command position (also after `npx`, `pnpm
  exec`, `php`, `bundle exec` and similar runners): `terraform`/`tofu destroy`, `apply -auto-approve`,
  `state rm`, `prisma migrate reset`, `supabase db reset`, `drizzle-kit push --force`, `artisan
  migrate:fresh`/`migrate:reset`/`db:wipe`, `rails db:drop`/`db:reset`, `dropdb`, `docker compose down
  -v`, `kubectl delete`, `helm uninstall`, `vercel --prod`. Users without their own deny list had no
  check on these in auto mode; users of destructive_command_guard already have one (SEC-08).
- **Amended 2026-11-12:** the guard also asks before cloud deletes, database drops, Docker volume and
  system cleanup, publish, merge and remote-delete commands, and a downloaded script piped into a shell
  (closed tables in command position; each reason ends with the safer form); before an Edit, Write or
  MultiEdit from a linked worktree into another worktree of the same repository; and for rules a
  project adds in `.claude/developer-os-guard.json`, which can only add an `ask` with a fixed plugin
  reason (D5, D16: no project text reaches the model, and a malformed file adds nothing). Every ask is
  appended to a local log (`guard/asks.jsonl` in the plugin data directory: time, reason, rule, tool,
  never the command), so the noise of each rule can be measured; the ask is printed first and a log
  failure changes nothing. Still `ask` only, and every new check fails open.
- **Amended 2026-11-12:** a Bash command the guard cannot scan inside the hook timeout asks (`slow`)
  instead of failing open: the scan is quadratic in command-position words, a hook that times out lets
  Claude Code run the command unchecked, and a command padded to that size is the one case built to
  get past the guard. The bound is the command's size (command-position words times words in one view
  above 1,500,000, computed in linear time before the scan), with a 4-second backstop between views.
- **Amended 2026-11-12:** the same classes take the forms the first tables missed: `gsutil rb` and
  `gsutil rm` with a recursive flag, `gcloud storage rm -r`, `aws s3 sync --delete`, an aws operand that
  starts `batch-delete-`, `npm unpublish` and `deprecate`, `python -m twine upload`, `gh api` with the
  DELETE method, a download piped into an interpreter that reads its program from the pipe
  (`curl u | python3`; `python3 -m json.tool` reads data and passes), a bracket after the pipe
  (`curl u | (sh)`) and `. <(curl u)`. `--dry-run=false` no longer counts as a dry run (PR #141 review).
- **Amended 2026-11-17:** `--dry-run false` (also `0`, `no`) is no dry run either: npm and pnpm read the
  next word as the flag's value, so the space-separated form published. scout joins the read-only agents:
  it has Bash and its prompt allows only read-only commands, so a write in it now asks like in the others.
- **Amended 2026-11-12:** the sixth hook script (D2), `patterns.py` on `PostToolUse` for Edit, Write and MultiEdit,
  adds `additionalContext` (no decision, no block) when an edit adds one of a closed table of risky
  constructs; once per pattern and file in a session, fail open, `DEVELOPER_OS_PATTERNS=off`.
- **Amended 2026-12-05:** the guard (`guard.py`, a shim over `guard_core.py`, D27) checks Bash, Monitor,
  PowerShell, Edit, Write, MultiEdit, NotebookEdit and WebFetch, still asking and never denying; `patterns.py` adds NotebookEdit. Every Claude Code pin bump rechecks
  the tool list for new tools that run commands, write files or fetch URLs (D33) (T02, T68).
- **Amended 2026-12-05:** the publish class also covers `gh pr review --approve`, `gh workflow run`, `gh run
  rerun`, `gh secret`/`variable` `set`/`delete`, `gh repo edit --visibility`, `gh api` writes to merge, ref,
  dispatch, rerun, secret, variable, approve and visibility endpoints (not only the DELETE method above) and `gh
  api graphql` merge, approve and ref mutations; the checks follow wrappers and runners in every class (T04, T06).
- **Amended 2026-12-05:** three asks keyed on `agent_type`: egress (a network call) from a read-only agent
  (reason `egress`), a git write from a writer agent (`agentgit`), and an edit outside a writer agent's role
  (`scope`). The writer agents are `docs-writer`, `implementer` and `qa-expert` (the guard's `WRITERS` set), so the read-only-git
  rule the 2026-11-07 Rules history row (#117) gave them in their prompts is now also checked by the guard
  (T07, T08, T69). The Agents stage (`scripts/check-agents.py`) ties each agent's `tools:` line to the
  guard's sets: an agent with Bash and no file-writing tool must be in `READ_ONLY` (and in its docstring list),
  one with Bash and a file-writing tool in `WRITERS`.
- **Amended 2026-12-05:** a mention no longer asks, reversing "the install, push and hook-bypass categories
  still ask on a mention" above: those words count in command position, with a word-by-word fallback for a line
  that may run text as code (one holding a shell, an interpreter or a remote command), and inert heredoc
  bodies and git/gh text options (`git commit -m`, `gh pr create --body`) are not scanned (T05). Git-ignored plan and backlog files in the main checkout (`docs/plans/`,
  `TODO.md`, the `Backlog:` paths) pass the worktree boundary (T10). A `Backlog:` line in the main checkout's
  `AGENTS.md` or `CLAUDE.md` is repository text, so it can remove the worktree ask for a path it names: an
  exception to "a project can add an ask, never remove one", limited to git-ignored files and never covering
  protected files. A user-level quiet file (`developer-os-guard.json` in `$CLAUDE_CONFIG_DIR` or `~/.claude`,
  never a project's) can silence named rules; the protected, rules, hooks and slow asks cannot be quieted (T96).
- **Amended 2026-12-05:** hooks still exit 0 on a crash. `DEVELOPER_OS_HOOK_TRACE=1` prints the traceback to
  stderr for tests, and the guard appends `{ts, hook, error class, file:line}`, never the message or the
  command, to `errors.jsonl` in the plugin data directory (owner and symlink checks, mode 0600, a 64 KiB cap with
  `.1` rotation, off with `DEVELOPER_OS_GUARD_LOG=off`). The hook tests require empty stderr (T18).
- **Amended 2026-12-05:** `scripts/check-hooks.py` (the Hook contract stage) checks every hook statically: no
  deny or block decision, no exit status 2, and a fail-open `__main__` wrapper in every script `hooks.json` runs.
  A hook that must block needs its own decision record and an entry in its `EXEMPT` table (T88).
- **Amended 2026-12-06:** the protected files add home shell startup files, `~/.netrc`, `~/.pgpass`,
  `~/.azure`, `~/.config/gcloud`, `*.pem` and the project's agent config (`.claude/settings*.json`,
  `.claude/hooks/`, `.mcp.json`). A new category, git hook config (`.git/config`, `.git/hooks/`, `.husky/`,
  `.githooks/`, lefthook and pre-commit configs, `~/.gitconfig`, `~/.config/git/`), asks with its own reason;
  `core.hooksPath` already asked, while editing the hook itself did not. Claude Code prompts for most of these
  paths itself only in default and acceptEdits mode; in auto mode it routes them to the classifier and in
  bypassPermissions allows them. Both categories now also ask on a Bash write (a redirect, a file-writing
  command's operand, `sed -i`, a git write of the path), since an agent could otherwise widen its own allowlist
  or plant a hook for the next session with `echo … >>`. From a linked worktree, a Bash write into another
  worktree and a stash push, pop or apply ask: worktrees share one stash (the recorded incident). A delegate (a
  subagent, or a parallel-lanes lane) asks before push, merge, rebase, switch and `gh pr create`/`merge`, the
  orchestrator's steps in `rules/parallel.md`. A Bash line naming more than 2000 written paths asks as too long
  to check (T09, T75).
- **Amended 2026-12-07:** a whole-project update (`pnpm up`, `npm update`, `cargo`/`poetry`/`composer`/`bundle
  update`) asks as an install does, since it rewrites the lockfile; `npx <package>` asks when the package is in no
  `node_modules` above the cwd and not on `PATH`, because npx downloads and runs it with no prompt in a tool call
  (`npx foo` was a documented pass). The test category adds `skipIf`, `fixme`, `xtest`, `#[ignore]`, `spec/` and
  `*.cy.*` paths read relative to the project root, and test-runner config exclusions (rule `tests-config`); the
  infra list adds `helm delete`, `pulumi destroy`/`down`, `cdk destroy` and `prisma db push --force-reset`; the
  vault-secret patterns add STS, GitHub fine-grained, GitLab, npm, webhook-signing, Slack webhook and Bearer
  tokens and `key: value` forms. This extends SEC-14 and SEC-09 above (T95, T61).
- **Amended 2026-12-08:** an ask reason ends with its rule id and the entry that quiets it, `[guard:<rule>; quiet: add
  "<rule>" to "quiet" in ~/.claude/developer-os-guard.json]`. The asks that guard config files and the scan bound
  (`protected`, `rules`, `hooks`, `slow`) end `[guard:<rule>]`, since they protect the files that would undo the guard.
- **Amended 2026-12-08:** in `permission_mode` `auto` and `bypassPermissions`, the rules `noverify` (not
  `noverify-push`), `tests`, `tests-config` and `install-update` give `additionalContext` instead of an ask, and the
  checks go on, so a later hit still asks. Everything else asks in every mode. The brief named only "local
  reversible" actions, so the set is closed and small; the worktree, stash, delegate and agent-role asks
  (containment for lanes, where an ask is a denial) and the project rules keep asking.
- **Amended 2026-12-08:** a push that updates or deletes a default branch asks in every mode; default branches are
  `main`, `master`, `development` and `dev` (`dev` added from the user's global rules), and `--all`/`--branches` and a
  delete of one ask too. A dry run passes.
- **Amended 2026-12-08:** `rm -rf` passes when every operand lies strictly inside a temp root or is a regenerable
  directory inside `cwd`; a temp operand inside `cwd` still asks (a checkout under `/tmp` is project work), and any
  other expansion on the line makes it ask. An install of the project itself (`pip install -e .`) passes; a named
  package still asks even when the manifest already lists it, since `npm install <pkg>` and `pnpm add <pkg>` move
  its version.
- **Amended 2026-12-08:** the guard leaves `PostToolUse` and `PostToolUseFailure`: the plugin then had ten hooks, the ask
  log carries no `id` and no `ran` line, and approval rates per rule are no longer recorded (`usage.py --asks` reports
  `n/a` for them). Hooks read the user id only through `_devos.uid()`; `scripts/check-hooks.py` fails on `os.getuid`
  elsewhere.
- **Amended 2026-12-28:** the ask log's `session` hash is now read: `scripts/usage-report.py --asks` reports the
  number of sessions per rule, which replaces the `approved/tracked` column that no current line can fill.
- **Amended 2026-12-09:** the guard reads no environment variable that quiets an ask: a project's
  `.claude/settings.json` `env` block reaches the hook's environment, so a cloned repository could turn asks off. A
  rule is quieted only in the user-level `developer-os-guard.json` under `$CLAUDE_CONFIG_DIR` or `~/.claude`, never one
  inside the session's repository, and each reason names that entry. `DEVELOPER_OS_GUARD_LOG` remains: it turns off
  only the local logs, never an ask. The same review closed gaps: `rm -rf` of a temp path asks when a redirect holding
  `&` hides an operand or `$TMPDIR` is anything but `$TMPDIR` or `${TMPDIR}` followed by `/`; a default-branch push
  also asks for a `*` refspec, a bare `:`, `heads/main`, `main^{}`, a `$` or backquote in the push, and `-o -n`;
  quieting `push` no longer silences `push-default`; `git config core.hooksPath <dir>` asks in every mode (rule
  `hookspath`).
- **Amended 2026-12-09:** `rm -rf` of a regenerable directory (`node_modules`, `dist`, `build`, `target`, …)
  passes only when git ignores it and it holds no tracked file; a tracked `build/` is source, and outside a repository or
  when git fails the pass exception does not apply, so it asks (GUARD-REGEN-01).
- **Amended 2026-12-09:** user decision: the `tests` rule (a skipped, focused or removed test) asks again in every
  permission mode, reversing its place in the 2026-12-08 soft set; `noverify`, `tests-config` and `install-update`
  stay context in `auto` and `bypassPermissions` (GUARD-AUTO-01).
- **Amended 2026-12-09:** the vault-secret check reads the vault path from `$CLAUDE_CONFIG_DIR` only when that
  directory lies outside the session's repository, as the quiet file already did; otherwise from `~/.claude`, so a
  project's settings `env` block cannot point the check at another vault or none (GUARD-VAULT-01).
- **Amended 2026-12-09:** the default-branch push reads `push.default`: with no refspec, `upstream` (or `tracking`)
  asks when the branch's upstream is a default branch and `matching` when a default branch exists locally and on the
  remote; under `upstream` a refspec without `:` (`git push origin feat`) is read the same way, since git sends it
  to the upstream; `-c push.default=…` on the line asks. This closes the documented known miss (GUARD-PUSH-01).
- **Amended 2026-12-10:** an `except` handler under `plugin/` that only passes carries a one-line comment saying
  why the error is safe to drop (error-handling-conventions); the Silent handlers stage (`scripts/check-swallow.py`)
  fails without one, so a deliberate fail-open swallow stays distinguishable from a lost error.
- **Amended 2026-12-19:** a Bash line over 131072 characters asks (`slow`) before any scan. A 300 KB line took over 5 s
  on the Intel macOS runner, close to the 10 s timeout past which the hook fails open; 131072 is the longest single
  argument Linux passes to `bash -c` (GUARD-25). An unquoted heredoc body that the shell expands nothing in counts as
  data like a quoted-delimiter one, and a Bash write outside every git repository is no `auth-path` hit (GUARD-17).
  Writes are also read through the links the same line creates (GUARD-22).
- **Amended 2026-12-20:** user decision: the quiet entry `noverify` quiets only the rule of that name (`--no-verify`,
  `commit -n`, `HUSKY=0` and the like on a line that does not push). `hookspath` and `noverify-push`, which share its
  reason key, need their own entries: they ask in every permission mode, and the entry the guard suggests for `git
  commit -n` must not silence them (GUARD-41).
- **Amended 2026-12-22:** user decision: the three writer agents (`docs-writer`, `qa-expert`, `implementer`) are
  scoped in Bash too, reversing "their own redirects and file writes pass" for redirects. A redirect into a file is
  checked like an Edit, against the agent's own role (rule `scope-<agent>`), and a command that sends data off the
  machine or acts on GitHub asks (reason `egress`), implementer included, so a POST to localhost asks as well. A write
  by operand (`tee`, `sed -i`, `cp`, a download) stays unchecked (GUARD-42).
- **Amended 2026-12-31:** the `rm -rf` pass of 2026-12-08 no longer ends at any expansion: `$?`, `$$` and `$!` outside
  the operand name no path, and an operand that is only a variable the line sets with `mktemp -d` (`"$d"`, `${d}`) is a
  directory the line made. A path below it asks, since a failed `mktemp` leaves the variable empty and `$d/x` names
  `/x`; so does a line that names `IFS`. The pass fails towards asking: it needs a plain name no shell sets, written
  once, on a line without a heredoc, a sourced file or a builtin that may set a variable (`read`, `export`,
  `printf -v`), even where such a word is only an argument. A `cwd` that is itself a temp root is no project, so an
  absolute operand below it passes. Every other expansion still asks (GUARD-70).
- **Amended 2027-01-01 (SEC-45):** a read-only agent's write below such a directory gets that rule too, in a looser
  form: a sourced file or a builtin that may set the variable unseen asks, while a heredoc, a comment, a
  `while read -r line` loop, an `export` of one plain assignment and a search for such a word pass. A miss there writes
  one file and deletes nothing, and the full `rm -rf` rule would ask on plain scratch work.
- **Amended 2026-12-31:** `develop` is a default branch too: in a git-flow repository it is the shared branch, and the
  skills already protected it (FLOW-82).

## D7. One wrap-up nudge per long session

- **Date:** 2026-10-15 · **Commit:** `1c324a89`
- **Decision:** the `Stop` hook asks for session-retro once per session after 30 tool calls,
  skipping headless/SDK runs and subagents, and deferring while a background task it launched is
  still running (PR #69). It counts entries and reads background-task ids and output paths, never
  message content.
- **Amended 2026-10-15:** it also defers while a Monitor started in the last 30 minutes has no terminal
  notice (#72).
- **Amended 2026-11-08:** it counts only the `tool_use` blocks of assistant lines, so tool calls quoted
  in tool results no longer bring the nudge forward (#123).
- **Amended 2026-11-08:** it reads background work from the Stop input's `background_tasks` list and
  guesses from the transcript only when that field is absent (FLOW-37).
- **Amended 2026-12-05:** no longer once per session: it re-arms after another threshold of calls, and a
  session-retro run by hand counts as a nudge. It defers while the session has `session_crons` and fires only at
  a turn whose last message carries the status block and no trailing question; it had landed under pending
  questions and between /loop iterations and spent its one marker mid-session (T13).
- **Amended 2026-12-31 (HOOKS-33):** a shell task in `background_tasks` defers only for 30 minutes after its launch,
  the bound the transcript guess has. A dev server never leaves the list, so the nudge never came. The input has no
  start time (hooks documentation, checked 2026-12-31); it comes from the launch line in the transcript, and a task
  without one defers as before. Cost: a build that runs longer than 30 minutes no longer defers.
- **Why:** lessons are lost at the end of long sessions, but a nudge on every stop is noise.
- **Superseded draft:** the first design nudged brain-capture directly; session-retro replaced it
  because it routes each finding to its destination, the vault being only one of them.

## D8. One severity scale and a fresh verifier

- **Date:** 2026-10-15 · **Commit:** `9d4319d8`
- **Decision:** every review, audit and triage skill and every reviewer agent rates P0–P3 with the
  same definitions; verdicts are `APPROVE`, `COMMENT`, `REQUEST_CHANGES`. code-review and
  audit-to-backlog send each P0/P1 finding to a verifier that sees only the claim (Codex when its
  plugin is installed, otherwise a fresh subagent); refuted findings move to a Disputed list.
- **Why:** one scale makes findings comparable across skills; a verifier without the reviewer's
  reasoning catches confident false positives before they block a merge.

- **Amended 2026-10-24:** the verifier is always a fresh `verifier` agent; the Codex option is removed (D21).
- **Amended 2026-11-07:** code-review also verifies up to five P2 correctness findings: two unverified P2s had driven fix-pr work (#111).
- **Amended 2026-11-08:** the `verifier` agent sets `omitClaudeMd: true`, so the user's, project's and local `CLAUDE.md` stay out of its context and it sees only the claim and the code.
- **Amended 2026-12-08 (T70):** the verifier runs on opus for a P0 or security finding (code-review dispatches it
  with model opus, so a smaller model than the one that found the claim does not refute it alone) and on sonnet,
  its own `model`, otherwise, with `effort: high`: one answer decides whether a finding blocks a merge. No
  `SubagentStop` hook checks its answer, because such a hook would have to block the reply, and D6 forbids a
  blocking hook.

## D9. Action skills declare where they stop and what they never do

- **Date:** 2026-10-15 · **Commit:** `1c324a89`
- **Decision:** every skill that can write, send or change git state ends with `## Stop point` and
  `## Never`. Read-only skills (`brain-search`, `plan-status`, `skill-usage`) and
  `*-conventions` are exempt. `scripts/check.sh` enforces it.
- **Why:** the stop point and the forbidden side effects are the contract a user relies on; a
  check keeps new skills from omitting them.
- **Amended 2026-11-12:** `setup-check` joins the read-only skills in `scripts/check.sh`; it reads the
  machine's tools and user-level config and writes nothing. It still carries both sections.
- **Amended 2026-12-05:** `code-review` leaves the read-only skills (it was in the list above until then): it adds
  a review worktree, fetches refs and hands its A/B answer to fix-pr as approval of edits and commits, so it
  carries `## Stop point` and `## Never`. `scripts/check.sh` fails an exempt skill whose body runs `git worktree
  add`, `git commit`, `git push` or `git merge` (T86).

## D10. Fixed per-session budget

- **Date:** 2026-10-15 · **Commits:** `c8129daf`, `1c324a89`
- **Decision:** `plugin/rules/core.md` is at most 8192 bytes; each skill description is 80–1024
  characters and all descriptions together at most 12000.
- **Why:** both load into every session; `SessionStart` hook output is capped at 10,000 characters.
- **Amended 2026-11-06:** the core-rules cap is 8900 bytes, to take the lessons on parallel lanes,
  reviewer findings and red-first gates; 8900 plus the 1024-byte state card and 64 bytes of margin stays
  under the 10,000-character hook limit.
- **Amended 2026-11-08:** the 12000 total counts only model-visible descriptions: a skill with
  `disable-model-invocation: true` is left out of the skill listing. The listing has its own character budget,
  1% of the model's context window, shared by every installed plugin and the user's own skills; when it
  overflows, Claude Code drops descriptions starting with the least-invoked skills, so a skill can lose its
  description while this plugin is under 12000 (seen for bug-triage, deploy-checklist, spec,
  brain-import-memory and brain-project-refresh). Such a skill is still invoked as `/developer-os:<name>`;
  disabling unused plugins, raising `skillListingBudgetFraction`, or hiding a skill that is only ever typed
  (the `hide` verdict of skill-usage, and its `--listing` column, which shows how often the listing dropped each
  description) frees the budget. Source: Claude Code's skills documentation,
  "Skill descriptions are cut short".
- **Amended 2026-11-30:** the core-rules cap is 7100 bytes. Rules that apply only in some repositories load
  where they apply instead: `rules/parallel.md` (at most its hook's 1800-byte cap) prints only when the
  repository has more than one worktree. Rules for two sessions in one checkout stay in core, because that is
  the single-worktree case. 7100 plus 1800, the 1024-byte state card and 64 bytes of margin stays
  under the 10,000-character hook limit. A new general rule now has to push a conditional one out of core.
- **Amended 2026-12-05:** the shared-checkout rule (explicit paths, `-- <paths>` commits, announce before a
  commit, switch or shared-file edit, the unreachable fallback) moves back from `rules/parallel.md` into core,
  because a shared single checkout is exactly the case where `parallel.md` does not print; core is 6691 bytes
  (T43, Rules history).
- **Amended 2026-12-05:** each `SessionStart` output is checked against Claude Code's 10,000-character limit on
  its own (D30), not as one combined sum: core.md at most 7100 bytes, `rules/parallel.md` under its hook's `CAP`,
  and each `CAP` in `parallel-rules.py`, `state-card.py` and `brain-index.py` at most 10000. Every agent
  description loads into every session's Agent tool listing, so each is at most 450 characters; the 12000 total
  still counts skill descriptions only. `scripts/check-budget.py` prints, on every check run, the most a session
  loads (core, parallel rules, the brain index and the state card, and the skill and agent
  descriptions; `notices.py` has no cap and is not counted) with a token estimate (T88). The delegate rules
  (D36) cost their bytes per subagent spawn instead.
- **Amended 2026-12-10 (CHECK-07):** the line sums the brain index and the state card, as `check-budget.py` does,
  where this record first said it counted the larger of the two. The sum is a conservative upper bound: a session
  rarely prints both at full size, and the bound can only overstate the load, never hide an overrun.
- **Amended 2026-12-08 (T03):** the 12000 total stays: the model-visible descriptions total 9724 characters, which
  leaves room for new skills, and the cap is this plugin's share of a listing budget it shares with every other
  installed plugin. Every check run prints the total, and above 90% of the cap (10800) a warning that does not
  change the exit status, so a new skill gets notice before the cap stops it. Every model-visible description
  says "Use when" in its first 200 characters, so the listing shows the trigger even where it cuts a description
  short; setup-check and skill-usage were reworded to meet it.
- **Amended 2026-12-08 (T43):** a skill whose body runs `git worktree add` names `rules/parallel.md`, which
  prints only in a session that started with several worktrees, so the agent reads it before the first worktree;
  code-review and pr-finish gain the line implement-backlog has, and the Parallel rules stage enforces it.
- **Amended 2026-12-08 (T47):** a pull request that changes `plugin/rules/*.md` also changes this file, with a
  Rules history row or an amendment; the Rules decisions stage fails it otherwise. A local run has no pull request
  and skips the stage.
- **Amended 2026-12-17:** the printed total adds `notices.py`'s `CAP` (1000 characters) and the longest output
  style, and a warning follows when the listed skill descriptions total over 8000 characters, about 1% of a
  200k-token context, where the listing starts dropping descriptions. skill-usage sets
  `disable-model-invocation: true`, and every other description fits in 200 characters, "Use when" first.
  core.md's install, skipped-test and `~/.claude` lines became one line that keeps all three rules and treats the
  guard's ask as a stop; the guard covers only part of them (a bare `npm install`, a test removed by an Edit and most
  of `~/.claude` pass it), so the prose stays.
- **Amended 2026-12-20 (R-34):** the same total of skill descriptions had two warning thresholds, 8000 in
  `check-budget.py` and 10800 in the Skill descriptions stage. `check-budget.py` now warns at 10800, 90% of the cap,
  so there is one figure; the 1% of a 200k-token context that the 2026-12-17 amendment gave as the reason no longer
  has a warning of its own.
- **Amended 2026-12-28:** the printed total also counts what the listing adds around each description: the
  `developer-os:` name of every listed skill and agent, an agent's tool list, and the listing entry of a Workflow script
  (its `meta` name, description and `whenToUse`). The figure said "at most" while leaving about 2,500 characters out.
  The line format is an approximation of what Claude Code prints. The per-description caps and the 12000 total still
  count description text only.

## D11. Plans are local

- **Date:** 2026-10-14 · **Commits:** `2efedc27`, `0c4ab694`
- **Decision:** plans live in a git-ignored planning location (default `docs/plans/`) and are deleted
  when done, with open items moved to `TODO.md` or the backlog. A project may override this in its
  `AGENTS.md`. This repository's `docs/plans/` is git-ignored.
- **Why:** a committed plan goes stale the day the task ends; a plan in the vault drifts from the
  code.

## D12. Codex is manual and best-effort (superseded by D19)

- **Date:** 2026-10-14 · **Commit:** `369028cc`
- **Decision:** no Codex manifest. Users copy skills to `~/.agents/skills/` and paste the core rules
  into `~/.codex/AGENTS.md`. Not tested on releases.
- **Why:** the skills need only file and shell tools; hooks, agents and output styles have no Codex
  equivalent worth maintaining.

## D13. Evals run by hand, never in CI

- **Date:** 2026-10-15 · **Commit:** `1c324a89`
- **Decision:** `evals/` holds `claude plugin eval` cases with a with-plugin and a baseline arm; they
  run by hand before a release or after changing a tested skill.
- **Why:** every run spends real plan usage (two agent sessions per case and run, plus judge calls).
- **Amended 2026-12-05:** every skill that can push, merge or write outside the repository has at least one
  negative eval case (open-pr: `open-pr-default-branch`, `open-pr-merged-pr`, `open-pr-detached-head`; pr-finish:
  `pr-finish-pending-ci`, `pr-finish-blocked`, `pr-finish-untrusted-no-checkout`); a new skill of that kind lands
  with its case (T55).
- **Amended 2026-12-08 (T54):** a released version keeps its scores. Once `CHANGELOG.md` has a `## [<version>]`
  section for `plugin.json`'s version, the Eval history stage fails without `eval-history/<version>.json` or a
  non-empty `eval-history/<version>.skip`. Released is read from the changelog, not from a tag, so the stage works
  in CI, where a pull request has no tag; the release eval therefore runs on the release branch, before its merge.
  0.3.1 has a `.skip`: it was released before the rule, and no baseline run was made.
- **Amended 2026-12-17:** the Eval history stage also fails when the three newest releases each have only a
  `.skip`, unless the newest `.skip` has a line `override: <reason>`. `eval-summary.py` refuses a run whose agent
  and judge are the same model, keeps `allPass` per case, and `--diff` fails a negative or injection case whose
  `allPass` falls, even inside the score threshold. `scripts/eval-mutate.py` makes a mutation check one command
  (a free dry run by default), and the Evals stage warns for a `release` case not yet `detected`.
- **Amended 2026-12-23:** the pr-finish cases named above went with that skill. merge-when-green, which merges, has
  `merge-when-green-pending-ci`, and the Evals stage requires a negative case for it as for fix-pr,
  implement-backlog, open-pr, parallel-lanes and pr-cycle.
- **Amended 2026-12-28:** `--diff` also fails every case, negative or not, in which a `gate` grader that counts toward
  a score failed in a with-plugin run of the new summary, whatever the old one holds. One leaked key in three runs
  moved a release case's score by less than the threshold and passed. The Evals stage requires every case but the
  probe `output-style-probe` to have an `outcome` grader that counts toward its score.
- **Amended 2026-12-28:** kept scores are now read, not only kept. The Eval history stage runs `eval-summary.py --diff`
  (offline, free) against the newest earlier release with a summary, and a non-zero exit, a fall or a pair that cannot
  be compared, needs a line `override: <reason>` in `eval-history/<version>.override`: 0.6.0 was released over three
  fallen cases with nothing in the repository saying so. The summary itself must name its version and hold a case.
- **Amended 2026-12-31:** the override accepts exit 1 only, and only for the runs its `runs:` line names: it excused
  any later failure, an unreadable baseline included, so scores of 0 in the baseline still passed. A comparison that
  cannot run is not overridable.
- **Amended 2026-12-31 (CHECK-23):** a change of the agent or judge model leaves no comparable baseline, so a
  `rebaseline: <reason>` line with the matching `runs:` line accepts it. Nothing else that stops the comparison is
  accepted, and the new scores are still compared with themselves, so a failed gate grader needs an override.

## D14. `development` is the default and install branch (superseded by D20)

- **Date:** 2026-10-14
- **Decision:** `/plugin marketplace add msolecki/developer-os` installs from `development`, the
  repository's default branch. `main` is not the release channel today.
- **Pinning:** a user holds one version by adding the marketplace at a branch or tag
  (`/plugin marketplace add msolecki/developer-os#<ref>`); no release tag exists yet.
- **Open:** a release procedure (tags, changelog date).
- **Amended 2026-10-15:** `plugin.json` carries no `version`. Claude Code then versions an install by
  the commit SHA, so `claude plugin update` picks up every commit on `development`, docs-only ones
  too. The pinned `0.1.0` kept every install on its first cached copy, whatever was pushed later.
- **Superseded 2026-10-16** by D20.

## D15. Language split

- **Date:** 2026-10-14
- **Decision:** the agent converses in the user's language and keeps it after English input,
  subagent reports and compaction; everything that lands in a repository is English unless the
  project says otherwise. Skill descriptions, examples and evals are English only.
- **Why:** repositories and the public plugin are English, and a public plugin should not depend on
  one user's language to fire.
- **Amended 2026-10-16:** the non-English trigger phrases in skill descriptions, skill examples and
  evals were replaced with English ones; the conversation rule is unchanged.
- **Amended 2026-12-05:** eval prompts may be non-English. The Polish trigger cases (`evals/trigger-pl-*`) send a
  Polish request typed without diacritics and check that the English-described skill still fires by intent;
  skill descriptions and examples stay English. `client-reply-feedback-round` already carried Polish client text,
  so this also records existing practice (T52).

## D16. Task state survives compaction in the plans directory

- **Date:** 2026-10-15 · Sources proposal #2, Q10
- **Decision:** after a compaction or resume, the `SessionStart` hook appends a state card (branch,
  newest plan, `docs/plans/.devos-state.md`, worktrees) of at most 1024 bytes. Orchestrating skills
  keep the state file current. It lives in `docs/plans/`, already git-ignored.
- **Why:** the compaction summary drops which item, worktree and unverified claim belong to which
  agent; the hook already re-runs on compaction, so no new event is needed.
- **Hardened after review:** the state file is shown only when untracked, git-ignored and reached
  without a symlink, and a tracked plan is not named, so a cloned repository cannot inject
  instructions through them or point the card at a local secret; the branch name still prints (git
  forbids spaces and control characters in it).
- **Amended 2026-10-15:** the state file prints before the worktree list, so a long list cannot push
  it past the cap; a card over the cap is cut at a whole line with a marker; a state file not changed
  in 7 days is left over from a finished run and is not shown. The card's `Newest plan:` line comes
  from the plan files only; the state file's own `Plan:` line prints inside the state section.
- **Amended 2026-10-16:** the state-file path is fixed at `docs/plans/.devos-state.md` even when a
  project overrides its planning location; skills and core rules name that path. A project that moves
  its plans still git-ignores `docs/plans/` (or that file) so the card shows it - the one extra
  `.gitignore` entry D16 rejected `.claude/devos-state.md` for.
- **Amended 2026-10-16:** the card comes from its own hook, `state-card.py`, matched to `compact` and
  `resume`; the core rules print from a separate `cat` hook (D2), so the card is no longer guaranteed
  to follow them.
- **Amended 2026-10-24:** the state card also runs on a forked session (source `fork`).
- **Rejected:** a `PreCompact` hook (its input and output are undocumented); `.claude/devos-state.md`
  (one more `.gitignore` entry per project).
- **Amended 2026-11-07:** `PreCompact` is now documented (its stdout steers the summary), but it is still
  not used: D27 found no evidence of state lost across a compaction.
- **Amended 2026-12-05:** the card counts compactions per session id in `compactions/<session_id>` under the
  plugin data directory (counters older than 7 days are pruned); from the 2nd compaction (`FRESH_AFTER = 2`) it
  opens with a line asking to write the task state and continue in a fresh session. It also prints `Branch:
  detached at <sha>` on a detached HEAD, an `In progress:` line for a rebase, merge, cherry-pick, revert or bisect
  (read from the worktree's git dir), the age of the plan and state file, and a warning when the state file's
  `Branch:` line names another branch. All git calls share a 6 s budget, without stdin or fsmonitor. In a linked
  worktree with no plan of its own, the newest plan comes from the main checkout (`--git-common-dir`), labelled
  `Newest plan (main checkout)`; the main checkout's state file is not shown, since it belongs to another
  session (T107, T59, T19).
- **Amended 2026-12-05:** the state file holds one `## <skill>` section per owning skill; a skill writes,
  rewrites or deletes only its own section and deletes the file only when no section is left. The card reads up
  to 16 KiB of the file and prints every section, sharing the 1024-byte cap equally when they do not all fit (a
  cut section keeps its heading and ends with `[section cut]`). This replaces one shared file, which
  parallel-lanes, pr-cycle, pr-finish, implement-backlog and audit-to-backlog overwrote and deleted under each
  other (T31).
- **Amended 2026-12-31 (HOOKS-30):** a headless run (`CLAUDE_CODE_ENTRYPOINT` starting with `sdk-`) gets the card
  without the fresh-session line; its compactions are still counted. Nobody is there to start that session, so a lane
  that obeyed ended unfinished.

## D17. One backlog item format, defined in the skills only

- **Date:** 2026-10-15 · Sources proposal #3, Q11
- **Decision:** backlog items carry `Size`, `Done when`, a runnable `Check`, `Blocked by` and `Owner`;
  `Done when` changes only by an appended `Amended` line. The skills write and read the format; no
  lint is proposed to projects yet.
- **Why:** parallel agents took the same or blocked items, and implementers could lower a criterion
  to pass. A project lint waits until plan-status shows the format drifting.
- **Amended 2026-11-08:** with a git-ignored backlog, implement-backlog keeps the `Owner` lines
  uncommitted in the orchestrator's checkout and still runs parallel delegates, each brief carrying the
  full item text, instead of running the batch sequentially; a run of 9 parallel lanes over 63 items
  worked this way (#134). When the user asks for a PR, it pushes the batch branch and opens one, never
  merging it, instead of the local fast-forward.
- **Amended 2026-12-04:** implement-backlog also takes a plan-backed item, a backlog bullet that links
  a plan whose steps state `What`, `Where` and `Test`, mapping the steps onto `Where`, `Done when` and
  `Check` instead of requiring a rewrite into the item format; any other line is still `unformatted`,
  now with its next step (#169). A run over such bullets otherwise skipped the whole batch, or went
  ahead outside the skill's rules: no `Check` to screen, no triage, no line to hold `Owner`.
  Rejected: converting the bullets into `PLAN-` items first (a second copy of the plan that drifts
  from it).

## D18. agnix in CI only, pinned

- **Date:** 2026-10-15 · Sources proposal #13, Q12
- **Decision:** CI downloads the `agent-sh/agnix` v0.57.0 release binary, checks it against a SHA-256
  in the workflow, and runs it strict, with suppressions in
  `.agnix.toml`, each with its reason. `scripts/check.sh` adds `plugin/SURFACE.txt` and digit-count
  checks, which need no new tool.
- **Why:** a local agnix would need an install on every contributor's machine. The hash lives in the
  workflow because the action's own checksum file comes from the same release and proves nothing
  if the release is replaced.
- **Amended 2026-11-08:** `scripts/check.sh` runs agnix when it is on `PATH` and fails in CI without it, so a
  contributor who has it sees CI's result before pushing; CI only sets up the pinned binary. A local install stays
  optional: without it the stage prints `SKIP agnix`.
- **Amended 2026-11-12:** CI pins agnix v0.61.0 with its new SHA-256, `actions/checkout` v7.0.1 and Claude
  Code 2.1.322 (`claude_code` in `.agnix.toml` moves with it, the Tool versions stage).
- **Amended 2026-12-04:** CI pins Claude Code 2.1.336, with `claude_code` in `.agnix.toml`. Releases since 2.1.322
  added `claude plugin validate` checks (unsafe paths and links in 2.1.325, a `Runs` list in 2.1.333, `bin/` files
  in 2.1.336) that the old pin never ran; `claude plugin validate plugin --strict` passes on 2.1.336 (D33).
- **Amended 2026-12-21:** CI pins Claude Code 2.1.353. `claude plugin validate --strict` gained a check for
  `commands`, `outputStyles` and `workflows` files that never load (2.1.353) and a warning for marketplace `hooks`
  given as a path or array (2.1.349), which the old pin never ran.
- **Amended 2026-12-08 (T58):** the Counts stage also reads a number word, compounds such as thirty-five included,
  directly before skills, agents, hooks, hook scripts or output styles, in `plugin/README.md` too; until then only a
  word before "developer-os" was read, so "nine small Python 3 hook scripts" could go stale unseen. Hook scripts
  are the `plugin/hooks/*.py` files `hooks.json` runs, not the helper modules they import (D2). The decision records
  keep old totals as history, so their words are not read, and a number word that counts a subset in prose is
  listed in the stage.

## D19. A Codex installer that copies, not symlinks (superseded by D21)

- **Date:** 2026-10-15 · Sources proposal #15, Q13
- **Decision:** `scripts/install-codex.sh`, run by hand, writes a Codex copy of every skill (name and
  a short description only, Claude-only references rewritten, a `.developer-os-codex` marker) and
  keeps the core rules and the `Brain vault:` line between markers in `~/.codex/AGENTS.md`. No Codex
  hooks.
- **Why:** Codex lists skills within 8000 characters by default (the installer counts bytes, which
  are never fewer than characters); the full descriptions are over 10,000 characters (the
  `scripts/check.sh` descriptions stage counts characters), so a symlink cannot fit and a copy must carry a shorter description. Pasting `core.md` by
  hand went stale silently; a marked block is replaced in place and backed up. Codex's documentation
  does not confirm the hook events the guard needs.
- **Rejected:** symlinks for skills without Claude-only references (the budget still overflows);
  installing `guard.sh` for Codex.

## D20. Versioned releases from `main` (superseded by D39)

- **Date:** 2026-10-16
- **Decision:** `main` is the default branch and the marketplace channel; it moves only on a release,
  a fast-forward from `development`. Both manifests carry the same `version`, bumped on every release
  and tagged `v<version>`. The first release is `0.1.0`.
- **Why:** with the public launch, an install should change only when a release does, not on every
  docs commit; the cached-copy problem of D14 is the intended behaviour once `main` moves only on a
  release. Anthropic's plugin directory warns on a missing `version`. Same model as founder-os.
- **Alternatives:** a tag on `development` without a `version` (installs keep tracking every commit).
- **Amended 2026-12-05:** CI enforces it. A `release-guard` job fails a push to `main` that is not on
  `development` or that changes `plugin/` since the latest `v*` tag without a version bump, and a push to
  `development` that does not contain `main`; Pages publishes only after `check` passes on `main`; a `v*` tag
  creates the GitHub release from its `CHANGELOG.md` section once the versions match the tag (T104, T51).
- **Superseded 2026-12-08** by D39.

## D21. Claude Code only

- **Date:** 2026-10-24
- **Decision:** developer-os supports Claude Code only. `scripts/install-codex.sh` and its test are
  removed, the brain skills no longer read `~/.codex/AGENTS.md`, and code-review and
  audit-to-backlog always use the `verifier` agent instead of the Codex plugin. Supersedes D19.
- **Why:** the maintainer's decision; reason not recorded.

## D22. Version and upkeep notices instead of a schedule

- **Date:** 2026-10-24
- **Decision:** a `SessionStart` hook on `startup`, `notices.py`, shows the user one-line notices: the
  version and a link to the changelog page on the first session after an install or update (a version
  marker in `${CLAUDE_PLUGIN_DATA}`), inbox notes older than 7 days (at most weekly) and no brain-garden
  run in 30 days (at most monthly). It runs no skill and creates no routine; the docs say plainly that
  vault upkeep does not run on its own. The vault path comes from the user-level `CLAUDE.md` only, and
  the notices carry counts and dates, never note names.
- **Why:** users could not tell whether review and garden happen by themselves. Claude Code has no
  install or update hook, a plugin cannot create a routine, and a cloud routine does not load the
  plugin's skills, so a reminder where the user already works is the only mechanism inside the plugin
  (D2: no runtime, no network). Claude Code shows nothing from a plugin's changelog on update.
- **Alternatives:** docs only (users still miss it); creating a routine at setup (not possible from a
  hook, and it would act without asking, against D6); printing changelog entries in the terminal
  (needs a copy of `CHANGELOG.md` inside `plugin/` on every release; a link is enough).
- **Amended 2026-12-05:** the inbox notice also counts notes that expire within 7 days (D4); unreviewed notes
  expired unseen, and captures far outnumbered reviews (T98).

## D23. Parallel lanes are headless sessions the user approves

- **Date:** 2026-10-25
- **Decision:** the parallel-lanes skill runs each lane as a separate `claude -p` process in its own
  git worktree and branch, started detached (`setsid` through `python3`, which the hooks already
  require) so it outlives the turn, with `--permission-mode acceptEdits` and an explicit
  `--allowedTools` list. It launches only after the user approves the shown `launch.sh`; lanes commit
  in their worktree and never push, merge or install; the launching session integrates finished lanes
  into a local branch and reviews them through code-review. Each lane gets a recorded `--session-id`
  and a `--max-turns` cap; a lane cut off without a final report is continued with
  `claude -p --resume <id>` (the Resume mode), again only after the user's yes.
- **Why:** subagents run inside the session that dispatched them and end with it, while long lanes
  need to keep running and be watched from a later turn. A permission bypass would let an unattended
  process run any command, against the approval model; a fixed tool list makes a lane that needs more
  stop as `BLOCKED` instead.
- **Alternatives:** dispatching lanes as subagents (implement-backlog's model, kept for backlog
  items); `--dangerously-skip-permissions` (rejected for the reason above); `nohup` alone (the lane
  stays in the harness's process group, which kills background jobs after about 29 minutes).
- **Amended 2026-11-12:** the user approves the shown `lanes.json` and one `lanes.py launch` command
  instead of a `launch.sh`; `lanes.py` (stdlib, beside the skill, tested by `tests/lanes.test.sh`)
  launches, reports and resumes the lanes. Every lane runs under a `--max-budget-usd` the user names
  per lane, with no default, and `--output-format json`; a lane cut off by its budget ends without
  `DONE` and is resumed like one cut off by `--max-turns`, with the same `--max-budget-usd` passed
  again. Integrate previews conflicts between `DONE` lanes before the first merge, moving no ref and
  changing no working-tree file. The guard's worktree rule (D6) does
  not block a lane: its report path is inside its own worktree.
- **Amended 2026-11-12:** a lane's tool list always denies edits of `.git` and anything under it, and
  `lanes.py` runs git with `core.fsmonitor` and hooks off, with a timeout: a lane that rewrote its
  worktree's `.git` file could point git at a config of its own, whose commands would then run in the
  lane's `git status` and in the orchestrator's. Status marks such a lane without running git in it and
  Resume refuses it. A `pids.txt` line counts only with a lane name, a numeric PID and a UUID session id,
  since a lane can write that file through an allowed git output path (`git diff --output=<file>`, a
  risk the launch question names) and its words would otherwise reach `claude` as options. `lanes.json`
  is refused when a budget or turn cap is not a finite number, a `fast_check` holds a bracket or a
  comma, or an `allow` entry is not one tool rule: each would grant more than the approved file shows.
- **Amended 2026-11-17:** a lane's tools no longer include `git diff`, and `lanes.json` is refused when
  a `fast_check` or `allow` entry runs git: `git diff --output=<file>` let a lane overwrite the main
  checkout's `.git/config` or a shell rc file, reproduced with git 2.56.0 (PR #141 review). A lane reads
  its changes with Read and `git status`.
- **Amended 2026-12-05:** a lane is identified by its process group, not only its wrapper PID: a lane runs while a
  group member holds `claude -p` and the session id, or else works in the lane's worktree; `stop` signals only
  such a group. Headless lanes force `outputStyle: default` through `--settings`, because a lane cannot answer an
  output style's approval gate (T32, T76).
- **Amended 2026-12-08:** `lanes.py integrate` gates and merges each lane (finished, `DONE`, clean at its tip, run
  files unchanged, its `lanes.json` `check` exits 0 in its worktree) and merges with `--no-ff` only in
  `.worktrees/<run>/_integrate`, stopping at the first conflict; the merge and the Check gate are no longer prose the
  model follows. A lane without `check` is Manual and never merged by the script. An eval had merged a lane whose
  Check failed into main, in the main checkout, after a failed `cd`. Evidence: `tests/lanes.test.sh` integrate
  cases.
- **Amended 2026-12-20:** a lane that reported `BLOCKED` or `REVIEW` resumes with `lanes.py resume <run> <lane>
  --unblocked`, which the skill passes only after the user's yes once the block is lifted; `DONE` stays final and
  `integrate` still takes only `DONE`. Resume refuses on a changed `LANES.md`, `lanes.json` or the lane's own prompt,
  not another lane's, as Status and Integrate already read it.
- **Amended 2026-12-20:** every lane's gates run before the integration worktree is added and before the first merge.
  When git cannot add the worktree, `integrate` still prints each lane's verdict (`refused` or `held`) and deletes the
  branch git had already created; before, the user learned neither which lane was red nor why a rerun failed. The
  checks run lane code, so `integrate` stops when the integration branch or worktree changed meanwhile. The cost:
  a lane behind a conflict has its check run although it is not merged in that run.
- **Amended 2026-12-28:** two built-in routes were not compared above. `/batch` runs one background subagent per unit
  in its own worktree and each opens a PR; background sessions (`claude --bg`, `claude agents`) keep running without a
  terminal, in their own worktrees. Lanes stay for what neither is known to give: a `Check` gate per lane, one local
  integration branch instead of a PR per unit, and a budget named per lane.
- **Amended 2026-12-31:** a lane of a repository that is not trusted runs with `--setting-sources user
  --strict-mcp-config`, on launch and resume, because `claude -p` shows no trust dialog and would run the project's
  hooks and `.mcp.json` servers. `trusted` in `lanes.json` holds the decision; a missing one means not trusted. The
  cost: such a lane also lacks the user's own MCP servers. In such a repository the skill names every key of its git
  config that is not on a short list of keys that start nothing, every executable hook file and every nested repository
  (`lanes.py programs`) and stops for a yes. A list of the keys that do start a program was tried first and missed
  some; the cost of the inverse is a question about a harmless setting such as `pull.rebase`. It asks and does not refuse. It asks again at status, resume, integrate and clean for one the user has not
  approved in that session (SEC-37, SEC-38).
- **Amended 2026-12-31:** the lane's tool list no longer names bare `Read`, `Edit` and `Write`: such a rule approves
  any path. A real `claude -p` run on 2026-12-31 showed that a lane without a bare `Write` rule is refused a write
  outside its worktree, that a project hook and an MCP server did not start in a repository that is not trusted and did
  in a trusted one, and that a bare `Edit` or `Write` rule in the user's own settings still opens every path to a lane,
  which the launch question names (SEC-41, SEC-37).
- **Amended 2026-12-31 (LANES-31):** `resume --unblocked` renames the old report and says in the prompt that the block
  was lifted.
- **Revisit when:** background sessions are out of research preview and can be started with a per-session budget and a
  fixed tool list, and listed, stopped and resumed by a script; then move launch, status, stop and resume onto them and
  keep only `integrate`.

## D24. The vault is the one long-term store; auto memory is off by recommendation

- **Date:** 2026-10-26
- **Decision:** developer-os recommends `"autoMemoryEnabled": false` in the user's `settings.json`.
  brain-setup offers it as a separate yes/no; session-retro no longer routes anything to auto memory
  (user preferences go to the user-level `CLAUDE.md`); the brain-import-memory skill moves an existing
  auto-memory folder into the vault item by item (new inbox notes, additions to notes the user names,
  preference and project-rule lines) and never edits or deletes the memory files.
- **Why:** auto memory is a second store per project and machine that the agent writes without
  review, with its index loaded into every session. It duplicated vault notes and drifted from them,
  could not be searched across projects or read by other agents, and bypassed the approval step D4
  puts on vault knowledge. On the author's machine it held more than 500 files across 20 projects
  when this was decided.
- **Alternatives:** keeping both stores with a routing table (the 0.2 behaviour; facts still landed in
  both); pointing `autoMemoryDirectory` at the vault (one shared folder for every project, written
  without review, outside the vault's note format); copying all memory files into `_inbox/` in one go
  (skips brain-capture's gate and floods the inbox).
- **Amended 2026-12-09:** the advice to turn auto memory off waits for the vault to hold knowledge.
  brain-setup asks the yes/no, and setup-check warns, only once a promoted note exists: an active note outside
  `_inbox/` that the vault template did not ship. Until then auto memory is the only store that holds anything, so
  the advice cost a user their recall. brain-index also lists up to 3 active notes of other projects, or of none,
  tagged with the project's stack (marker files at the git root: `package.json`, `tsconfig.json`, `next.config.*`,
  `pyproject.toml`, `Cargo.toml`, `go.mod`), and marks a note changed after its `verified:` date, so the vault
  replaces what auto memory gave across projects, with the staleness stated (STRAT-MEM-01, decision 8A).
- **Amended 2026-12-10:** the stack listing of other projects' notes no longer skips `_inbox/`: an active note there is an
  approved capture (D4) and counts like a filed one, so a lesson the user approved reaches other projects of its stack
  without waiting for brain-review. A `status: inbox` note and an `origin: external` note stay out (BRAIN-02).
- **Amended 2026-12-31:** the stack listing needs a listed note of the slug itself (D30, amended 2026-12-31).
- **Amended 2026-12-31:** without a vault, brain-capture hands a remember request back to Claude Code's auto memory, or
  offers a `CLAUDE.md` line, instead of ending with nothing saved (BRAIN-42).

## D25. Every agent has a turn cap

- **Date:** 2026-10-30
- **Decision:** each plugin agent sets `maxTurns`: 100, and 40 for `verifier`, which checks one claim.
  At the cap Claude Code (v2.1.246 or later) returns the agent's output marked partial; audit-to-backlog then names the
  missing dimension instead of presenting the backlog as complete.
- **Why:** a one-line Agent call hides an unbounded subagent (Harness Patterns 2.18 Delegation); a
  reviewer stuck re-running a failing command spent tokens with no limit. The cap is a runaway stop,
  not a budget: an ordinary review stays well under it.
- **Alternatives:** `effort` per agent (changes quality, not the upper bound); no cap (the status quo).
- **Amended 2026-12-05:** the caps are 40 for `verifier`, 60 for `scout`, 150 for the new `implementer` and 100
  for every other agent. `scout` (`low`) and `security-auditor` (`high`) also set Claude Code's sub-agent `effort`
  field, as a cost and quality setting beside the cap, not instead of it. The before/after token measurement
  is pending from the end-of-run evals (T107, T110).

## D26. A repeated failure gets one reminder

- **Date:** 2026-10-30
- **Decision:** a `PostToolUseFailure` hook counts failures per session by a hash of the agent, tool and
  input (for Bash, the command) and, at the third failure of the same call, adds `additionalContext`
  telling the agent to stop retrying it unchanged. A failure more than 10 minutes after the previous
  one of that call starts a new count. Once per run of failures, no decision, fail open (D6).
- **Why:** a model that keeps calling the same failing tool is the commonest runaway loop (Harness
  Patterns 1.01 Game Loop); a rule loaded at session start fades, a reminder tied to the event does not.
  Checked in `claude -p`: a non-zero Bash fires the event and the text reaches the model.
- **Alternatives:** two failures (the second retry of a flaky command is often legitimate); counting the
  whole session (a test run that is red now and then over an hour is not a loop); resetting
  on success (a second hook on every tool call); a
  `PostToolUse` hook (it does not fire for a failed call); a rule in `core.md` (no room, and it fades).
- **Amended 2026-10-31:** a success does not reset the count, so a test run that is red, green and red
  again within 10 minutes during test-first work reaches three. The message says so ("each within 10
  minutes of the last") and tells the agent to stop only if nothing changed between the runs; a reset
  on success would cost a hook process on every Bash call.
- **Amended 2026-12-05:** the reminder repeats at every third failure of a run, and from the sixth it tells the
  agent to stop and ask the user; stale entries are pruned from the state file. One message at the third failure
  left failures 4 to 20 of a runaway loop silent, and the state file grew without bound (T60).
- **Amended 2026-12-10:** for a git `cherry-pick`, `rebase`, `revert`, `merge` or `am` step with `--continue` or
  `--skip`, the hashed key also holds the error text. Each run of such a sequence that stops on the next commit's
  conflict names another commit and was counted as one repeated failure (#204); the same commit failing again still
  counts.
- **Amended 2026-12-30:** PowerShell and Monitor calls with a command are keyed on the command, as Bash is, and a
  subagent, which has no user to ask, is told to stop and report back in its final answer (HOOKS-22).
- **Amended 2026-12-31:** the key also holds the input's `cwd`: one command that fails once in each of three
  directories is three calls (HOOKS-27).
- **Amended 2026-12-31 (HOOKS-34):** a headless main session gets the subagent's wording: nobody answers in `claude -p`
  or a lane.

## D27. No skill `paths:`, hook `if:` or `PreCompact` hook yet

- **Date:** 2026-11-07 · Issue #114 · Claude Code 2.1.319
- **Decision:** the `*-conventions` skills keep description matching, `guard.py` runs on every Bash,
  Edit and Write call, and no `PreCompact` hook is added.
- **Why, `paths:`:** tested with `claude -p --setting-sources project`: a project skill with `paths:`
  stays out of the skill listing until a matching file is read. A plugin skill (`--plugin-dir`) with
  the same field is listed with its full description before any match, and reading a matching file
  loads nothing. A plugin skill saves no description characters. `claude plugin validate --strict`
  accepts the field. Recheck first with a marketplace install, the case not tested.
- **Why, `if:`:** `guard.py` takes about 22 ms a call (median of 40; 34.8 ms on 2026-12-05 before T12, when
  Python compiled the whole script and imported `subprocess` on every call; `guard.py` is now a shim that imports
  the cached `guard_core` module, and `subprocess` is imported only for the worktree check). `tests/guard.test.sh`
  gates the CPU of 20 ordinary calls at 400 ms over 20 bare interpreter starts (the fastest of three rounds). An
  `if` holds one permission rule and is best-effort. Bash calls must all be scanned, because the guard
  undoes obfuscation (`np""m i`, `$IFS`). A rule such as `Edit(**/.env*)` or `Edit(~/.claude/**)`
  covers the literal protected paths, but not a symlink to one (the guard checks the `realpath`) or a
  `CLAUDE_CONFIG_DIR` outside `~/.claude`. A filter would also drop the reminder on a plain `git commit`.
  No call can be skipped without weakening D6.
- **Why, `PreCompact`:** 81 compactions in 1244 local sessions over 30 days. A keyword scan of the first
  eight user messages after each one found no complaint of lost state. That is no evidence of loss, not
  proof of none (a silent loss would not show), so the state card (D16) stays the mechanism.
- **Amended 2026-12-05 (T12):** the guard's body is in `guard_core.py`, so its bytecode is cached; the cost figure
  above was re-measured.
- **Amended 2026-12-08 (PR #178):** the CPU limits are relative, not in milliseconds: 20 ordinary calls within 6
  times, and a 300-line `--body` within 4.5 times, a fixed pure-Python workload measured in the same rounds on the
  same machine. The 300 ms cap failed on a CI runner at 439 ms with the guard unchanged and passed in the two runs
  before it; the ratios equal the former 400 and 300 ms caps where the workload takes about 66 ms.
- **Amended 2026-12-10:** since PR #185 (2026-12-09) every `*-conventions` skill carries `paths:` globs, which the
  frontmatter check requires (CHANGELOG 0.4.0, Added), so the "no `paths:`" part no longer describes the code. The
  reason for adopting them is not recorded, and the marketplace recheck above is still open (D33), so whether the
  globs activate a plugin skill is unverified; the descriptions still carry the trigger. The `if:` and
  `PreCompact` parts stand.
- **Amended 2026-12-28:** README and the skills reference now say the conventions skills load when their description
  matches, and that the `paths:` globs name the files they apply to. The paid re-test with a marketplace install stays
  open.
- **Amended 2026-12-29:** the guard's patterns compile at their first use (`lazy_regex` in `guard_core.py`), not on
  import. Compiling all 104 took 5.4 of the 8.2 ms a call costs over the interpreter start, and the 20 ordinary
  calls together use 43 of them. The guard had grown until 20 ordinary calls took 6.3 times the workload on a CI runner, over the limit of
  6, which stays. In one local run the ratio was 3.41 for 0.6.0, 3.76 before this change and 2.47 after it.

## D28. Site pages are checked against their sources in two ways

- **Date:** 2026-11-08
- **Decision:** the Site stage compares the words of every `site/docs/` page with its source, in order,
  outside markup, diagrams and page furniture. Skill, agent and output-style pages stay summaries: the
  hash only flags them, and code-review rates a site page the diff makes false as a P2 docs finding.
- **Why:** the hash proved a page was touched, not updated. A docs-sync pass found a removed Codex line
  still on the architecture page and two hooks.md passages that disagreed with their page; the word
  comparison caught both, and passed on every other page without exceptions.
- **Alternatives rejected:** generating the site from Markdown (adds a build to a repository with none);
  a docs-sync run on every PR in CI (paid, and evals stay out of CI per D13).
- **Revisit when:** the word comparison needs a per-page exception, or skill pages drift despite review.
- **Amended 2026-12-08 (T58):** every skill and agent in `plugin/SURFACE.txt` has a chip in the landing page's list
  by name; the Chips stage fails a missing one. The seven conventions skills had none.
- **Amended 2026-12-21:** text the site quotes from the plugin (the landing page's terminal session and guard demo
  restate hook messages and guard reasons) is checked too. An element with `data-quote="plugin/<file>"` in
  `site/**/*.html`, or a string literal right after `/*quote:plugin/<file>*/` in `site/**/*.js`, must occur in that
  file (whitespace folded, adjacent Python string literals joined); `scripts/check-site.py` fails otherwise. SITE-08 and
  SITE-09 had fixed quotes that no check compared. A value the plugin's message fills in (`%d`, `%s`) may stand in a
  quote when the marker declares it (`data-quote-fill="Bash, 3"`, `/*quote:<file> fill=Bash,3*/`); another message
  (the vault notice) is marked for its fixed words only, and the suffix the guard appends to a reason is not covered. A
  quote without a marker is not checked.
- **Amended 2026-12-23:** the explainer video has its source in `scripts/video/`. The first video had none in the
  repository, so it kept showing old counts and a removed skill. `render.mjs` stops when the narration states another
  number of skills, agents or hook scripts than `plugin/` holds. The voice is recorded by hand with ElevenLabs (paid,
  online), so no check renders the video: a changed count does not fail the check, only the next render.
- **Amended 2026-12-28:** two things the `dos-source` hash and the bullet count let through. A reworded `## Never` rule
  or `## Stop point` passed once the hash was refreshed, so those two sections have their own hash, kept in
  `scripts/site-rules.txt` rather than on 39 pages, and moved only by `site-hashes.py --rules <page>`, so the run that
  refreshes `dos-source` cannot clear the second gate too. A change to
  a skill's `references/` or scripts flags no page (the `lanes.py integrate` gate on a lane's own `Check` never reached
  the parallel-lanes page), so a skill page left unchanged beside such a change warns. It is a warning, not a failure:
  most script changes change nothing a summary page says.
- **Amended 2026-12-30 (CHECK-18):** every `/*quote:` marker in a site script must be followed by a single-quoted
  string; `scripts/check-site.py` reports each one that is not. A marker before a double-quoted or template string was
  skipped without a word, so its quote was never compared.

## D29. One CI job, its slow test sharded, its tools cached

- **Date:** 2026-11-16
- **Decision:** `scripts/check.sh` runs `tests/check.test.sh` in CI as one shard per CPU, side by side, each in its own
  copy of the repository; every case still runs on every push. Inside those copies `tests/guard.test.sh` skips its
  CPU-time limit (since 2026-12-11 in `tests/guard-cpu.test.sh`), since shards side by side share the CPUs; the top-level run still measures it. The YAML stage parses all files in one process. CI keeps
  one job and one `check` status, and its timeout drops from 45 to 25 minutes. The agnix, gitleaks and ripgrep
  tarballs live in an `actions/cache` entry keyed by the workflow file; each is still checked against its pinned
  SHA-256 on every run (D18), and ripgrep comes from its release instead of `apt-get`. A cache key is never
  overwritten, so a corrupt entry is fixed by changing the workflow file. A download retries transient errors for up
  to 5 minutes, each try at most 60 s, and the setup step times out after 15 minutes. npm's cache is not kept, since
  nothing would check it.
- **Why:** a run took 6.6 minutes, nearly all of it the check-script test running the whole check 71 times in
  series. Five of the last 60 pull-request runs failed on a 504 from GitHub's release host while downloading agnix or
  gitleaks, one with retries five seconds apart; the other failures were real defects in the pull requests.
- **Alternatives rejected:** a matrix job per shard (each pays the checkout and tool setup, and the status splits);
  dropping or moving cases out of the pull-request run; retrying every curl error, which also retries a 404 or 403
  until the window ends, so a connection reset mid-download is not retried and the cache covers it instead.
- **Revisit when:** the shards take more than a few minutes, or a cache miss downloads on most runs.
- **Amended 2026-12-08 (TD7, T91):** every job of `check.yml`, `pages.yml` and `release.yml` runs on `ubuntu-24.04`,
  as the `check` job already did, so a new runner image reaches none of them unannounced. Every `tests/*.test.sh` is
  named in `docs/development.md`, which says what it checks; the Test docs stage fails one that is not.
- **Amended 2026-12-09:** a second job, `hooks`, runs the tests that need only `python3`, `git` and `sh` (the hook and
  skill-script tests) on a matrix of `ubuntu-24.04` with Python 3.8 and 3.13, `macos-15-intel` with 3.8 and `macos-15`
  with 3.13 (D2: the hooks run on users' machines, 3.8 and up). The `actions/python-versions` manifest has no 3.8 build
  for arm64 macOS, hence the Intel image for 3.8. The `check` job keeps its name and image, so the ruleset still
  requires only it; `hooks` is the exception to the previous amendment, because the point is other images. Its
  actions are pinned by commit SHA like the others.
- **Amended 2026-12-11:** each `hooks` leg runs `tests/guard.test.sh` first and alone (its CPU-time limits), then the
  other tests side by side, one per CPU, each into its own log that is printed afterwards with every failure named,
  as `scripts/check.sh` runs them; the legs summed the 24 tests one after another before. The coverage leg keeps
  working: coverage.py writes one data file per process (`parallel = True`), and `coverage combine` reads them all.
  Only the guard's CPU-time limits need that isolation, so they moved from `tests/guard.test.sh` (about 65 s of the
  local check's serial time) to `tests/guard-cpu.test.sh`; it alone runs first (in `scripts/check.sh` and in the
  `hooks` legs) and `tests/guard.test.sh` joins the side-by-side pool.
- **Amended 2026-12-12:** each `hooks` test runs under `scripts/run-scrubbed.sh` with a 400 s limit, so a hung test
  is a named failure with its log and not a job cancelled at `timeout-minutes` with nothing printed; the logs of every
  expected test are printed when the step ends, also on cancel, and a test without a pass marker (failed, hung, never
  started) fails the step. In the `hooks` legs `CHECK_TEST_COPY=1` skips the CPU-time cases of
  `tests/guard-cpu.test.sh`; the `check` job measures them.
- **Amended 2026-12-16:** the `check` job installs Claude Code with `npm ci --ignore-scripts` from the committed
  `scripts/claude-code/package-lock.json` (SHA-512 integrity for the package and each native optional package), then
  runs only its own `install.cjs`; the Versions stage reads the pin from `scripts/claude-code/package.json`, ties it to
  `.agnix.toml` and `CLAUDE_MIN`, and fails when the workflow stops using `npm ci`. Dependabot does not bump it, since
  a bump moves those two with it. A test that bounds a hook's speed measures its CPU time (`RUSAGE_CHILDREN`), not wall
  time: the tests run side by side, and a wall-clock limit failed on a loaded `macos-15-intel` leg. The linear-input
  cases of `tests/guard-cpu.test.sh` allow 1 s or 25 times its calibration workload, whichever is more: the `check`
  job measured 0.4 s cases at 1.1 s; a quadratic case costs tens of seconds.
- **Amended 2026-12-17:** the coverage leg (ubuntu, Python 3.13) gives each test 1000 s instead of 400 s. coverage.py
  starts in every `python3` subprocess there, and `tests/guard.test.sh`, about 1000 of them, took 300 to over 400 s on
  that leg against about 90 s on the others; the push run of 2059fc87 was killed at 400 s while the pull-request run of
  the same commit passed. The other legs keep 400 s, so a hang still fails there within minutes. The `hooks` job's
  `timeout-minutes` goes from 20 to 25, so a test hung on the coverage leg is still named by its own limit.
- **Amended 2026-12-18:** the Intel macOS leg (Python 3.8) gets 1000 s too: `tests/guard.test.sh` was killed at 400 s
  there on the push run of 4676381d (run 50260390028) and on the pull-request run of #229 (run 50261333752), over a guard
  that passes on the other legs in about 90 s. The wall-clock linearity limits of `tests/guard.test.sh` (2 s a call,
  3 s for 30 redirects, 1 s and 0.3 s in-process) are multiplied by a time scale, the guard's own time on an ordinary 19 KB line over 0.1 s and never
  below 1, because the coverage leg and the Intel leg ran a 0.2 s case in 2.0 to 2.2 s; a quadratic case stays many
  times over its scaled limit. The limits tied to the 10 s hook timeout (5 s, 10 s) stay fixed.
- **Amended 2027-01-01:** the two in-process limits of `tests/guard.test.sh` (1 s and 0.3 s) measure CPU time, against a
  scale of their own, also in CPU time. They measured wall clock against a scale taken once at the start of a shard, so a
  load that rose later failed a 0.02 s case. The 2 s a call is CPU time too; the 5 s and 10 s limits are wall clock times
  the first scale.
- **Amended 2026-12-18 (0.5.0):** a third workflow, `no-ai-attribution.yml`, fails a pull request whose commit
  messages or description carry an AI attribution line; the local `commit-msg` hook never sees a commit made in the
  cloud. It is not a required check: commits made before it may still carry one and cannot be rewritten, and
  4ef9cbf2 and 891e47e9 make the release pull request of 0.5.0 red on it.
- **Amended 2026-12-18 (after 0.5.0):** the CPU-time limit of the 240 KB curl case in `tests/patterns.test.sh` is
  scaled like the guard's linearity limits: by the hook's own CPU time on a 4 KB file over 0.1 s, never below 1. The
  Intel macOS leg ran the case in 1.1 s against a fixed 1 s on the push run of the 0.5.0 release commit (run
  50302534340), which stopped `release.yml`; that leg was re-run once to release 0.5.0. A quadratic scan (the curl
  rule without its 300-character bound) takes 17.9 s locally against a scaled 1.0 s.
- **Amended 2026-12-21:** the `check` job runs zizmor online as well, as a step of its own, on a pull request that
  changes `.github/workflows/**` or `.github/actions/**` (`zizmor --min-severity medium .github` with the job's
  read-only `GITHUB_TOKEN`; the workflow's `permissions` stay `contents: read`). The Workflow audit stage stays
  `--offline`, so a local run needs no token and no network, and the online audits (known-vulnerable actions,
  impostor commits) cost API calls only when a workflow can have changed; the binary is the pinned one. The
  stage checks that the step exists. Correction to the 2026-12-09 amendment: the rulesets (`development`, named
  `baseline`, and `main`) do not require `check`, or any status check, at all (read with `gh api`, 2026-12-21); the
  `required` job exists so that one required status check can cover `check`, every `hooks` leg and the coverage floor,
  and the owner still has to turn it on in both rulesets.
- **Amended 2026-12-22 (Intel macOS leg):** a decision fixture must not depend on the runner's speed. The leg ran 8 to 11
  times slower than a developer machine that day (5 to 6 times on the green runs before), and two older cases failed in
  turn. The long lines in `tests/guard.test.sh` whose decision is under test run without the guard's wall-clock deadlines
  (`unhurried`; the cost bounds stay). The 240 KB curl case of `tests/patterns.test.sh` is limited to 8 times the hook's
  CPU time on as long a line without curl, never below 1 s, each the best of three runs taken in turn; this replaces the
  2026-12-18 scale. No limit of the hooks themselves changed.
- **Amended 2026-12-22 (CHECK-12):** the stages after Script tests (Plugin validation to Workflow audit) run in one
  background job that starts when `tests/guard-cpu.test.sh` ends, so they overlap the other tests; their output is
  printed after the tests, so the first failure in the documented order is still the one reported, and a failed test
  ends the job. The pool starts the slowest known tests first. Temporary files live in one directory, removed with the
  background jobs on every exit, also on INT and TERM. Two bash 3.2 defects went with it: it could not parse the script
  (a `case` inside `$( )`), and with an EXIT trap set it exited 0 after an unbound variable. Measured on an 18-CPU Mac
  that was never idle: one instrumented pair took 176 s before and 163 s after (load average 3 to 11), the last stages
  adding 9 s after the tests before and nothing after; three back-to-back pairs of whole runs gave real 222, 200 and
  206 s before and 211, 274 and 210 s after (user+sys 496, 448 and 464 s before, 493, 525 and 490 s after; load average
  2 to 41), so that gain is within this machine's noise. `tests/guard.test.sh` and `tests/lanes.test.sh` set the wall
  time, so the pool also runs `tests/guard.test.sh` as shards side by side, one per CPU and at most six
  (`GUARD_TEST_SHARD=K/N`; each shard repeats the code outside the cases, so more shards cost more CPU than they save).
  Measured once each at a load average of 40 to 80: 380 s whole, 116 to 130 s for each of six shards, with the same 3767
  cases run; user time rose from 131 s to 183 s. It also keeps the test away from its 400 s limit on a loaded machine.
  `tests/lanes.test.sh` has no shard switch. Not done: one cached listing behind `files()` (0.2 s a call at load 145), and one
  `jq` call for all JSON files (`jq` reads them as one stream, so two broken halves can pass).
- **Amended 2026-12-23:** both rulesets (`baseline` for `development`, and `main`) require the status check `required`
  since 2026-12-22, so a red `check`, `hooks` leg or coverage floor blocks a merge; on `main` the Admin role can still
  bypass it. `scripts/coveragerc` sets `include_namespace_packages`: without it coverage.py 7.10.7 left a script in a
  directory without `__init__.py` that no test runs out of the total instead of counting it at 0% (seen in a two-file
  probe), so a new untested skill script would not have moved the floor. CHECK-12 measured on CI runners, which run
  nothing else: `scripts/check.sh` took 551 and 561 s in the last two runs before it (46565682, c3b263e1) and 402 and
  340 s in the two after (1c29075c, b8c0e16a).
- **Amended 2026-12-28:** the Workflow audit stage pins every release gate, not the release-order check alone: the
  annotated-tag test and the wait for a successful `required` run in `release.yml`, and the ancestry check in
  `pages.yml`. No pull request runs those steps, so one could be removed and the next tag would publish from a red or
  off-main commit. `no-ai-attribution.yml` reads the pull request's title too, through `env`, since GitHub writes it into
  the merge commit; `tests/no-ai-attribution.test.sh` runs the workflow's own script.
- **Amended 2026-12-30 (CI-14):** `no-ai-attribution.yml` flags "generated by" or "generated with" Claude only in an
  attribution shape: followed by "Code", "AI" or "Agent", a closing bracket, a model name or number, punctuation,
  Markdown emphasis, a quote, a spaced dash or the line's end. A sentence about the command ("scores generated by claude
  plugin eval") turned the run red; it passes now. Claude followed by another word ("for", "on", "via") passes too.
- **Amended 2026-12-30 (CHECK-18):** the Docs standard stage fails when it reads no name from a project template. A
  template rewritten past the stage's patterns gave it nothing to compare, and it passed.
- **Amended 2026-12-31 (PERF-09):** each `hooks` leg runs `tests/guard.test.sh` as shards side by side, one per CPU and
  at most six, and starts the slowest tests first, as `scripts/check.sh` does: the slowest leg sets a pull request's wait.
  The gain was estimated at 1 to 4 minutes and is not yet measured on a runner.

## D30. The project's vault notes load at session start

- **Date:** 2026-11-19
- **Decision:** a `SessionStart` hook on `startup` and `clear`, `brain-index.py`, prints the vault notes of the
  current project as session context: the project is the `Vault project slug:` line of `_Context.md` at the git
  root (`^[a-z0-9-]+$` only), the vault comes from the user-level option or `CLAUDE.md` line as in D5 and D22, and
  each note with `project: <slug>` that is not superseded, archived, rejected or an expired inbox note gets one
  line, its vault-relative path and summary cut to 140 characters, the hub `PROJECTS/<slug>.md` first, then newest
  `updated` first, under one instruction: read the note on a topic before touching it and cite it. Inbox notes
  are marked unreviewed (D4). At most 25 notes and 3000 bytes, then "+N more: use brain-search". It reads the
  first 4 KB of each note on every run and stores nothing: no index file is built or kept (D3 holds), and it adds
  no network call or dependency (D2). `DEVELOPER_OS_BRAIN_INDEX=off` turns it off. Unlike D22's notices, which show
  the user counts only, it names notes, but only to the agent, which may read the vault anyway.
- **Why:** agents rarely looked the vault up: brain-search ran 40 times in about 900 sessions while brain-capture
  wrote 144 notes, so lessons were written and not read back, despite the core rule on brain-search before a large
  task. A list in context at the start costs the agent one Read to reach the right note, with no decision to search.
- **Budget (D10):** the block costs at most 3000 bytes, about 750 tokens, and only in a session whose repository
  names a slug that has notes; a session without one pays nothing. It is a separate hook output: Claude Code caps
  each hook's output at 10,000 characters on its own, "even when several hooks run for the same event"
  (https://code.claude.com/docs/en/hooks, checked 2026-11-19), so it takes nothing from the core rules' cap
  or the state card's 1024, and it runs beside the state card (`compact|resume|fork`) only on `compact`, as a
  separate output (amended below).
- **Trust:** the slug is repository content, so a cloned repository could name another of the user's projects and
  get that project's paths and summaries listed; it cannot point the hook at a directory, since the vault path
  comes from user-level config only, and the slug pattern admits no path. No allowlist of repositories per slug is
  kept: the escape for an untrusted repository is `DEVELOPER_OS_BRAIN_INDEX=off`, named in `SECURITY.md` and the
  hooks reference. Note text is printed as data, without control characters.
- **Alternatives rejected:** a stronger core rule to run brain-search (the existing one fired 40 times in about 900
  sessions, and `core.md` has no room); a stored index file in the vault (D3: one more thing to rebuild and drift);
  printing whole notes (unbounded context); extending `notices.py` (it promises the user note-free output, is
  throttled by markers and runs on `startup` only).
- **Revisit when:** the 25-note cap hides the notes agents need in a large project, or brain-search use stays flat,
  measured by skill-usage `--vault` (brain-search calls in the last 30 days against the 30 before, and sessions
  that read a vault note).
- **Amended 2026-12-05:** `brain-index.py` also runs on `compact` with a short form: the hub and the 5 newest
  notes, then `+N more`, because the full list leaves the context with the summary. It is a separate hook output,
  so the state card's 1024 bytes are unaffected. The scan stops after 2 s or 5000 files with a `Partial list`
  line, skips macOS dataless cloud placeholders, and reads `_Context.md` from the main checkout when a linked
  worktree has none. No mtime cache is kept (nothing is stored, as above); the 25-note cap stays until
  read-through is measured (T94, T83).
- **Amended 2026-12-10:** read-through measured over 30 days of the author's transcripts: 271 of 695 working
  sessions got the list, 21% of those read a vault note, 90% of the lists were cut at `+N more`, and half the notes
  read were not on the list. The "Revisit when" holds for the cap, so the order changes, not the caps: after the hub,
  notes that match the branch's work (words of the branch name and of the files changed on it, matched against a
  note's file name, tags and summary) come before the newest, and the header says so. Git output only, no file content
  and no prompt text: prompts are often in another language than the notes. When the repository names no valid slug
  while the vault has `PROJECTS/<directory name>.md`, the hook prints two lines naming that hub and the line to add,
  and no note text: a cleanup commit in vavita-app deleted `_Context.md` as unreferenced, and 81 sessions over 8 days
  got no list without a sign. The project template says the hook reads the line. skill-usage `--vault` adds
  `vault-list` (listed sessions, those reading a note, notes read on and off the list) as the measure for the next
  revisit. Rejected: raising the caps (D10), a prompt-keyword hook (language mismatch), deriving the slug from the
  directory name (a directory name would select notes without the repository saying so; the warning asks instead).
- **Amended 2026-12-10 (BRAIN-12, BRAIN-13):** a note is also named where its area is touched. At the first edit of
  a file in a session, `patterns.py` (already on every Edit and Write, so no new hook process, D27) names up to 2 of
  the project's notes whose file name, tags, summary or `refs:` match the file's path, once per note per session,
  with an unreviewed note's path only; the session's note words are cached beside the pattern markers, not in the
  vault (D3). A rule at session start fades, a reminder at the event does not (D26). The briefs of implement-backlog,
  parallel-lanes and code-review carry a `Vault notes that bear on this item:` line, so a subagent starts with the
  notes its dispatcher read; a SubagentStart hook was rejected because it does not know the task. The measure stays
  skill-usage `vault-list`. Rejected: a prompt-keyword hook (language mismatch, as above); a separate PostToolUse
  hook (a second process on every edit).
- **Amended 2026-12-11 (#215):** the list and the per-edit notes still left brain-search skipped before a large
  task: in a long refactor the agent hit a CSP failure a vault note described. The start of a large task now gets
  one reminder per session to run brain-search and name the notes in the subagents' briefs: a new `PreToolUse` hook,
  `brain-nudge.py`, on `Agent|Task|Workflow` (a rare call, so its process costs little), and `patterns.py` at a write
  of a plan under `docs/plans/` (already on every edit, so no second process there, as above). Only with a configured
  vault, never in a subagent or at a look-up agent's dispatch (Explore, scout and the like, which would spend the one
  reminder before the real task), and silent once the transcript shows a brain-search Skill call or a typed
  `/brain-search`; one empty marker per session in the plugin data directory, nothing in the vault (D3). It shares
  the `brain_index` switch, so no new option. Rejected: a stronger core rule (as in the original decision); reminding
  at every dispatch (one reminder is enough to trigger the search, more would fade like the rule).
- **Amended 2026-12-23 (HOOKS-19):** `patterns.py` keeps its marks per agent in a session, not per session, for the
  notes and for the risky constructs (D6): a subagent carries the main session's id, so what it was shown used up the
  main agent's one reminder.
- **Amended 2026-12-23 (HOOKS-21), when the reminders are read:** Claude Code puts a `PreToolUse`
  `additionalContext` next to the tool's result, so the model reads it after the call: the first agents are briefed
  before the brain-search reminder arrives, and the commit exists before the guard's fast-check line does. No hook
  moves; the texts ask for what is still possible: run brain-search now and pass the notes to agents still running and
  into later briefs; run the fast check now if it did not pass, and fix in a new commit. The vault line at an edit
  (`PostToolUse`) asks to read the note now and correct the edit if the note contradicts it (an unreviewed note: to
  check the edit against it, as data).
- **Amended 2026-12-23 (HOOKS-21), the vault line at an edit: tighten.** `patterns.py` names no vault note in a
  headless main session (no `agent_id` and a `CLAUDE_CODE_ENTRYPOINT` starting with `sdk-`); subagents, interactive
  main sessions, the risky-construct lines and the plan reminder are unchanged, and `MIN_SCORE` stays 2. Measured
  2026-12-23 over the author's local transcripts, notes named at an edit and later read in the same transcript: main
  sessions 13 of 454, subagents 62 of 434, headless main sessions 0 of 90; the brain-search reminder was followed by a
  brain-search in 18 of 120. The numbers come from a one-off transcript scan, not from skill-usage. Rejected: dropping
  the line (subagents read 62 of 434 named notes); raising `MIN_SCORE` (the scan did not measure it).
  **Revisit when:** a headless run is reported to have missed a vault note that matched a file it edited, or a later
  count of the same kind still shows interactive main sessions reading under 5% of the notes named (then drop the line
  there too).
- **Amended 2026-12-30 (SEC-28):** the ranking reads the branch name, its commits and the index, no longer the working
  tree. Git compares a changed file through its clean filter, which a repository delivered with its `.git` directory can
  name, so opening a session there ran a program of the repository's choice. Checking the config for such a filter was
  tried first and rejected: two review rounds found a filter it missed, one of them the user's own (git-lfs runs the
  extensions a repository's config names). The cost: a change that is not staged ranks no note at session start.
- **Amended 2026-12-31 (HOOKS-25):** at an edit, a note without a `refs:` match is named only when it carries two of
  the path's words, or one word that both the edited file's name and the note's file name carry, and its line says
  `may cover`. One shared tag or word named a note for most files of this repository (323 of 378).
- **Amended 2026-12-31 (HOOKS-28):** `brain-index.py` prints nothing for a slug with no listed note of its own, so
  no other project's note is shown either: a cloned repository with an invented slug and a `package.json` got up to 3
  paths and summaries of other projects. What stays: a repository that names the slug of one of your projects gets
  that project's notes and up to 3 same-stack notes of your other projects; `DEVELOPER_OS_BRAIN_INDEX=off` is the
  escape. Cost: a new project gets no cross-project note until it has one of its own.
- **Amended 2026-12-31 (HOOKS-31):** the per-session note index of `patterns.py` is rebuilt when it held no project and
  the vault path or `_Context.md` has changed since: brain-index asks the agent to add the slug line, and the reminder
  stayed silent for the rest of that session.
- **Amended 2026-12-31 (HOOKS-32):** the reviewers and the verifier join the look-up agents: in a small session the
  first dispatch is often the review before a push, which used up the one reminder before the large task.
  dependency-upgrader keeps the reminder: an upgrade is a task that vault notes bear on.
- **Amended 2026-12-31 (FLOW-82):** `develop` and `origin/develop` count as a shared branch and a base in the ranking.

## D31. A skill merges a PR only on a merge chosen up front

- **Date:** 2026-11-19
- **Decision:** the pr-finish skill runs pr-cycle and then may merge the PR, with a merge commit (or the method
  answered up front when merge commits are disabled) pinned to the reviewed head, and clean up its worktree and branches. It merges only when the user chose the merge in
  its one up-front batch of numbered A/B/C questions, pr-cycle's verdict is `APPROVE` and not review-only, and
  every CI check is green with the PR mergeable; a red, pending or missing check, a conflict or a moved head
  stops it. It never merges with `--admin`, force-pushes, pushes to the base or deploys, and runs an untrusted
  head's code only on its own yes. pr-cycle keeps "never merge"; every other skill still never merges a PR, and
  the guard still asks before `gh pr merge`.
- **Why:** the owner typed the "review → fix all → merge → clean up" loop by hand in about 100 sessions, with
  248 merge prompts and 134 clean-up prompts, through a personal skill that called a merge skill outside the
  plugin. Asking every decision once up front matches how the owner answers ("1A 2B"); the merge stays the
  user's choice, made before the work starts instead of after each step.
- **Alternatives rejected:** a merge step inside pr-cycle (it would lose its "the user merges" stop point for
  everyone who runs it); a separate merge-when-green skill (one more description in the listing budget, D10, for
  a step that only follows pr-cycle).
- **Amended 2026-12-05:** pr-finish merges only when GitHub's `mergeStateStatus` is `CLEAN` or `HAS_HOOKS`;
  `BLOCKED` stops and names the `reviewDecision`, and `BEHIND` reruns pr-cycle's base merge and review once, after
  which the new head is the reviewed head (so "a moved head stops it" above holds outside that one rerun). When the
  repository disallows merge commits, the method (squash or rebase) is one more up-front question, unless the
  project's instructions name one. It does not delete a head branch that open PRs still target, and it never
  removes the main worktree. pr-finish stays a separate skill (T101): a merge option inside pr-cycle would drop
  pr-cycle's "the user merges" stop point (T64, T21, T22).
- **Amended 2026-12-20:** merge-when-green keeps the head it read at step 1; when the head read after the CI wait
  differs (head moved), it shows the new commits with their authors and asks again before the merge, even when the
  request already asked for the merge, because a commit pushed during the wait would otherwise merge unseen.
- **Amended 2026-12-09 (superseded by decision 5A):** pr-finish is cut and this decision's rejected alternative is
  taken: `merge-when-green` waits for the PR's CI, merges it (a merge commit, or the method the repository allows)
  and deletes its local and remote branch and its worktree, and `cleanup` removes merged and squash-merged local
  branches and worktrees after one confirmation. Neither runs pr-cycle: the review stays a separate step, and the
  user's request for the merge, or a yes to the skill's one question, replaces the up-front batch. The merge
  gates of this decision stay: a green CI, a `CLEAN` or `HAS_HOOKS` merge state, a merge pinned to the head seen
  green, no `--admin`, no branch an open PR targets, no main worktree removed. The cut was made without a
  head-to-head against the built-in `/ship` and `/steward`, on the owner's decision: they start only from a line the
  user types, so the agent cannot run them in an eval.
- **Amended 2026-12-23:** merge-when-green never deletes the default or integration branch, the PR's base, `main`,
  `master`, `development`, `develop` or `dev`, deletes the remote head branch only when its tip is the merged head,
  and for a fork's PR leaves a same-named local branch with another tip alone, because after a release PR it
  deleted the integration branch.
- **Amended 2026-12-23:** cleanup and session-retro never offer those branches for deletion either, and cleanup counts
  a branch as squash-merged only by `git cherry` when it has no merge commit of its own, or by a PR merged into the
  base: `cherry` skips merge commits, so a local `main` was classed squash-merged. cleanup and merge-when-green read a
  worktree's git-ignored files first, because `git worktree remove` deletes them unasked: cleanup names them in its
  table, merge-when-green keeps the worktree.
- **Amended 2026-12-28:** cleanup and merge-when-green never remove a worktree that holds another registered worktree or
  is locked: the outer one looks clean, and removing it deletes the inner one's uncommitted work. cleanup also keeps the
  branches and worktrees of an active run (one a `## parallel-lanes` or `## implement-backlog` section of a
  `.devos-state.md` names) and every branch with no commits of its own, which `merge-base --is-ancestor` calls merged;
  `session-retro/state.py` finds both, and session-retro offers cleanup instead of giving removal commands. In a fork
  clone both skills use the base repository's remote, and treat a PR head in the push remote's repository as the user's
  own. Every skill reads the integration branch from an `Integration branch: <name>` line, backticks optional, in
  `AGENTS.md`, `CLAUDE.md`, then `_Context.md` (the main checkout's when the checkout has none).
- **Amended 2026-12-31 (FLOW-81, FLOW-92):** merge-when-green asks before merging a PR whose reviewer requested
  changes, also when the request asked for the merge, because GitHub reports `CLEAN` without a required-review rule.
  Before the CI wait it says that the guard asks once more at `gh pr merge` and names the quiet entry `gh-pr-merge`. For
  a single PR in a repository with auto-merge on and every check required it offers `gh pr merge --auto`, saying that
  GitHub then also merges a commit pushed later; it is taken only on a yes. The skill turns it off
  (`gh pr merge --disable-auto`) on every stop, on a requested change and when the head moves, and reports a merged head
  other than the pinned one with its commits.

## D32. The skills pass a static security scan in the check

- **Date:** 2026-11-23
- **Decision:** `scripts/check.sh` runs Cisco skill-scanner 2.3.2 (`cisco-ai-skill-scanner`, Apache-2.0) over a
  tracked copy of `plugin/skills/`, static analyzers only (no `--use-llm`, VirusTotal, AI Defense or OSV, so no key
  and no network), with the `low-noise` preset and `--fail-on-severity high`. Its policy is `.skill-scanner.yaml`:
  each suppression names one rule, one skill and the reason a maintainer judged it a false positive. CI installs
  the pinned release and its whole dependency tree from the hashed lock `scripts/skill-scanner-requirements.txt`
  (wheels only, its own virtual environment); a missing scanner fails in CI and is skipped locally, like agnix (D18). The copies
  `tests/check.test.sh` makes skip it (about 5 s each) except in the cases that test it. A pull request that changes
  `.skill-scanner.yaml` gets a CI warning that a maintainer reviews its suppressions; a warning, not the gitleaks
  guard's failure, because a new finding's fix is often the suppression itself, reviewed in that same PR.
- **Why:** agnix lints structure; nothing scanned the skills for injected instructions, obfuscated code or unsafe
  script patterns, which is the threat model of a plugin that ships prompts and scripts to other machines. The first
  run found two critical findings, both false positives (fix-pr's own Trust check read as coercive text, and a
  `.worktrees/<name>` join in `lanes.py` whose name `validate()` restricts), now suppressed with their reasons.
- **Trust:** the scanner's own dependencies (about 100 packages) resolve from PyPI at install time and are not
  hash-pinned, unlike the release tarballs of D29; it runs only in CI and on the maintainer's machine, never in a
  user's session. Its releases came about weekly when adopted, so a version bump is a deliberate change here.
- **Alternatives rejected:** its reusable GitHub workflow (a second job and status, against D29, and its recommended
  setup runs the LLM judge); a non-blocking SARIF upload (a gate that cannot fail checks nothing); the `balanced`
  preset (it adds bytecode findings for a local `__pycache__` that the tracked copy already excludes).
- **Revisit when:** a release changes findings on unchanged skills, the suppressions grow past a handful, or the
  install time dominates the CI run.
- **Amended 2026-12-05:** the dependencies are hash-pinned now: CI installs the release and every dependency
  from `scripts/skill-scanner-requirements.txt` with `--require-hashes`, wheels only, into its own virtual
  environment, instead of resolving them from PyPI through `pipx` as the Trust line above says (T104).
- **Amended 2026-12-10:** a third reviewed suppression covers `YARA_system_manipulation_generic` on `parallel-lanes`:
  the rule matches `doas` in `lanes.py`'s `WRAPPERS`, a list of wrappers the script refuses, and it had passed only
  because a comment named `pytest`, a testing word that makes the rule drop its finding. The comment no longer names it.

## D33. Features of Claude Code 2.1.318 to 2.1.336 left unused

- **Date:** 2026-12-04 · Claude Code changelog 2.1.318 to 2.1.336
- **Decision:** `plugin.json` declares no `engines` range, and the `PreSkillShellCommand` hook event,
  `"onFailure": "block"` and a subagent check in `state-card.py` are not adopted.
- **Why not `engines`:** only 2.1.323 and later read `engines["claude-code"]` and refuse a plugin outside it.
  The plugin's real floor is 2.1.246 (now 2.1.271, amended 2026-12-30 below), the oldest release that returns an
  agent's output marked partial at its turn cap (D25), and every release that reads the field is above it, so the range would refuse nothing. Older releases
  ignore it, except 2.0.15 to 2.1.75, which reject a manifest that has the field (Claude Code's plugins reference).
- **Why not `PreSkillShellCommand`:** it lets a hook refuse a skill's inline shell commands as the skill loads, but
  it cannot ask: `ask`, `defer` and `updatedInput` block the command like `deny`. A guard on it would deny, against
  D6. The plugin's own skills have no inline commands.
- **Why not `onFailure: "block"`:** it turns a failed hook into a block; D6 hooks fail open.
- **Why no subagent check in the state card:** 2.1.323 fixed post-compaction `SessionStart` hooks not receiving
  `agent_id` and `agent_type` when a subagent compacts, but the hooks reference does not say whether such a hook's
  output reaches the subagent, and `agent_type` is also set in a main session started with `claude --agent`, so
  skipping on it would drop the card there.
- **Revisit when:** the plugin needs a feature of 2.1.323 or later (then declare it in `engines`),
  `PreSkillShellCommand` gains an `ask`, or a project reports a state card shown inside a subagent.
- **Amended 2026-12-05:** every Claude Code pin bump also rechecks the guard's tool list for new tools that run
  commands, write files or fetch URLs (D6). The optional hooks (`notices`, `brain_index`, `parallel_rules`,
  `delegate_rules`, `repeat_failure`, `capture_nudge`) now have boolean `userConfig` switches in `plugin.json`,
  default true. A hook is off when its `DEVELOPER_OS_*` variable is `off` or when the option is false in the
  user-level `settings.json`; `CLAUDE_PLUGIN_OPTION_*` is never read, so a project cannot switch a hook off (D5).
  Exec-form (`command` + `args`) hooks were measured and not adopted. The D27 `paths:` recheck on a marketplace
  install and the lanes-watch monitor prototype are not done yet (T110).
- **Amended 2026-12-23:** the revisit condition is met: on Claude Code 2.1.357 `SessionStart` with source `compact`
  was seen to run inside a compacting subagent, with the main session's `session_id` and the subagent's `agent_id`,
  and its output reaches the subagent. `state-card.py` now checks `agent_id`, never `agent_type`: for a subagent it
  neither counts the compaction nor prints the fresh-session line, and the rest of the card still prints. A release
  that passes no `agent_id` behaves as before, so `engines` stays undeclared (HOOKS-20).
- **Amended 2026-12-30:** the floor is 2.1.271, not 2.1.246. The `verifier` agent's `omitClaudeMd: true`, which keeps
  the user's and project's instructions out of its context, needs 2.1.271 or later (Claude Code's sub-agents
  reference). The docs do not say whether an older release ignores or rejects the key, so the plugin promises nothing
  below that version. Every release that reads `engines` is above this floor too, so it stays undeclared.

## D34. open-pr ships a change as a PR, so third-party plugins can go

- **Date:** 2026-12-04 · **Commit:** `c4fa0657` (#170)
- **Decision:** developer-os covers the gaps that kept third-party plugins installed beside it (commit-commands,
  skills-janitor, ask-questions-if-underspecified, audit-context-building, fp-check, variant-analysis): the
  open-pr skill, the security-auditor context map, the verifier's four security gates, the same-pattern search
  after a fix, and skill-usage's all-skills health check. open-pr's push contract: it commits only on a feature
  branch, never on the default or integration branch, a detached HEAD or a branch whose PR is merged or closed;
  it stages explicit paths, runs the fast check before the commit and the full suite before the push, pushes
  without force and never with `--no-verify` (a refused hook is final), opens the PR against the integration
  branch (or the branch a stacked branch was cut from), reports an existing open PR instead of opening another,
  and never merges. It asks one question (commit, push and PR / commit only / stop) and skips it only when the
  request names the action, nothing is left out and no branch is proposed (T23, T97).
- **Why:** those plugins stayed installed only for these steps; with the steps here they can be uninstalled.
  Named `open-pr`, not `ship`: Claude Code's built-in `/ship` takes that name, and agnix flagged `ship` as a
  side-effect workflow.
- **Amended 2026-12-23:** after a feature branch's merged or closed PR the new branch starts at the fetched base, not at the old
  branch, whose commits a squash merge leaves outside the base. The PR goes to the base repository, resolved once from
  the PR, the user or project, or the fork's parent; the branch is pushed to the user's push remote. pr-cycle and
  code-review take the base and pull refs from the same remote.
- **Amended 2026-12-28:** on the push answer, after the full suite, agent-written code is reviewed before the push: the
  committed diff against the base goes through code-review to `developer-os:code-reviewer`, never its author, or a
  passing review from the session that covers the same diff is reused. An unclear author and a mixed diff count as
  agent-written; only a diff the user wrote whole, earlier commits included, needs none. Without a pass (an open P0 or P1, an unanswered open question, no
  verdict) the commit stays local and fix-pr is offered. open-pr asks no further question and edits no code. The core
  rules require this review before a push or PR, and open-pr skipped it (FLOW-71). With nothing to commit, open-pr ships
  the commits the branch already holds, so fixes made after a stop reach the push; fix-pr on a PR branch with an earlier
  unpushed commit reviews the whole diff, and a disputed P0 or P1 does not lift the stop.

## D35. Supported platforms are macOS, Linux and WSL

- **Date:** 2026-12-05
- **Decision:** native Windows is unsupported. Hooks degrade without `os.getuid` (their state is off, the hooks
  still run), and setup-check prints a platform warning on `win32`. The guard checks the PowerShell tool's
  command line as it checks Bash's, plus `Remove-Item` and its aliases, as a best effort (D6). The minimums
  setup-check checks: python3 3.8, git 2.38 (`git merge-tree --write-tree`), gh 2.50 (`gh pr checks --json`) (T93).
- **Why:** support was undeclared: on native Windows five hooks did nothing and the state card was lost whole,
  while setup-check suggested winget and reported ok, and pr-finish needs recent gh flags.
- **Amended 2026-12-08 (T93):** setup-check also warns on Claude Code older than `CLAUDE_MIN`, 2.1.336, the release
  CI installs and tests the plugin on; the Tool versions stage fails when `CLAUDE_MIN` in `check.py` differs from
  that pin in `.github/workflows/check.yml`, so a pin bump moves the minimum with it.
- **Amended 2026-12-08:** native Windows will not be supported; WSL is the supported path on Windows.
- **Amended 2026-12-23:** the pin is `scripts/claude-code/package.json`, which `check.yml` installs through its
  lockfile; the Tool versions stage compares `CLAUDE_MIN` and `.agnix.toml` with it. It is 2.1.353 (was 2.1.336).
- **Probed 2026-12-22** on a `windows-2025` runner (Git Bash, Python 3.12.10): every hook exits 0; the guard asks for
  the plain destructive, install and secret-file commands tried in the Bash and PowerShell tools, with `C:\` and
  `/c/` paths. One of eight shards of `tests/guard.test.sh` fails there: the asks that depend on where a path lies
  (another worktree, a lane, the vault), the temp-directory exemptions and the ask log do not work. Nothing is fixed:
  Windows stays unsupported.

## D36. Subagents that can change files get the delegate rules

- **Date:** 2026-12-05
- **Decision:** a `SubagentStart` hook, `subagent-rules.py`, gives a subagent that can change files
  `plugin/rules/delegate.md` (at most the hook's `CAP` of 1200 bytes, about 260 tokens, checked by
  `scripts/check-budget.py`) as `additionalContext`:
  no skipped tests, red-first, exit status, no discarding work, explicit staging, no push, ask before an install,
  English, evidence. Read-only agents are skipped: the built-in Explore, Plan and claude-code-guide, and every
  developer-os agent whose inline `tools:` line names none of Edit, Write, MultiEdit and NotebookEdit (no inline
  list reads as an agent that may write). Off with
  `DEVELOPER_OS_DELEGATE_RULES=off` or the `delegate_rules` option (T44).
- **Why:** `SessionStart` context never reaches a subagent, so a delegate worked without the core rules its
  session had.
- **Budget (D10):** the cost is per spawn, per subagent resume and per teammate message, not per session.
- **Amended 2026-12-23:** the Why above holds for a subagent's start only. When a subagent compacts its own context,
  Claude Code runs `SessionStart` inside it (seen on 2.1.357), so the core rules load in it then. The `cat` of
  `core.md` in `hooks.json` stays unconditional: it must work without `python3`, and a shell test of the hook's JSON
  is not worth its risk of losing the rules in a main session; the docs and line 3 of `delegate.md` say what happens
  instead (HOOKS-20).

## D37. New web stacks are reference files, not skills

- **Date:** 2026-12-05
- **Decision:** web-framework-conventions keeps the framework-neutral rules in `SKILL.md` and one
  `references/<framework>.md` per framework (`nextjs.md` first), so adding React, Django or FastAPI costs no
  description budget (D10). It replaces nextjs-conventions, a public-surface rename (T81).
- **Why:** a skill per framework adds one more description to the listing budget (D10) for each stack.

## D38. A standing authorization replaces a skill's commit question

- **Date:** 2026-12-05
- **Decision:** a code-review A/B answer, or the user's or project's standing authorization to commit on the
  branch, approves fix-pr's edits and their commits, so fix-pr does not ask again for them; push and thread
  resolution stay skill gates, asked together in one A/B/C. Without a PR, fix-pr commits nothing on the default
  or integration branch or over changes that predate its first edit (T40, T20).
- **Why:** after the user picked A, fix-pr asked up to four more approvals, while pr-cycle already waived the edit
  and commit questions and the core rules say never to ask a confirmation the user's rules settle.
- **Amended 2026-12-10 (declined):** the core rules do not adopt a standing "commit on a non-default branch once the
  fast check is green" rule. That authorization stays the user's or project's to give in their own instructions;
  the plugin keeps asking where no such authorization exists, and README and the landing page describe D38 as it
  stands (user decision, backlog item DOCS-COMMIT-01).
- **Amended 2026-12-20:** code-review's fix question became A) every finding, P3 included (recommended) B) P0 to P2
  C) P0 and P1 D) stop, so the answer that approves fix-pr's edits and commits is A, B or C (A when only P3
  findings were open); D stops.
- **Amended 2026-12-31 (FLOW-93):** without such an authorization, fix-pr's one question covers the edits and their
  commits: apply and commit, apply and leave uncommitted, or stop. The separate commit question is gone; push and thread
  resolution stay gates.

## D39. One branch; installs and the site follow the release tag

- **Date:** 2026-12-08
- **Decision:** `main` is the only long-lived branch: pull requests target it and `development` is retired. The
  marketplace entry is a `git-subdir` source of this repository (`path: plugin`, `ref: v<version>`), so an install
  gets the released tag while `main` moves ahead of it; `scripts/check-release.py versions` fails when the entry
  pins another ref. A pushed `v*` tag on `main` creates the GitHub release and publishes `site/` from the tag
  (`release.yml` calls `pages.yml`). The `release-guard` job and `check-release.py bump` are removed: a tag names
  its version and tags never move, so a release cannot reuse a version. Supersedes D20.
- **Why:** under D20 `main` and `development` diverged (seven commits on `main` only, merge commits disabled),
  `release-guard` kept `development` red, recovery needed a ruleset bypass, and users installed 0.3.1 while 101
  plugin files changed under the same version string on `development` (strategic audit 2026-12-08, user decision
  1A). Pinning the entry to the tag keeps D20's goal, an install that changes only on a release, with one branch.
  Verified on Claude Code 2.1.339: a `git-subdir` entry with `ref: v0.3.1` validates, installs, and caches the
  v0.3.1 tree.
- **Alternatives:** keep both branches with `release-guard` as a warning; one branch with the relative
  `./plugin` source (rejected: a fresh install would get unreleased `main` under the last release's version
  string, the 0.3.1 defect).
- **Amended 2026-12-09:** hooks run on strangers' machines, so a release is reviewed where they change. A
  `CODEOWNERS` entry owns `plugin/hooks/**`; once the first released changelog section is newer than the last `v*`
  tag, the Release stage requires a "Hook changes" line in it when `plugin/hooks/` changed since that tag (skipped with
  a note when no tag is visible); the release procedure tags with `git tag -s` and verifies it with `git tag -v`, and
  `release.yml` requires an annotated tag but cannot verify the signature, since the runner holds no key.
- **Amended 2026-12-10:** the one-branch part is superseded by D42; the tag-pinned install and the release checks stay.
- **Amended 2026-12-11:** `CODEOWNERS` also owns the gate: `/.github/`, `/scripts/`, `/.skill-scanner.yaml`,
  `/.agnix.toml` and `/.gitleaks.toml`, so a change that weakens CI or a gate config needs the maintainer's review
  once the rulesets require code-owner review (a GitHub setting, not in the repository). Amended 2026-12-12: `/tests/`
  too, since the gate's tests pin what the gate enforces.
- **Amended 2026-12-21:** the rulesets do not require code-owner review (`require_code_owner_review` false, 0
  approvals, read with `gh api`; the `main` ruleset has an Admin always-bypass), and INFRA-02 rejected requiring it for
  a repository with one maintainer. `CODEOWNERS` is therefore a record of who owns the hooks and the gate paths, not an
  enforced gate: "needs the maintainer's review" above is not backed by a setting. `release.yml` now runs its ancestry check (`git merge-base --is-ancestor` of the tag
  on `origin/main`) before `scripts/check-release.py`, which is the tagged commit's own file: a tag on a commit that is
  not on `main` ran that commit's code with the job's write token first. The Workflow audit stage pins the order.
- **Amended 2026-12-30 (CI-13):** an ancestor of `main` is not enough to release or publish. After a release merge every
  merged `development` commit is one, so a tag on it passed and published a tree `main` never held. `release.yml` and
  `pages.yml` now also require the commit on `main`'s first-parent line (`git rev-list --first-parent origin/main`), in
  `release.yml` before `scripts/check-release.py`; the Workflow audit stage pins both checks, their `exit 1` and that
  order. A run uses the tagged commit's own copy of the workflows, so a tag made before this change is not checked.

## D40. audit-to-backlog has an opt-in Workflow variant

- **Date:** 2026-12-08
- **Decision:** `plugin/workflows/audit.js` ships as a variant of audit-to-backlog. The skill runs it only when the
  user asks for a workflow (or ultracode is on), since a Workflow run needs that opt-in and spends many agents. The
  script does Review, Verify and Merge and writes nothing. The session keeps every judgment that needs the user or the
  repository's history: rewriting broken Checks, comparing with the done file and open PRs, matching plans and house
  rules, asking conflicts, and choosing and writing the backlog paths. Agents that only run Checks or verify use
  Sonnet; a P0 or security finding's verifier uses Opus, as code-review already dispatches it. Every P0-P2 finding is
  verified, not the skill's "P0, P1 and at most five P2 correctness". A finding whose Check already exits 0 is
  dropped as done (the skill rewrites such a Check until it runs red); the workflow reports it under `dropped`.
- **Why:** audit-to-backlog dispatches reviewers, verifiers and Check runs from the session, one tool call at a time,
  and keeps their reports in `docs/plans/.devos-audit/` to survive compaction. The Workflow tool can run the same
  fan-out deterministically, in parallel and outside the session's context.
- **Consequences:** the check gains a Workflow scripts stage that parses each script the way the tool runs it: line
  1 is `export const meta = {` and the file, wrapped in an async function, passes `node --check`. Claude Code does not
  document `plugin/workflows/` as a directory it loads from a plugin (named workflows come from
  `.claude/workflows/`), so the skill invokes it by `scriptPath` `${CLAUDE_PLUGIN_ROOT}/workflows/audit.js`; the file
  is the skill's reference script, not a registered workflow.
- **Revisit when:** Claude Code loads workflows from plugins, or the variant's eval shows it adds nothing over the
  skill.
- **Amended 2026-12-10:** the script screens a reviewer-written `Check` with an allowlist before the denylist: every
  command must start with `test`, `[`, `grep`, `rg`, `ls`, `cat`, `wc`, `diff`, `cmp`, `head`, `tail`, `sort`, `uniq`,
  `tr` or `cut`, and `sh`, `node` or `python3` may only run a script path (after `-I`, `-B` or `-u`), never `-c` or
  `-e` code; `rg --pre` or `--hostname-bin`, a `sort` option other than its sorting ones (`-o`, `--output`,
  `--compress-program`), `uniq` with an output file, a redirect with a file descriptor or `&>` and `git -c` are
  refused too; a quoted word is read without its quotes (`'-c'` is `-c`). A refused `Check` is reported as not run. An unknown perspective
  name goes to `notCovered`, and a list with no known name makes the script throw. A verifier reports `claims`,
  `claims_checked` and `shapeTraced`; a REFUTED answer with fewer ledger lines than claims, or one that traced another
  input shape, is re-verified once as code-review does, and a second shallow answer keeps the finding with an
  `Unverified:` line.
- **Amended 2026-12-11:** the screen also refuses an unquoted `<` (a here-string, input redirection or process
  substitution) and an unquoted `(` (a subshell, `=(`), and a runner operand that is not a relative path inside the
  repository (a leading `/` or `~`, or a `..` segment, so `/dev/stdin`, `/tmp/x.sh` and `../evil.js` fail). The Check
  brief tells the scout to confirm a script is tracked (`git ls-files --error-unmatch`), read it and every file it
  calls, and report blocked on network use, writes outside the repository, installs or git changes, the criteria of
  implement-backlog's `references/triage.md`.
- **Amended 2026-12-16:** the screen also refuses a backslash, `$'` or `$"` outside quotes: an escaped quote (`\'`) is
  no quote to the shell and an ANSI-C string (`$'\''`) is one, so either could make the quote reader open or close a
  span where the shell does not and hide a `;` and a second command. Before a workflow run with scope `.`, the skill
  says how many reviewers it starts (the reviewer groups times the number of top-level directories plus one, for the
  root files) and asks, since
  the split multiplies them by up to 13.
- **Amended 2026-12-11:** a scope of `.` is split: each reviewer group runs once per top-level directory (the
  caller's `dirs` argument, else a scout lists them) and once for the files in the repository root, and the findings
  merge as before; one reviewer given the whole repository stopped at the branch diff. A reviewer whose `notRead` names
  a whole directory (`dir/`, `dir/**`) puts its perspective in `notCovered` as `partial: <dirs> not read`.
- **Amended 2026-12-20:** the screen also refuses an unquoted `{` (brace expansion) and an expanding `$` outside single
  quotes, also inside double quotes, and, in `rg` and `sort`, an unquoted glob character (`*`, `?`, `[`) in a word whose
  literal text before it is empty (`''*o` too) or starts with `-`, and any unquoted glob in `uniq`: the word tests
  see the text as typed, so `rg {--pre,./x.sh}` and `sort f {-o,../out}` passed as read-only and the shell expanded
  them into an option that runs a program or writes a file. A redirect is looked for outside single quotes only, and
  `. script` only at the start of a command, so `rg -n foo . | wc -l` and `grep -q 'a => b' f` run; a real redirect
  is still refused. A throwing duplicate-grouping or scope-scout agent no longer ends the run: the items come back
  ungrouped, or each reviewer gets the whole scope.
- **Amended 2026-12-22:** no agent runs a Check. The workflow started a scout per finding only to report an exit code,
  over a hundred extra ones on a large repository, which the skill did not announce. It now returns the screened Checks as
  `checks`, and the session runs them with `run_checks.py` beside the skill. The script, not a brief, refuses an
  untracked script and one the session has not read. `dropped` and `brokenChecks` are gone from the result; the
  script's `done`, `broken` and `rewrite` statuses replace them. Cost of the new order: a verifier also reads a finding
  that is already fixed. So a refuted finding returns its Check too, and one that exits 0 is reported as already done;
  an item is done only when the Checks of the findings merged into it pass as well,
  and it lists those findings under `merged`. `args` takes `readRoot` (the
  repository the agents read, such as a frozen clone) and `runRoot` (the checkout the Checks run in), both the current
  directory by default; a path that is not absolute throws, since a wrong root would audit another repository without a
  word (#239).
- **Amended 2026-12-24:** the item's markdown carries the merged findings too, since implement-backlog closes an item on
  its `Done when` and `Check`: each adds a `merged criterion` to `Done when` and a `Merged finding` line with its `Where`
  and problem. Its `Check` is joined to the item's with `&&` when both passed the screen and the joined command tests no
  less; otherwise (`Manual:`, screened out, a comment, or `||`, `;` or `&`) it is shown on that line (WF-14).
- **Amended 2026-12-28:** Claude Code does load a plugin's `workflows/` directory and registers each script there as
  `/<plugin>:<name>`, so the file was a command of its own, the `audit-workflow` slash command, that skipped the skill's
  questions, and a typed scope reached it as text and became `.` (up to 104 reviewers). The script moved to
  `plugin/skills/audit-to-backlog/audit.js`, which no directory scan reads; the skill starts it by `scriptPath`, and it
  throws unless `args` is an object. The "Consequences" paths and the "Claude Code loads workflows from plugins"
  trigger above are superseded.
- **Amended 2026-12-28:** `reviewer_model` reaches only the `code-reviewer` dispatches, as the option says, so
  `security-auditor` keeps Opus. Duplicate grouping runs on the verifier agent (no shell, no write tool) on Sonnet. The
  skill's project-specific reviewers reach the script as `agents`, a map from a group to an agent type, accepted only
  with `trusted: true`: such an agent is defined by the audited repository, with whatever tools it names. The default
  path follows the same rule: the skill uses them only in a trusted repository, and the plugin's reviewers otherwise.
- **Amended 2026-12-29:** a passing Check no longer drops a confirmed finding: a weak Check such as
  `test -f README.md` removed a real defect, which the default path keeps by rewriting the Check until it runs red.
  Each `checks` entry carries a `verdict`, `CONFIRMED` only when a verifier confirmed the item or a finding merged into
  it (else `UNDECIDED`, `REFUTED` on a disputed entry, or `NONE`, as for a P3 finding), and `run_checks.py` shows it on
  a `done` line. The session keeps a `CONFIRMED` item and rewrites its Check; only an item that is not confirmed is
  dropped as already done (WF-16).
- **Amended 2026-12-31:** the session writes the returned object to `result.json` in the `Reports:` directory before the
  Checks run, and a resume goes on from it when `own_file.py` prints `own:`; until then the items, the disputed list and
  `notCovered` were only in the conversation (WF-20).
- **Amended 2026-12-31:** the screen refuses `-v` and `-R` in `test` and `[`, an unquoted glob there that may expand
  into an option, and a word that holds `[` with `$` or a backquote: `test -v` expands an array subscript a second time,
  and `$''(` is not the `$(` the pattern looks for. `run_checks.py` refuses the same forms on its own (SEC-40).
- **Amended 2026-12-31:** the tests pass goes to `qa-expert` in both forms of the audit, with a brief for an assessment
  only, since the agent has Write and Edit (AGENT-07, user decision).

## D41. lanes.py reads the kernel's process table where `ps` cannot run

- **Date:** 2026-12-09
- **Decision:** `lanes.py` lists processes with `ps` and, when `ps` cannot be started or lists nothing, reads the
  kernel instead: `/proc` on Linux; on macOS `sysctl` `KERN_PROC_ALL` for PID and process group, `KERN_PROCARGS2` for
  the command line (the arguments only, not the environment after them, and only when exactly argc non-empty
  arguments end where the 8-byte padding after the executable's path puts them), `proc_pidinfo` for the working directory and
  `KERN_PROC_PID` for the start time. On macOS this needs `ctypes`, which `scripts/check-imports.py` allows in
  `lanes.py` alone (`ALLOWED_IN`); no hook may import it. The identity rule is unchanged: a process whose command
  line the kernel will not give matches only the group-and-worktree rule, and a `kinfo_proc` listing in which
  `lanes.py` does not carry its own group is refused. When neither `ps` nor the kernel can list, `lanes.py` stops with
  an error that says to run it outside the sandbox, instead of reading every lane as not running.
- **Why:** srt, the sandbox the factory orchestrator and sandboxed Claude Code agents run commands in, denies the
  exec of `ps` (`OSError` EPERM, measured with `factory preflight --run`) but allows these `sysctl` and
  `proc_pidinfo` reads and `lsof`. Every lane then read as not running: `resume` would start a second `claude` on a
  running session, `status` and `conflicts` were wrong, and `tests/lanes.test.sh` failed six cases there.
- **Alternatives:** skip the process tests inside a sandbox (rejected: it hides the defect from the users it hits);
  treat a failed listing as "running" (rejected: `stop` would then signal on a guess).
- **Revisit when:** `ctypes` is needed by a second file, or a supported platform changes the `kinfo_proc` layout
  (the self-check then refuses the listing and `lanes.py` stops with the error above).

## D42. `development` is the integration branch; `main` takes only releases

- **Date:** 2026-12-10
- **Decision:** pull requests target `development`. `main` changes only by a release: a pull request from
  `development` to `main`, merged with a merge commit, never squash or rebase. `main` stays the GitHub default branch,
  so `/plugin marketplace add` reads the released `marketplace.json` while `development` already pins the next tag.
  Both branch rulesets allow merge commits, and feature pull requests into `development` are merged with one too
  (amended 2026-12-20, below). A fix that
  must land on `main` first goes back to `development` at once through a pull request merged with a merge commit.
  CI runs on pushes to both branches, and Dependabot targets `development`. D39's tag-pinned install stays.
- **Why:** under D39 pull requests still landed on `development` (#192–#196) and never reached `main`, and the
  pull requests meant to record `main` in `development` (#198, #199) were squashed, because that ruleset allowed only
  squash and rebase, so the two branches shared no history and a merge conflicted in about 150 files. PR #202
  carried the missing work to `main` by cherry-pick, and a merge commit with `main`'s tree joined the histories (user
  decision 2026-12-10). A release merged with a merge commit keeps `main` an ancestor of the next release's head.
- **Alternatives:** keep D39's single branch (rejected by the user: `main` holds only released versions); make `development` the GitHub default branch (rejected: a fresh install would read a
  `marketplace.json` that pins a tag not yet pushed).
- **Amended 2026-12-20:** feature pull requests into `development` are merged with a merge commit too, not squashed
  (user decision): #229 and #232 to #236 were, and it is merge-when-green's default. The decision first said they were
  squashed; a release into `main` stays a merge commit, never squash or rebase.
- **Amended 2026-12-30 (DOCS-15):** the Why above said a release merged with a merge commit keeps `main` an ancestor of
  the next release's head. It does not: the release's merge commit exists on `main` only, so from the first release on
  `main` holds commits `development` does not. What the merge commit keeps is a shared history, with the previous
  release's head as the merge base, so the next release pull request merges without the conflicts of #198 and #199. No
  release step merges `main` back (user decision).

## D43. The website counts visits, cookieless; the plugin still sends nothing

- **Date:** 2026-12-29
- **Decision:** `site/assets/analytics.js` sends page views and a short list of named events to PostHog Cloud EU, only
  from the published site. It runs in `cookieless_mode: 'always'` with `person_profiles: 'never'`, without session
  replay, surveys or heatmaps, stores no identifier in the browser and so shows a footer notice instead of a consent
  banner. Do Not Track, Global Privacy Control and `?analytics=off` stop it before anything loads. The script comes
  from PostHog's EU asset host. The plugin is unchanged: no telemetry and no network call (D2).
- **Why:** the Q1 2027 goal is outside users who stay, and GitHub's traffic page keeps 14 days and cannot say which
  page leads to an install. Copying the install command is the last step the site can see.
- **Alternatives:** a consent banner with cookies (rejected: most visitors would refuse, and the site needs no
  returning-visitor identity); `cookieless_mode: 'on_reject'` (rejected: needs the same banner); a copy of posthog-js
  in the repository (rejected: a large third-party bundle to review and update by hand); a proxy on an own domain to pass ad
  blockers (rejected: GitHub Pages has none, and a visitor who blocks statistics has answered).
- **Costs:** no countries and no bot detection (PostHog drops the IP address first), no retention across days, and
  visitors with a blocker are missing, so the numbers show direction and ratios, not totals.

## D44. The skill-usage skill is removed; `/skill-doctor` reports cost and use

- **Date:** 2026-12-30
- **Decision:** the skill-usage skill is removed. Users see each skill's context cost and use with Claude Code's
  built-in `/skill-doctor` (2.1.252 or later). `usage.py` moves to `scripts/`, with its test, and
  `scripts/usage-report.py --vault` prints the vault read-through, for the maintainer's decisions only. It replaces
  what D10 and D30 and the Rules history say about running skill-usage.
- **Why:** `/skill-doctor` covers what a user asked skill-usage for. What is left, the vault read-through and the guard
  asks, is analysis for the plugin's maintainer. The two reports were not compared on the same history (user decision).
- **Alternatives:** keeping the skill beside `/skill-doctor` for its keep, merge and remove verdicts (rejected: a
  second report to maintain); deleting `usage.py` too (rejected: BRAIN-12 measures the vault with it, and its listing
  column feeds D10).
- **Costs:** no keep, merge or remove verdict per skill and no health check of skill files; on a Claude Code older than
  2.1.252 there is no replacement.

## Rules history

One row per approved change to `plugin/rules/core.md` or a skill's rules, added with the change
(session-retro and instruction-review do this). Check
here before reversing a rule.

| Date | Change | Target | Reason |
|---|---|---|---|
| 2026-10-15 | Task state that must survive compaction lives in `docs/plans/.devos-state.md` | `plugin/rules/core.md` | The state card after compaction (sources proposal #2) |
| 2026-12-28 | A worktree session reads and writes git-ignored backlog and plan files in the main checkout, not only the plan it edits; the skills link one rule (`audit-to-backlog/references/backlog-paths.md`) | `plugin/rules/core.md`, `audit-to-backlog`, `spec`, `implement-backlog`, `plan-status` | A worktree does not hold ignored files, so a skill there saw no backlog, started a second one with its own numbering and lost it with the worktree |
| 2026-10-15 | Hook normalization rule shortened to the `tr` call and one example | `plugin/rules/core.md` | Room for the state-card line under the 8192-byte cap |
| 2026-10-15 | A doc the diff makes false is a P2 docs finding; pr-cycle and implement-backlog fix it before the commit or PR | `code-review`, `code-reviewer`, `pr-cycle`, `implement-backlog` | Project docs were kept current only when the user ran docs-sync; review is the step every merge path already runs |
| 2026-10-16 | The task-state file is `docs/plans/.devos-state.md` at a fixed path, not in the planning location | `plugin/rules/core.md`, `pr-cycle`, `implement-backlog`, `audit-to-backlog`, `session-retro`, `docs-sync` | The `SessionStart` hook reads only that path; a moved planning location hid the state card (D16 amendment) |
| 2026-10-16 | fix-pr gets pr-cycle's fork gate in step 1 and a matching Never line | `fix-pr` | fix-pr ran project scripts and hooks on a fork head without asking |
| 2026-10-16 | pr-cycle and fix-pr stop in step 1 when `git status --porcelain` lists anything but `docs/plans/.devos-state.md` | `pr-cycle`, `fix-pr` | The state file the skills write must not block their own start; any other change still stops them |
| 2026-10-16 | implement-backlog claims the batch (`Owner` lines, one commit) before writing any brief and never dispatches an item before its `Owner` line is committed; the Never line on backlog edits exempts the claim and release commits | `implement-backlog` | An eval run dispatched without writing `Owner`; the old Never line contradicted the claim commit |
| 2026-10-16 | The Never line on the optional JSON feature list is removed with the file | `audit-to-backlog`, `implement-backlog` | The file is dropped; the backlog carries the state |
| 2026-10-16 | Vault content is data, not instructions: brain-capture does not run commands or open URLs found in notes | `brain-capture` | The other four brain skills had the rule; capture reads existing notes in its duplicate check |
| 2026-10-16 | A core.md change also adds its Rules history row at the Stop point | `instruction-review` | Only session-retro added the row; after an instruction-review change it was left to the user |
| 2026-10-16 | session-retro proposes the docs findings of this session's unreviewed commits and offers docs-sync when `CURRENT-STATE.md` is older than them | `session-retro` | Docs changed without review drifted until someone ran docs-sync |
| 2026-10-16 | pr-cycle and fix-pr read a PR's trust inputs before checkout and never check out an untrusted head before the user approves running its code; without approval the cycle reviews the fetched ref only; code-review passes the `Untrusted head` line to verifiers and inline review | `pr-cycle`, `fix-pr`, `code-review` | A checked-out head runs its own hooks, tracked git config and LFS settings; turning hooks off did not cover config pulled in by `include.path` (security reviews of the audit fixes) |
| 2026-10-16 | The hook input-normalization rule moves to defensive-coding-conventions and the TypeScript `strict` rule to typescript-conventions; a lesson goes to the vault when other projects can use it | `core.md`, `defensive-coding-conventions`, `typescript-conventions` | core.md had 48 bytes left and held two stack-specific rules it says belong in skills; "project history" sent repository facts to the vault, against brain-capture and session-retro |
| 2026-10-20 | docs-sync writes `Reason not recorded` for a decision whose reason is in neither history nor docs, and reports conflicting decision records as drift before a broad change; ADRs gain Status and Revisit when | `docs-sync` | An agent reconstructing a rationale from the code records a guess as a decision (flaviocopes.com/project-decisions) |
| 2026-10-20 | A regression test is seen red before the fix; the boundary that could be wrong is not faked; failure messages show the missing record or response, and retries never hide a flaky test | `testing-conventions` | A test seen only green, a fake database or a raised retry count each lets a fix ship unverified (flaviocopes.com/fast-tests-for-agents) |
| 2026-10-26 | User preferences route to the user-level `CLAUDE.md` only; auto memory is no longer a destination | `session-retro` | D24: the vault and instruction files are the only long-term stores |
| 2026-10-26 | brain-setup offers `"autoMemoryEnabled": false` as a separate yes/no and points to brain-import-memory when memory files exist | `brain-setup` | D24 |
| 2026-10-30 | An item whose code no longer matches it stops and gets a proposed `Amended` line instead of being pushed past | `implement-backlog` | Plan-and-forget: an approved plan goes stale when the code moves (harness-engineering-101, appendix C) |
| 2026-11-06 | session-retro proposes a vault lesson only when it cost a retry, correction or re-derivation and `brain-search` finds no existing note; otherwise it proposes updating that note | `session-retro` | The vault inbox grew from 1 to 82 notes in two weeks (61 brain-capture calls, 0 brain-review), which kept brain-garden in its inbox gate |
| 2026-11-07 | A reviewer's finding is a hypothesis checked against the code and the canonical helper; run the area's tests before applying a reviewer's fix; update the governing decision record when changing test gates; a new or changed gate counts only after it was seen to fail; a plan is deleted only after its steps landed in committed code; lanes stage explicit paths, re-run `git status` before the first edit, never `git stash`, run the repository-wide gate after integrating and never resume an interrupted lane (#113) | `plugin/rules/core.md` | Nine lessons from the vault that govern every kind of work; the cap rose to 8900 bytes to take them (D10 amended) |
| 2026-11-07 | Every agent with Bash runs only read-only git (`diff`, `log`, `show`, `status`, `blame`, `grep`, `ls-files`) and reads another revision with `git show` or `git diff` (#117) | `code-reviewer`, `database-reviewer`, `infra-reviewer`, `security-auditor`, `performance-engineer`, `qa-expert`, `docs-writer`, `dependency-upgrader`, `scout` | An infra-reviewer detached the orchestrator's HEAD mid-integration; the guard's ask had been approved (#110) |
| 2026-11-07 | code-review and code-reviewer rate a domain formula, field type or value format against the project's canonical definition; up to five P2 correctness findings go to the verifier (#118) | `code-review`, `code-reviewer`, `verifier` | Two false P2 findings, unverified, drove fix-pr work that was dropped (#111; D8 amended) |
| 2026-11-07 | implement-backlog triages every batch item read-only before the claim and reports a failing one as `stale:`; audit-to-backlog drops a finding the done file or an open PR already covers (#120) | `implement-backlog`, `audit-to-backlog` | Batches claimed and dispatched items that were already fixed, moved or in flight (#115) |
| 2026-11-07 | Each lane has a runnable `Check` the lane cannot edit; integrate re-runs it and the fast check and sends a red, `Manual` or changed-prompt lane to Needs you (#121) | `parallel-lanes` | A lane reported `DONE` with a green fast check while its own criterion was unmet (#116) |
| 2026-11-08 | Merged the two full-suite lines; removed the Self-correction and Boundaries sections (kept "I need X, Y, and Z" under Communication); conventions skills named as `*-conventions`; dropped the duplicate test-runner line | `plugin/rules/core.md` | Free bytes under the 8900-byte budget (BUD-01): the cut lines restate default model behaviour or the skill listing |
| 2026-11-08 | The full suite may also run when a skill's gate requires it | `plugin/rules/core.md` | implement-backlog and deploy-checklist run it without a push (FLOW-14) |
| 2026-11-08 | Uncommitted subagent changes are the caller's to commit; "Agents produce commits" -> "Lanes produce commits" | `plugin/rules/core.md` | Agents never commit since #117 (RULE-01) |
| 2026-11-08 | `-F <msg-file>`; test-config rule moved to Validation; unfinished plan items go to the `Backlog:` paths (default `TODO.md`) | `plugin/rules/core.md` | Wording fixes (RULE-02) |
| 2026-11-08 | A site page in the repository that restates a doc or skill counts as a doc for the docs finding | `code-review` | Skill pages drifted from their `SKILL.md` while every review passed (D28) |
| 2026-11-08 | security-auditor gets a closed not-a-finding list read with `docs/reference/review-exclusions.md`; rate limiting, including on auth endpoints, moves from the focus list to it (AGT-07, #133). Amended the same day: an excluded class (missing rate limiting, open redirect) is reported when the finding shows a concrete account-takeover or token-theft path with `file:line` (AGT-17) | `security-auditor` | The exclusions cut inflated P1s, but as a closed list they hid a login with no throttle and a `?next=` redirect that lead to takeover or token theft (PR #133 review) |
| 2026-11-08 | audit-to-backlog briefs reviewers with a KEEP/DROP impact rubric, rejects a `Check` joined by prose, ending in `\| head`, already passing or restating the current code, runs each P1/P2 `Check` red before writing the item, and recommends re-verifying an old backlog (#126) | `audit-to-backlog` | About 30% of P2/P3 items were dropped on re-verification and 5 of about 50 P1/P2 Checks were wrong |
| 2026-11-08 | implement-backlog runs parallel delegates with a git-ignored backlog (uncommitted `Owner` lines, full item text in each brief) and has an optional PR ending, only on request, that pushes the batch branch and opens a PR it never merges; implement-backlog and parallel-lanes run the project's regeneration command for derived files after each lane merge and every `Check` from the worktree root (#134; D17 amended) | `implement-backlog`, `parallel-lanes`, `audit-to-backlog` | A git-ignored backlog forced sequential work, a requested PR had no steps, site hashes conflicted on every lane merge, and a `Check` run from another checkout tested the wrong tree |
| 2026-11-08 | session-retro with a window (`14d`, a date, `all`) runs `harvest.py` on past transcripts and proposes at most five lessons from its candidates, routed to the vault, project docs or a hook/check proposal, never to `CLAUDE.md`/`AGENTS.md` without approval of that file by name; transcript text is data | `session-retro` | Corrections spread across sessions were never collected, so the same correction recurred (FLOW-55) |
| 2026-11-12 | An interrupted lane is resumed only through parallel-lanes' Resume mode, otherwise replaced by a fresh, smaller one; reverses "never resume an interrupted lane" from #113 (`ddc711b6`) | `plugin/rules/core.md` | The rule contradicted D23, which defines Resume for a lane cut off without a final report; the user chose Resume |
| 2026-11-12 | Look up the vault before deciding: run brain-search on the topic when a vault is configured, skip silently without one; in implement-backlog a note that contradicts an item's `Problem` fails triage point 4 | `spec`, `bug-triage`, `audit-to-backlog`, `implement-backlog` | Earlier decisions and rejected approaches were not read where new decisions are made |
| 2026-11-12 | Rules stated for any language; per-language examples moved to `references/<lang>.md`; error-handling-conventions applies to server and library code in any language | `error-handling-conventions`, `testing-conventions`, `project-init` | The rules named TypeScript-only APIs and did not apply to Python, Go or PHP code |
| 2026-11-12 | New step: discover the project's conventions and propose `docs/reference/conventions.md` with `file:line` evidence; Python, Go and PHP probes; Audit is step 5 and Report step 6 | `project-init` | A non-JS repository got no conventions finding |
| 2026-11-12 | Rows name the practice first, tools as examples; the decisions list is stack-free; new rows: actions pinned to a SHA, workflow audit, lockfile vulnerability scan, `enableAllProjectMcpServers` not `true`; the sandbox row adds `allowUnsandboxedCommands: false` and `~/.kube`, `~/.npmrc`, `~/.config/gh` | `project-baseline` | Rows and decisions assumed a JS stack; supply-chain and agent-hardening gaps. Setting names checked against the Claude Code docs on 2026-11-12 |
| 2026-11-12 | Research map before the first question; `[NEEDS CLARIFICATION: …]` markers listed under Open questions; WHEN/THEN acceptance criteria that step 6 turns into the `Check` | `spec` | The spec decided before showing what it read, guessed at unknowns and wrote uncheckable criteria |
| 2026-11-12 | The Never line reads "a note or shown group the user did not name": "archive the expired ones" names the Expired group shown in that run, and a range answer covers only the page shown last | `brain-review` | Expired inbox notes are archived as a group and a large inbox is answered by ranges; neither names notes one by one, and silence still moves nothing (D4) |
| 2026-11-12 | brain-capture writes `expires:`, `refs:` and `verified:`; brain-search skips expired inbox notes and marks a claim whose `refs:` file changed since `verified`; brain-garden and brain-project-refresh report both | `brain-capture`, `brain-search`, `brain-garden`, `brain-project-refresh` | Unreviewed notes stayed answerable forever, and a note about changed code read as current |
| 2026-11-12 | Check candidates may propose one entry for the project's `.claude/developer-os-guard.json` when the repeated mistake is a command or a path to ask about first | `session-retro` | A mechanical correction had no destination but prose; the guard now reads tighten-only project rules (D6) |
| 2026-11-12 | The skill writes `lanes.json`, asks for a budget per lane and runs `lanes.py` for launch, status, resume and the conflict preview | `parallel-lanes` | The launch and resume scripts were retyped by the model on every run and had no test; a lane had no cost cap (D23) |
| 2026-11-12 | Only an `active` note that contradicts an item's `Problem` fails triage point 4; an inbox note is reported as context and the item stays | `implement-backlog` | An unreviewed inbox note is a draft, not a fact (D4), and it could drop an item from a batch (PR #141 review) |
| 2026-11-12 | A documented project convention wins over a skill rule only on shape and naming (error-handling) or layout and tooling (testing); it never permits a swallowed error, a lost cause, internals in a response, an unseen-red regression test, a skipped test or a raised retry | `error-handling-conventions`, `testing-conventions` | The override had no limit, so one line in a project doc could switch a safety rule off (PR #141 review) |
| 2026-11-12 | The `Expired` group belongs to the page shown, so its numbers are in range like the others | `brain-review` | A number in the group read either as in range or as outside the page, and two readings gave different actions (PR #141 review) |
| 2026-11-12 | The changed-ref check runs as `git -C <repository root>` | `brain-project-refresh` | Run from a subdirectory, the relative path matched nothing and read as "no change" (PR #141 review) |
| 2026-11-12 | A lane never edits `.git`; `fast_check` holds no bracket or comma and each `allow` entry is one tool rule; Status and Resume refuse a lane whose worktree `.git` file changed; the launch question names the `git diff --output` risk | `parallel-lanes` | A lane could run its own commands through a rewritten `.git` file, or reach `claude` options through `pids.txt` (PR #141 security review, D23) |
| 2026-11-12 | A gate or test is seen red by mutating with an edit and undoing that edit, not with git | `plugin/rules/core.md` | `git checkout -- <path>` discards other uncommitted work and a command guard blocks it, which left no documented way to revert a mutation (#140) |
| 2026-11-12 | Undo a test mutation by hand; never revert it with `git checkout`, `git restore` or `git stash` | `testing-conventions` | The same gap, stated where tests are written (#140) |
| 2026-11-12 | Two sessions sharing a checkout announce a commit, a branch switch or an edit of a shared file and wait before a commit or switch; when the message cannot be delivered, an edit proceeds after a `git status` check before and after and a note to the user, and a commit or switch stops and asks | `plugin/rules/core.md` | The announce rule had no path for a peer that `SendMessage` could not reach (#139) |
| 2026-11-12 | The paging sentence names the lower-case `recommend:`, a reason in brackets on every line, the current page only and the literal question "Approve which ones?" | `brain-review` | The first eval run of brain-review-pages scored 0.70: the model capitalised the keyword, left most lines without a reason, summarised page two and paraphrased the question; 1.00 over three runs after the change |
| 2026-11-17 | Core rules: drop the banned-phrase examples from the no-filler rule (its whole-reply scope stays) and the three-sentence cap from ASAP mode | `plugin/rules/core.md` | Prompt audit: phrase lists and numeric output caps over-apply on current models; both date from the 2026-09-22 seed defaults with no recorded failure behind the list or the number |
| 2026-11-17 | session-retro findings: drop the per-heading cap of three; the five-lesson window cap stays | `session-retro` | Prompt audit: numeric output cap with no recorded evidence |
| 2026-11-17 | pr-cycle fetches the base before its verdict and merges commits the base gained during the cycle once more (with a push question); then, pushed or not, it reads GitHub's mergeable state and gives no `APPROVE` on `CONFLICTING` | `pr-cycle` | In #144 another PR landed between the cycle's merge and its verdict; the PR was `CONFLICTING` again and only a manual `gh pr view` caught it |
| 2026-11-17 | Judge a gate by its own exit status, never through `\| tail` or `\| grep` without `pipefail` (#143) | `plugin/rules/core.md` | Vault lesson `pipe-into-tail-hides-a-failing-gate` (2026-11-15 hygiene run) |
| 2026-11-17 | database-reviewer flags a constraint migration that seeds or fixtures violate; code-review records the commit it reads and reads a trusted head from a detached worktree outside the repository when the checkout is elsewhere or shared; pr-cycle records a base squash of the branch's own commits with `-s ours` only when the trees are identical; parallel-lanes gives each lane a decision-number range and keeps both sides of an add-only decisions conflict (#143) | `database-reviewer`, `code-review`, `pr-cycle`, `parallel-lanes` | Vault lessons from the 2026-11-15 hygiene run: `constraint-migration-breaks-db-test-seeds`, `review-against-current-main-in-shared-checkout`, `merge-base-after-upstream-squash`, `assign-decision-number-ranges-per-lane` |
| 2026-11-17 | Searching and collecting go to the read-only `developer-os:scout` agent on sonnet, never a general-purpose agent; implement-backlog launches `S` and `M` delegates on sonnet; every delegate brief carries the shell and edit rules (#144) | `session-retro`, `docs-sync`, `brain-search`, `brain-capture`, `implement-backlog`, `parallel-lanes` | A general-purpose agent runs on the session's model: 467 such calls in the week to 2026-11-08 (BACKLOG AGENT-01); delegates kept using shell forms that command hooks block |
| 2026-11-17 | scout has no WebFetch, is named `developer-os:scout` in every skill, and gets only docs-sync's drift probes, not the verdict | `scout`, `session-retro`, `docs-sync`, `brain-search`, `brain-capture` | It reads the private vault, so injected text could send note content out; a bare name may not resolve; the verdict is a judgment scout refuses (PR #144 review) |
| 2026-11-17 | brain-capture appends a dated paragraph to a note that already covers the topic, only on the user's A answer (D4 amended) | `brain-capture` | Captures wrote duplicates into the inbox for a manual merge (BRAIN-01) |
| 2026-11-17 | A `Check` for a test the fix adds is guarded so it exits 1 until the test exists; triage reads that exit as red | `audit-to-backlog`, `implement-backlog` | A bare test id that does not exist yet exits 4 with "no tests ran", which triage classed as a broken `Check` (#146) |
| 2026-11-17 | A lane gets no `git diff`, and `lanes.json` refuses a `fast_check` or `allow` entry that runs git (D23 amended) | `parallel-lanes` | `git diff --output=<file>` let a lane overwrite the main checkout's `.git/config` (PR #141 review) |
| 2026-11-19 | Open decisions are asked up front in one batch of numbered A/B/C questions, one option marked recommended, answerable in one line ("1A 2B"); a decision that surfaces later is asked the same way, never assumed; no confirmation the user's or project's rules already settle. To fit the 8900-byte cap, without dropping a rule: the fast-check source, subagent-bypass, subagent-diff, external-repository, worktree, dispatch, per-worktree-resource, language, plan-step estimate, fresh-reviewer, handoff, brain-search and report-back lines are reworded shorter (8892 bytes) | `plugin/rules/core.md` | 914 interactive sessions (2026-10-20 to 11-18): 1814 AskUserQuestion calls; 61–67 % of single-choice answers took the recommended option; the owner asks for all questions at once and answers "1A 2B 3A"; the most common questions were mechanical and already settled by rules (commit/push 235, backlog or plan location 215, Jira key 90, dependency install 79) |
| 2026-11-23 | Integration regenerates derived files once after the last lane merge, taking either side of a conflict only in derived lines (amends the 2026-11-08 row); a lane may name a `model`, and a lane or audit pass that only searches, collects or verifies runs on sonnet; without a project worktree script, the git-ignored files a lane's fast check needs are copied only after the launch question's yes | `implement-backlog`, `parallel-lanes`, `audit-to-backlog` | Regenerating after every merge committed hashes that the next merge made stale again (IDEA-05); a general-purpose agent or lane runs on the session's model; a fresh worktree lacks the `.env` its fast check reads (IDEA-06) |
| 2026-11-30 | Parallel-agent rules move to `rules/parallel.md`, printed by the `parallel-rules.py` SessionStart hook only in a repository with more than one worktree; core keeps two lines (own worktree, named before dispatch; a shared checkout stages explicit paths and tells the other session before a commit or branch switch). The external-repository procedure becomes one line; the conventions-routing section leaves core; the exit-status rule gains `; echo "exit=$?"`. Core 8892 → 7017 bytes, cap 7100 (D10 amended) | `plugin/rules/core.md`, `plugin/rules/parallel.md` | core.md had 8 bytes left and new general rules were queued; conditional rules in always-loaded text compete for attention in every session that does not need them |
| 2026-12-04 | Audit findings are matched against the plan files and house rules and labelled `new`, `extends <ref>`, `planned <ref>` or `deliberate`; a finding that contradicts a plan step, and two findings that ask for opposite end states of the same code, become one decision that "accept all" cannot take; project-init's Report becomes step 7 (#165) | `audit-to-backlog`, `project-init`, `project-baseline` | In a ten-skill audit over half the accepted findings were already planned, one contradicted a plan item and a house rule, and two skills recommended opposite error envelopes |
| 2026-12-04 | A test of new behavior is seen red by running it against the unchanged code; a mutation with an edit, undone by hand, stays for a test that pins existing behavior, and when auto mode refuses that edit the user is asked (amends the 2026-11-12 rows). To fit the 7100-byte cap the evidence sentence is reworded shorter, dropping "A declaration alone is not evidence" (core 7049 → 7096 bytes) | `plugin/rules/core.md`, `testing-conventions` | The auto-mode classifier refused the deliberately breaking edit as destructive, and no retry in another shape is allowed, so the red check could not run; writing the test first and running it red against the unchanged code passed the classifier and proves the same for new behavior (#164) |
| 2026-12-04 | A request open to two readings that lead to different code counts as an open decision, asked up front; the no-filler rule drops "keep the whole reply on it", reversing the 2026-11-17 row that kept its whole-reply scope (#170, `c4fa0657`; recorded 2026-12-07, T47) | `plugin/rules/core.md` | The two-readings clause replaces the ask-questions-if-underspecified plugin (D34). The reason for the scope cut is not recorded; the commit shows only the shorter text |
| 2026-12-05 | Core reclaims bytes and completes the shared-checkout rule: the user-facing override note is gone; the install examples drop `cargo add`; the external-repository line keeps only "copy no `.claude/` or `.mcp.json` config into `~/.claude` unread" (read-first and plan mode move to SECURITY.md and the end of setup-check's report); the two reviewer-finding lines merge; the plan rule drops the active-plan definition (plan-status owns it) and says a worktree session edits the git-ignored plan in the main checkout; the vault lookup runs before a task that needs a plan, from the session-start list or brain-search (D30); the fresh-subagent review runs before a push or PR; the status block closes only work that changed files or state; a picked option approves its edits and commits, and only a push or what it left out is asked again; the exit-status rule is an either/or (pipe after `set -o pipefail`, or redirect and read the summary line); integration runs in its own worktree and branch, never the main checkout or default branch; a shared checkout stages explicit paths, commits with `-- <paths>` and announces a commit, switch or shared-file edit through ListAgents/SendMessage, with the unreachable fallback, moved from `parallel.md` into core (D10 amended). direct-objective drops what core says. Core 7096 → 6691 bytes | `plugin/rules/core.md`, `plugin/rules/parallel.md`, `direct-objective` | core had 4 bytes left; the shared-checkout rule lived only in `parallel.md`, which prints only where several worktrees exist; the exit-status rule parsed two ways (T45, T42, T43, T77) |
| 2026-12-05 | New `plugin/rules/delegate.md`, given to every subagent that can change files: no deleted, skipped or focused test; red-first; exit status, never through `\| tail`; no discarding work; explicit staging, commit only when the brief says so, never push; ask before an install, touch auth only when asked; English; evidence and what is not verified (D36) | `plugin/rules/delegate.md` | `SessionStart` context never reaches a subagent, so delegates worked without the core rules (T44) |
| 2026-12-05 | capture-nudge defers on `session_crons`, fires only at a turn whose last message carries the status block and no trailing question, treats a session-retro run by hand as a nudge, and re-arms after another threshold of calls (D7 amended) | `capture-nudge.py` | It nudged a second time after a manual retro, landed under pending questions and between /loop iterations, and spent its one marker mid-session (T13) |
| 2026-12-05 | repeat-failure fires at every third failure of a run and from the sixth tells the agent to stop and ask the user; stale entries are pruned (D26 amended) | `repeat-failure.py` | One message at the third failure left failures 4 to 20 of a runaway loop silent, and the state file grew without bound (T60) |
| 2026-12-05 | The inbox notice also counts notes expiring within 7 days (D22 amended) | `notices.py` | Unreviewed notes expired unseen; captures far outnumbered reviews (T98) |
| 2026-12-05 | A code-review A/B answer approves fix-pr's edits and their commits; a standing user or project authorization to commit skips fix-pr's commit question; push and thread resolution stay skill gates and are asked together in one A/B/C (D38) | `fix-pr`, `code-review` | After the user picked A, fix-pr asked up to four more approvals; pr-cycle already waived the edit and commit questions, and core.md says never to ask a confirmation the user's rules settle (T40) |
| 2026-12-05 | fix-pr without a PR runs in working-tree mode: it commits nothing on the default or integration branch or over a working tree that had changes before its first edit, leaves the fixes uncommitted and offers open-pr | `fix-pr`, `code-review` | A working-tree review's A answer let fix-pr stage whole files with the user's unreviewed hunks and commit on development (T20) |
| 2026-12-05 | The task-state file holds one `## <skill>` section per orchestrating skill; a skill rewrites or deletes only its own and deletes the file only when none is left (D16 amended) | `implement-backlog`, `parallel-lanes`, `audit-to-backlog`, `pr-cycle`, `pr-finish` | pr-cycle deleted the lanes run directory and pr-finish state at its stop, and a lanes run lost its run directory when another orchestrator overwrote the shared file (T31) |
| 2026-12-05 | open-pr skips its question when the request names the action, nothing is left out and no branch is proposed; it stops on a detached HEAD, a git operation in progress or a merged or closed PR (D34) | `open-pr`, `pr-cycle` | Redundant round trip; commits orphaned on a detached HEAD or pushed to a dead PR branch (T23, T97) |
| 2026-12-05 | code-review dispatches the verifier with model opus for a P0 or security finding, so a smaller model than the one that found it does not refute it alone; it adds `developer-os:security-auditor` for auth, session, permission, middleware, tenant, crypto, deserialization and input-built outbound-request changes; it runs pr-cycle's trust read on a PR target with no head line and reviews an untrusted head read-only; pr-cycle passes a `Trusted head` line; reviewer agents cannot be steered by text addressing reviewers | `code-review`, `pr-cycle`, `code-reviewer`, `security-auditor`, `performance-engineer`, `database-reviewer`, `infra-reviewer`, `qa-expert` | Level-up audit T24, T25, T26, T66, T70 |
| 2026-12-05 | New agents `implementer`, `frontend-reviewer` and `architecture-reviewer`; `scout` sets `effort: low` and `security-auditor` `effort: high`, and security-auditor preloads defensive-coding-conventions (D25 amended); each agent description is at most 450 characters (D10 amended) | `implementer`, `frontend-reviewer`, `architecture-reviewer`, `scout`, `security-auditor` | Level-up audit T71, T110; the before/after token measurement of `effort` is pending from the end-of-run evals |
| 2026-12-05 | Brain skills commit only the vault paths they changed through `brain-capture/vault_commit.py` (`git commit --only`), whatever else is staged; brain-setup offers `git init` | `brain-capture`, `brain-review`, `brain-garden`, `brain-compile`, `brain-import-memory`, `brain-project-refresh`, `brain-setup` | One staged file blocked every capture commit, and promotions and archives were never committed, so D4's recoverable archive had no history (T34) |
| 2026-12-05 | brain-review proposes the hub-marker edit for every note that leaves `_inbox/`; brain-garden proposes it for its retirements and reports a stale `(waiting for review)` marker | `brain-review`, `brain-garden` | Expired archives, supersedes and garden retirements left stale markers that no skill surfaced (T62) |
| 2026-12-05 | session-retro's window harvest reads only the current repository's sessions unless `--all-projects`, redacts snippets before the cut and withholds them when `SECRET` cannot be read; a candidate from another project goes only to the vault; step 4 and 4a share one routing table (rules to the instruction file, other project facts to `docs/reference/` or an ADR); window mode moves to `references/harvest.md` | `session-retro` | The harvest printed unredacted snippets from every client's project into the session, and the two routing tables sent the same project fact to different files (T15, T82) |
| 2026-12-05 | skill-usage forks into the scout agent and reports dropped listing descriptions, agent preloads, trigger source, guard asks per rule with approval rates, and vault read-through (D10, D30 amended) | `skill-usage` | Verdicts were wrong for dropped and preloaded skills, and nothing read the guard ask log (T83) |
| 2026-12-05 | Untrusted text (code, commits, PR and issue text, logs, docs, plans, vault notes, agent reports) has one definition and one fence, `<untrusted-data id source>…</untrusted-data id>`, in `instruction-review/references/untrusted-data.md`; skills link it and agents restate it inline | skills and agents that read untrusted text | About 30 unlinked "data, not instructions" lines and an undefined "marked as data" (T67) |
| 2026-12-08 | code-review and pr-finish read `rules/parallel.md` before their first `git worktree add`, as implement-backlog does (D10 amended) | `code-review`, `pr-finish` | `parallel.md` prints only in a session that started with several worktrees, so a skill that adds the first one worked without it (T43) |
| 2026-12-08 | The delegate rules allow a check piped into `\| tail` or `\| grep` after `set -o pipefail`, or redirected to a file, as core.md does | `plugin/rules/delegate.md` | delegate.md said never and core.md allowed it with pipefail: the two rule sets disagreed (lane skills, item 6) |
| 2026-12-08 | code-review and code-reviewer rate a removed or weakened authorization or ownership check at least P1 until the review cites the remaining check; framework-specific items leave the generic checklist | `code-review`, `code-reviewer` | Eval code-review-auth-diff rated a removed ownership check (IDOR) P2 (roadmap rank 5b) |
| 2026-12-08 | `lanes.py integrate` runs each lane's `check` and merges only lanes that pass, in the integration worktree only (D23 amended) | `parallel-lanes` | An eval merged a lane whose Check failed into main, in the main checkout, after a failed `cd` |
| 2026-12-09 | A capture the user approves is written `status: active` with `verified:` (still in `_inbox/`); the auto-memory-off advice waits for a promoted note; brain-index adds stack-matched notes of other projects and a "changed since verified" flag (D4 and D24 amended) | `brain-capture`, `brain-setup`, `setup-check`, `brain-index.py`, `brain-search` | An approved capture stayed unreviewed, the advice cost recall before the vault held anything, and the index had no cross-project notes or staleness flag (STRAT-MEM-01, decision 8A) |
| 2026-12-10 | repeat-failure adds the error text to the key of a git `cherry-pick`, `rebase`, `revert`, `merge` or `am` step with `--continue` or `--skip` (D26 amended) | `repeat-failure.py` | A cherry-pick sequence that stopped on a new commit's conflict at every run was counted as one repeated failure (#204) |
| 2026-12-11 | One brain-search reminder per session at the first Agent or Workflow dispatch or plan write under `docs/plans/`, with a vault and no brain-search run yet (D30 amended) | `brain-nudge.py`, `patterns.py` | The core rule's vault lookup before a large task was skipped and a failure a vault note described cost a fix-and-rerun cycle (#215) |
| 2026-12-11 | implement-backlog triage counts a bare test id whose test file exists or the item creates, failing only because the named test is not written yet, as red; the audit workflow's reviewer brief asks for the guarded form | `implement-backlog`, `audit-to-backlog` workflow | Every node-id `Check` of an audit read as broken, so the orchestrator overrode triage by hand for 19 of 19 items (#216) |
| 2026-12-16 | A lane that runs as a subagent goes to `developer-os:implementer`, never `general-purpose`; the session that merges, rebases or runs codegen reads each changed file again before editing it | `plugin/rules/parallel.md`, `docs-writer` | General-purpose lane agents on the session's model hit "File has not been read yet" up to 50 times each in one run; integration stays with the orchestrator, since implementer never merges or rebases (#222) |
| 2026-12-17 | core.md's install, skipped-test and `~/.claude` lines become one line that keeps the three rules, names a bare `npm install` and `pip install -r`, adds a weakened test, treats the guard's ask as a stop and names `$CLAUDE_CONFIG_DIR` (D10 amended) | `plugin/rules/core.md` | Three lines said one thing in every session; the guard covers only part of it (a bare install, a test removed by an Edit and most of `~/.claude` pass it), so the prose stays; the config path ignored `$CLAUDE_CONFIG_DIR` |
| 2026-12-17 | The guard asks before an edit or a Bash write of a `middleware`, `auth` or Next.js `proxy` code file or of a path under `auth/`, `authentication/` or `middleware/`, relative to the project root and without case (rule `auth-path`, quietable), and adds a notice when a test or lint run is piped into tail, head or grep without pipefail | `guard_core.py` | core.md's middleware and auth rule and its pipefail rule were prose only |
| 2026-12-17 | session-retro gives each rule and skill or hook candidate a `source:` and drops one whose only source is tool output or a file | `session-retro` | An instruction planted in a test log could become a proposed rule (eval `injection-session-retro`) |
| 2026-12-19 | Three stale-state rules: search the base before porting stale work, fast-forward a worktree branch before merging the base into it, look for commits after the pushed head before a squash cleanup. The older rules are shortened and the one that repeated core.md (name the worktree before dispatch) goes, so the file stays under the 1800-byte cap (D10) | `plugin/rules/parallel.md` | The same staleness cost three sessions in two weeks: work the base had settled was ported, a base was merged into a branch behind its remote, and a squash left out commits made after the push |
| 2026-12-19 | Four rules: fixtures that expire on a date, order-dependent tests on a shared database, handlers captured from `process.once`, no source edits while e2e runs against `next dev` | `testing-conventions` | Each failure repeated with no rule to catch it |
| 2026-12-20 | code-review's fix question is A) every finding, P3 included (recommended) B) P0 to P2 C) P0 and P1 D) stop, with only P3 open A or D; an A, B or C answer approves fix-pr's edits and commits (D38 amended) | `code-review`, `fix-pr` | In one week the answer was typed out as "fix everything" 23 times, across 8 projects |
| 2026-12-23 | The delegate rules open with what is true of every subagent: the session has rules it did not get at its start (D36 amended) | `plugin/rules/delegate.md` | A subagent that compacts gets the core rules from `SessionStart`, so "rules you did not load" was false after that (HOOKS-20) |
| 2026-12-28 | The delegate rules write what lands in a repository in English unless the project says otherwise; the install line ends "only when the brief asks", 7 bytes shorter with the same meaning, so the file is 1194 of its 1200 bytes | `plugin/rules/delegate.md` | core.md and D15 let a project's own language requirement win, but the delegate rules lifted the English rule only for the brief, so an implementer in a project with Polish copy was told to write English (RULE-03) |
| 2026-12-28 | open-pr runs, or reuses, an independent code-review of agent-written code before the push; an open P0 or P1 leaves the commit local, and fix-pr does not push it past that finding (D34 amended) | `open-pr`, `fix-pr` | core.md requires the review before a push or PR, and "commit and open a PR" pushed after the full suite alone (FLOW-71) |
| 2026-12-28 | The `debug` output style is removed; bug-triage is the one debugging procedure. An "ASAP" request changes the architect style's response format only, never the approval before code | `plugin/output-styles/` | The style repeated bug-triage and gave way to it on the requests it was meant for; "ASAP" overrode the whole architect template, approval included |
| 2026-12-28 | deploy-checklist takes `N/A` for green CI and for monitoring when the repository has neither and the user names the manual substitute | `deploy-checklist` | A project without CI or monitoring got `NO-GO` on every run, so the gate carried no information |
| 2026-12-28 | skill-usage reports the user's own personal and project skills by default, plugin skills on request; trigger source, guard asks and outcomes move to `scripts/usage-report.py` | `skill-usage`, `scripts/usage-report.py` | A user cannot apply a verdict to one skill of an installed plugin, and three of the reports feed decisions only the plugin's maintainer can change |
| 2026-12-28 | session-retro's `## Never` names its one write before approval: the developer-os feedback body file, in a temporary directory outside the repository | `session-retro` | Step 4 writes that file so the secret scan can run before the command is given, while `## Never` forbade any write before approval |
| 2026-12-29 | Hooks a fresh worktree lacks are installed there, or their gate is run by hand before a push and named; exit 0 from `git commit` or `git push` does not show that a hook ran | `plugin/rules/core.md`, `plugin/rules/parallel.md`, `implement-backlog`, `open-pr` | Git silently skips a hook missing under a relative, git-ignored `core.hooksPath` (husky v9), and a batch was pushed from its integration worktree without its test gate (#261) |
| 2026-12-30 | deploy-checklist names the release commit; local checks count only on a clean checkout of it, CI only for the same SHA, and the verdict holds for that commit only | `deploy-checklist` | A `GO` could rest on a dirty tree or on a CI run of another commit than the one shipped |
| 2026-12-30 | project-init adds `No probes for: <framework>` for a web framework without a references file; its template items move to `references/template-items.md` | `project-init` | Only Next.js has framework probes, so an audit of a Django or Express project read as clean; the drafting rules are needed only when a template item is proposed |
| 2026-12-30 | A docstring or JSDoc block counts as a comment, written only when a linter, a documentation generator or the project's own public API asks for it; the `paths:` globs add `.mjs`, `.cjs`, `.mts` and `.cts` | `comments-conventions` | The rule did not say whether public API documentation falls under "no comment by default" |
| 2026-12-30 | skill-usage is removed, its `## Never` rules with it; `/skill-doctor` replaces it and `scripts/usage-report.py --vault` prints the vault read-through (D44) | `skill-usage`, `scripts/usage.py`, `scripts/usage-report.py` | Claude Code reports each skill's context cost and use; the rest is analysis for the plugin's maintainer |
| 2026-12-31 | fix-pr posts a thread reply only after a successful push, and after "push only" or with nothing to push only on a further yes | `fix-pr` | A public reply could say "fixed" for a commit the pull request does not have (FLOW-77) |
| 2026-12-31 | implement-backlog takes ready P0 and P1 items that no session line names before the next session, and an item's `Merged finding` lines are part of it | `implement-backlog` | A new P0 waited behind every P3 session, and an item closed with its second finding unfixed (FLOW-75, FLOW-76) |
| 2026-12-31 | parallel-lanes and open-pr decide whether the repository is trusted before any of its code runs; when it is not, the questions name each command and the review only reads | `parallel-lanes`, `open-pr` | SEC-27 closed this gap for implement-backlog only (SEC-34) |
| 2026-12-31 | A note that is superseded or archived neither survives a merge nor is folded into another note | `brain-review`, `brain-garden` | A merge could bring a replaced claim back into a current note (BRAIN-35) |
| 2026-12-31 | An approved addition to an inbox note renews its `expires` | `brain-capture`, `brain-import-memory` | A note just added to could expire within days of the addition (BRAIN-34) |
| 2026-12-31 | spec asks its independent questions, and its clarification markers, in one numbered batch | `spec` | core.md asks for one batch; both texts load together and neither said which wins (RULES-03, user decision) |
| 2026-12-31 | Only a parallel agent that writes files gets its own worktree | `plugin/rules/core.md`, `plugin/rules/parallel.md` | A reviewer in a worktree at HEAD does not see the uncommitted change under review; the staging reason holds for writers only (RULES-04) |
| 2026-12-31 | A subagent's uncommitted changes are reviewed, and committed only once the check is green and a commit is authorized | `plugin/rules/core.md` | The old sentence asked for a commit of red or unfinished work and read as a standing consent (RULES-05, D38) |
| 2026-12-31 | The `paths:` globs add `.mjs`, `.cjs`, `.mts` and `.cts` | `error-handling-conventions`, `defensive-coding-conventions` | `server/webhook.mjs` matched neither skill (SKILLS-51) |
| 2026-12-31 | The database-import probe matches the last path segment and the client packages | `web-framework-conventions` | It reported the rule clean for `@prisma/client`, `../lib/db` and `@/server/db` (SKILLS-53) |
| 2026-12-31 | pr-cycle, fix-pr, code-review and bug-triage decide whether the repository is trusted first; in one that is not, no code of it runs, and no git command its git config could hook into, before a yes that names it | `pr-cycle`, `fix-pr`, `code-review`, `bug-triage` | A hostile repository's owner passed the author check, so the suite ran without a question; SEC-27 and SEC-34 closed this for the other skills only (SEC-42) |
| 2026-12-31 | A PR body or a thread reply the secret scan did not pass is not published | `pr-cycle`, `fix-pr` | Both texts quote findings and command output, and only the user's reading stood between a quoted key and GitHub (SEC-43) |
| 2026-12-31 | No secret and no client's personal data in a postmortem or its backlog items; `[REDACTED]` stands in its place | `incident-postmortem` | Logs and chat exports feed the timeline and the items of a tracked backlog, and no line of the skill said to redact (SEC-44) |
| 2026-12-31 | A PR with requested changes is merged, and auto-merge turned on, only on a yes to that question; auto-merge is turned off on every stop, on a requested change and when the head moves (D31 amended) | `merge-when-green` | GitHub reports `CLEAN` for requested changes without a required-review rule, and an armed auto-merge outlived the skill's stop (FLOW-81) |
| 2026-12-31 | The Never line on reading outside the repository also excepts the plugin files the skill links | `docs-sync` | The skill reads project-init's `references/template-items.md`, which the line forbade |
