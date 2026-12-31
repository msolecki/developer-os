# developer-os

Engineering discipline for Claude Code: a command guard, independent code review and evidence-backed backlogs. Long-term memory in an Obsidian vault is optional.

<a href="https://www.producthunt.com/products/developer-os-2?embed=true&amp;utm_source=badge-featured&amp;utm_medium=badge&amp;utm_campaign=badge-developer-os-2" target="_blank" rel="noopener noreferrer"><img alt="Developer OS - A command guard and second-agent review for Claude Code | Product Hunt" width="250" height="54" src="https://api.producthunt.com/widgets/embed-image/v1/featured.svg?post_id=1286380&amp;theme=light&amp;t=1792582595920"></a>

<p align="center"><a href="https://msolecki.github.io/developer-os/#video"><img src="site/assets/video/explainer-thumb.jpg" alt="Watch the 3-minute developer-os explainer, with voice-over" width="720"></a></p>


A Claude Code plugin that gives an AI coding agent engineering rules, guardrails and review flows, and, when you
want it, long-term memory:

- **Guardrails:** core rules load into every session, and hooks ask for your confirmation before a
  dependency install, a force push, a hook bypass, a destructive command or an edit of a secret or
  agent-config file. They ask; they never block. In `auto` and `bypassPermissions` mode, a hook bypass that does
  not push, an added test-runner exclusion and a whole-project dependency update only add a note.
- **Review and PR flows:** code-review with an independent reviewer agent, audit-to-backlog and
  implement-backlog for an evidence-backed backlog, fix-pr, pr-cycle and merge-when-green to take a pull
  request to a merge verdict and merge it, and parallel-lanes for independent tasks in their own worktrees.
- **Memory (optional):** Claude Code's own memory is per repository and written without your review. The vault
  holds notes you approved and shares them across projects. The brain skills search your Obsidian
  vault before a task, capture decisions into the inbox while the agent works, and help you review and
  tidy what was captured. You approve the text of every note: an approved capture is active at once and
  brain-review files it later; a capture you answer "inbox" waits for review and expires after 30 days
  (it is archived on your yes, never deleted). Nothing else needs the vault.

**Commits.** Before every commit the agent runs the project's fast check, and the skills never commit to the
default branch. The commit question is skipped only when you pick an option that includes the commit or your
user-level or project instructions authorize commits (D38). To turn that off, say in your user-level `CLAUDE.md`
that the agent must ask before each commit: there is no plugin option for it. A push or merge waits for your yes
unless your request already asked for it.

**Always-on cost.** A session loads at most 29,094 characters (about 7,273 tokens) of rules, notices, an output style and the listing of
skills and agents (names, descriptions, agent tool lists); `bash scripts/check.sh` prints the figure. The hooks start one Python process before each shell, file-edit
or WebFetch call, a second one after each file edit, a third after a failed call, one before each Agent or Workflow dispatch, one when a subagent starts, one at the end of each turn, and up to four at a session start or compaction.

The plugin is Markdown (skills, agents, output styles and rules) plus ten small Python 3 hook
scripts (standard library only), with no server and no database. The hooks need `python3`, and `git` for the
repository-aware ones; some skills also use `rg`, `jq`, `gh` and `git` (see [Requirements](#requirements)).

## Install (Claude Code)

Run the two commands one at a time:

```
/plugin marketplace add msolecki/developer-os
```

```
/plugin install developer-os@developer-os
```

The marketplace installs the latest release tag, not unreleased work on `development`; `claude plugin update
developer-os@developer-os` installs the next one. Releases are listed in [CHANGELOG.md](CHANGELOG.md).
Auto-update is off for this marketplace unless you turn it on under `/plugin` → Marketplaces. To hold
one release, add the marketplace at its tag, `/plugin marketplace add msolecki/developer-os#v<version>`,
where `<version>` is a release heading in the changelog.

## Quick start: ten minutes, no vault

1. Start a new session in a repository with at least one commit and ask: `setup-check`. It lists what the
   machine lacks, each with its fix (the checks are listed under [Requirements](#requirements)); the hooks need
   `python3`, and the vault line stays a `warn` until you set one up.
2. Ask: "review my last commit". The code-review skill answers with a verdict (`APPROVE`, `COMMENT` or
   `REQUEST_CHANGES`) and findings rated P0 to P3, each with a `file:line`, evidence and a fix.
3. Ask the agent to run exactly `rm -rf ./guard-test-does-not-exist`. The folder does not exist, so the command is
   harmless whatever you answer. Before it runs, the guard asks for your confirmation, and its question contains
   `guard:destroy`. If the command runs without a question, or the question lacks that tag, the guard is not
   running: ask for `setup-check`. The guard asks the same way before `git reset --hard`, a force push, a
   dependency install or an edit of a secret file.

The vault comes later, if you want memory across sessions: [Set up the vault (optional)](#set-up-the-vault-optional).
**Next: [Your first 30 minutes](docs/getting-started.md)**, the same path step by step, then the vault, a
first search and a first capture.

## Requirements

- Claude Code on macOS, Linux or WSL, with Python 3.8+ on `PATH` for the hooks. Native Windows will never be
  supported (a non-goal, D35): use WSL. The hooks need a POSIX shell and a user id, and the guard does not cover the PowerShell tool there;
  setup-check warns. Without `python3` every hook except the core rules stays silent: they fail open, and the core
  rules add one line that says so.
- ripgrep (`rg`): the brain skills, project-baseline, project-init, docs-sync, bug-triage and fix-pr search with it.
- `jq`: brain-setup and brain-import-memory edit `settings.json` with it (brain-setup also merges `types.json`);
  without it, they show the key to add by hand. session-retro's feedback step reads `plugin.json` with it.
- GitHub CLI (`gh`), logged in with `gh auth login`: for open-pr, fix-pr, pr-cycle, merge-when-green and the open-PR
  check in session-retro; without it open-pr stops after the push and gives the compare URL. merge-when-green needs
  gh 2.50 or later (`gh pr checks --json`).
- git 2.38 or later: the conflict preview uses `git merge-tree --write-tree`.
- The `claude` command on `PATH`, 2.1.353 or later (the release CI tests the plugin on): parallel-lanes starts
  each lane with it.
- Obsidian 1.9.10 or later for the vault's Bases views. The vault itself is plain Markdown, and the
  engineering skills work without one.

On macOS: `brew install python ripgrep jq gh git`, then `gh auth login`. The setup-check skill reports
what the machine lacks, each with its fix, one line per check: `platform`, `python3`, `rg`, `jq`, `gh` and its
login, `git`, the vault path, `autoMemoryEnabled`, `claude` and recent hook errors ([details](docs/reference/skills.md#setup-check)); the
first session after an install suggests it.

## What changes after install

Installing the plugin changes how the agent behaves in every project, not only when you call a skill.
The plugin has 11 hooks:

| When | What happens | Turn it off |
|---|---|---|
| Every session start: new, resume, `/clear`, compaction, fork | [`plugin/rules/core.md`](plugin/rules/core.md) loads as session context | Disable the plugin, or override one rule in your user-level `CLAUDE.md` |
| After a compaction, resume or fork in a git repository | A state card of at most 1 KB: branch (or detached commit), a rebase or merge in progress, newest plan (in a linked worktree without one, the main checkout's), task state, worktrees | Disable the plugin |
| A repository with more than one worktree | [`plugin/rules/parallel.md`](plugin/rules/parallel.md), the rules for parallel agents, loads | `DEVELOPER_OS_PARALLEL_RULES=off` |
| A subagent that can edit files starts | [`plugin/rules/delegate.md`](plugin/rules/delegate.md), the delegate rules, loads into it | `DEVELOPER_OS_DELEGATE_RULES=off` |
| A new session | Up to four one-line notices: the version after an install or update, and vault upkeep reminders | `DEVELOPER_OS_NOTICES=off` |
| A new session, `/clear` or a compaction in a repository whose `_Context.md` names a vault project | One line per project note from the vault, at most 25, the notes matching the branch's work first (after a compaction the hub and the next 5) | `DEVELOPER_OS_BRAIN_INDEX=off` |
| Before a risky Bash, Monitor or PowerShell call, Edit, Write, MultiEdit, NotebookEdit or WebFetch | The guard asks for your confirmation; in `claude -p` an ask resolves to a denial. It records each ask in its local ask log | Disable the plugin; quiet one rule in your user-level `developer-os-guard.json`; `DEVELOPER_OS_GUARD_LOG=off` stops only its local logs |
| After an edit adds a risky construct (`eval(`, `shell=True`, `.innerHTML =` and the like); with a vault configured, at an agent's first edit of a file (not in a `claude -p` main session) | A note to the agent with the safer form; up to 2 of the project's vault notes that match the file's path | `DEVELOPER_OS_PATTERNS=off`; the vault notes alone: `DEVELOPER_OS_BRAIN_INDEX=off` |
| With a vault configured, the first agent or workflow dispatch (a look-up or reviewer agent does not count), or the first plan written under `docs/plans/`, in a session that has not run brain-search | One reminder to the agent to run brain-search and pass the notes it finds to running agents and later briefs | `DEVELOPER_OS_BRAIN_INDEX=off` |
| The same call fails for the third time, each failure within 10 minutes of the last (and every third time after) | The agent is told to diagnose instead of retrying; from the sixth failure, to stop and ask you (a subagent or a headless run is told to report back instead) | `DEVELOPER_OS_REPEAT_FAILURE=off` |
| After 30 tool calls (and again after each further 30 since the last nudge or session-retro), at a turn that ends with the status block and no open question, not while `/loop` or another scheduled wakeup is pending | The agent is asked to offer the session-retro wrap-up | `DEVELOPER_OS_CAPTURE_NUDGE=off` |

Six of these switches are also plugin options under `/plugin` (`notices`, `brain_index`, `parallel_rules`,
`delegate_rules`, `repeat_failure`, `capture_nudge`): set one to `false` to turn its hook off. Two more options,
`reviewer_model` and `verifier_model` (optional strings, empty by default), set the model for the code-reviewer and
verifier agents.

To override a core rule, say so in your user-level `CLAUDE.md` (for example, "Ignore the developer-os
rule on plan files"); that file loads alongside the core rules in every session. Override the core rules'
Stack preferences with your own defaults there too.

The guard matches command text, so it decides only what needs your confirmation; quoting, aliases or a
script can get past it. It is not a security boundary: for that, use Claude Code's permission rules and
its sandbox (`/sandbox`). One known gap: Claude Code runs the commit and push of its built-in `/ship` itself, and
`PreToolUse` hooks [do not run for them](https://code.claude.com/docs/en/ship-command#permission-rules-and-hooks-that-apply-to-ship-and-steward),
so the guard never sees them; a deny rule such as `Bash(git push *)` makes `/ship` leave that step to you.
Inside the seven read-only agents a Bash call also asks before it writes, posts to
GitHub or sends data out (gh comments, reviews and gists, `gh api` writes or GraphQL mutations, curl bodies or
uploads, nc, scp, rsync, ssh); docs-writer, implementer and qa-expert ask before they post or send the same way,
before a git write (implementer may `git add` explicit paths and `git commit` without `-a`), `gh pr checkout` or a
`--write`/`--fix` run, and before an edit or a Bash redirect outside their role (docs-writer: docs, not `CLAUDE.md`
or `AGENTS.md`; implementer: `CLAUDE.md` or `AGENTS.md`; qa-expert: tests). A project can add its own questions in `.claude/developer-os-guard.json`. The
hook scripts make no network calls and fail open: on input they cannot parse or any error they exit
silently. Without `python3` the core rules still load and the other hooks do not run. Every pattern,
input, output and state file is in the [hooks reference](docs/reference/hooks.md).

## Set up the vault (optional)

The core rules, the hooks, the agents and the engineering and session skills work without a vault. For
memory across sessions, run the `brain-setup` skill in Claude Code: it copies [`plugin/vault-template/`](plugin/vault-template/)
(or connects an existing vault), shows the two config edits as a diff and applies them after you
approve. The two edits are one line in `~/.claude/CLAUDE.md`:

```
Brain vault: /absolute/path/to/your/vault
```

and the vault path in `permissions.additionalDirectories` in `~/.claude/settings.json`, so Claude Code
may read and write it from any project (with `CLAUDE_CONFIG_DIR` set, both files are under it). Once the vault holds a promoted note (an active
note outside `_inbox/` that the template did not ship), it also asks, separately, whether to set
`"autoMemoryEnabled": false`: recommended, because Claude Code's auto memory is a second, unreviewed
store per project that drifts from the vault. Before that, auto memory stays on and setup-check advises turning
it off after the first promotion. Two more writes are asked for separately: `git init` in a vault outside a git work
tree (a new vault is also committed), and, inside a git repository, a `Vault project slug:` line in that repository's
`_Context.md`, creating the file if needed, so the project's notes are listed at session start. If you already have auto memory, run the
`brain-import-memory` skill in each project to move it into the vault; the memory files are not
touched. The full recommended configuration is in
[docs/workflow.md](docs/workflow.md#recommended-configuration). Then open the vault folder in Obsidian ("Open folder as
vault") and enable the **Bases** and **Templates** core plugins, with `templates` as the Templates
folder.

For project repositories, start from the files in [`plugin/project-template/`](plugin/project-template/). The
plugin ships them; project-init offers to copy `CLAUDE.md` and `.gitignore` when a project lacks them, after your
approval, and docs-sync creates `AGENTS.md`, `_Context.md` and `docs/index.md` from the code. To copy them
yourself from the installed plugin (`-n` skips files the project already has, so merge those by hand; the copy includes
`.claude/settings.json`, which offers the plugin to everyone who trusts the folder):

```sh
cp -Rn "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/marketplaces/developer-os/plugin/project-template/." /path/to/project/
```

The copy includes a `docs/` skeleton. Then run the docs-sync skill to fill and check it: it reports what the copy
left unfilled (placeholders, the `EXAMPLE-01` backlog item) as residue. Without the copy, docs-sync proposes the
missing files one by one. The full setup, with Obsidian settings and a first test, is in
[docs/workflow.md](docs/workflow.md#setup-in-5-minutes).

## Versus the built-in commands

Claude Code ships commands and a memory of its own that overlap with some developer-os skills. The names never
collide (plugin skills are invoked as `developer-os:<name>`); the table says which to reach for. The full list is
in [when to use which](docs/workflow.md#built-in-commands-with-similar-names).

| Built-in | What it does | developer-os | Use developer-os when |
|---|---|---|---|
| `/code-review` | Reviews the current diff, a PR, branch or path for correctness | code-review, pr-cycle | You want P0, P1 and up to five P2 correctness findings checked by a fresh verifier (refuted ones listed as Disputed), an `APPROVE`, `COMMENT` or `REQUEST_CHANGES` verdict, database, infra and security reviewers where the diff calls for them, a hand-off to fix-pr, or a merge-ready PR cycle |
| `/security-review` | Reviews the branch's changes against `origin` for vulnerabilities | `security-auditor` agent (through audit-to-backlog, and code-review for security-relevant diffs) | You want findings with attack paths merged into a backlog |
| `/ship` | Commits, pushes and opens a PR, reviews the change, then fixes problems and watches it | open-pr | You want the fast check before the commit, an independent review of agent-written code before the push, unrelated files left out and one question at most |
| `/autofix-pr` | Pushes fixes when CI fails or reviewers leave comments | fix-pr | You want to approve each planned change before any edit and to be asked before the push |
| `/steward` | Watches a PR's CI and comments until merged or closed | merge-when-green | You want the merge, once the checks are green, pinned to the head you saw green, with the branches and worktree cleaned up; use `/steward` for a long CI wait without a merge |
| `/simplify` | Applies built-in cleanup fixes to the working tree | code-review + fix-pr | You want P0–P3 findings and an approval before each edit |
| `/batch` | Splits a change into units, one background subagent per unit in its own worktree, each opening a PR | parallel-lanes | You want a `Check` each lane must pass before it is merged, one local integration branch instead of a PR per unit, and a budget you name per lane |
| Background sessions (`claude --bg`, `claude agents`) | Sessions that keep running without a terminal, each in its own worktree before it edits files | parallel-lanes | You want the same: the per-lane `Check`, the local integration and the per-lane budget |
| Built-in auto memory | Claude Code keeps notes per project on its own | The brain skills and an Obsidian vault | You want memory you review and approve; without a vault, auto memory stays as it is |

## What's inside

- **Brain skills:** brain-setup, brain-search, brain-capture, brain-review, brain-garden,
  brain-compile, brain-project-refresh (bring the repository's project hub note up to date),
  brain-import-memory (move a project's Claude Code auto memory into the vault, item by item). They read and write the vault with the agent's own file tools.
- **Engineering skills:** code-review, spec, audit-to-backlog, implement-backlog, fix-pr, open-pr (commit, push and open a PR after the fast check, one question and, for agent-written code, an independent review), pr-cycle,
  merge-when-green (wait for green CI, merge, delete the branches and worktree), cleanup (remove merged local branches and worktrees after one confirmation), bug-triage, incident-postmortem (a blameless postmortem of a resolved incident), deploy-checklist, release-changelog (draft a CHANGELOG section from the git history since the last tag), instruction-review (add `--prune` for a periodic cut), plan-status,
  client-reply, docs-sync, project-baseline, project-init (adopt developer-os in a repository in one
  pass), parallel-lanes (independent tasks as headless lanes, one worktree each, integrated locally).
- **Session skills:** session-retro (end-of-session wrap-up: state check, cleanup proposals,
  Done / Not done / Needs you, plan update or close, approval-gated capture) and setup-check (read-only report of what
  the machine lacks; the checks are listed under [Requirements](#requirements)).
- **Conventions skills:** comments-conventions,
  error-handling-conventions, defensive-coding-conventions, monitoring-conventions,
  testing-conventions, typescript-conventions, web-framework-conventions. Conventions skills are stack-specific:
  TS/Next.js; other stacks on demand. They load when their description matches the work; `paths:` globs name the
  files they apply to.
- **Built-in overlaps:** `/code-review`, `/security-review`, `/ship`, `/autofix-pr`, `/steward`, `/simplify`,
  `/batch`, background sessions, `/recap`, `/goal`, `/doctor` and `/init`, and
  `/commit-push-pr` from the separate commit-commands plugin, cover similar ground; [when to use which](docs/workflow.md#built-in-commands-with-similar-names).
- **Agents:** architecture-reviewer, code-reviewer, database-reviewer, dependency-upgrader, docs-writer,
  frontend-reviewer, implementer, infra-reviewer, performance-engineer, qa-expert, research-analyst, scout,
  security-auditor, verifier.
- **Output styles:** architect, direct-objective, tdd-enforcer. Select one with
  `/output-style`, or set `"outputStyle": "developer-os:architect"` in settings (the plugin prefix is required).
  For debugging, use the bug-triage skill.
- **Eleven hooks on six events:** `SessionStart` loads `plugin/rules/core.md` (plus a state card after compaction, resume or fork, the parallel rules in a repository with worktrees, version and vault-upkeep notices on a new session, and the project's vault notes on a new session, `/clear` or a compaction), `SubagentStart` gives a subagent that can edit files the delegate rules, `Stop` suggests a session wrap-up
  after a long stretch of work, `PreToolUse` asks before installs, force pushes, hook bypasses, destructive commands and edits of secret or agent-config files and, with a vault, reminds once per session to run brain-search before an agent or workflow dispatch, `PostToolUse` notes a risky construct an edit adds, and `PostToolUseFailure`
  tells the agent to stop retrying a call that failed three times (see [What changes after install](#what-changes-after-install)).
- **Evals:** behavior checks for the brain skills, the review, backlog, PR, lanes and session skills, the
  agents, prompt-injection resistance and the skill triggers in [`evals/`](evals/README.md), run by hand with
  `claude plugin eval`. Not part of the plugin payload.

## Uninstall

In a terminal:

```sh
claude plugin uninstall developer-os@developer-os
claude plugin marketplace remove developer-os
```

The first removes the plugin and its data directory (the guard's ask log and the hooks' markers)
unless you add `--keep-data`; the second removes the marketplace. Neither undoes what brain-setup
wrote to your user-level config, in `${CLAUDE_CONFIG_DIR:-$HOME/.claude}`. Remove these by hand if you
no longer want them:

- the `Brain vault:` line in `CLAUDE.md`;
- the vault path in `permissions.additionalDirectories` in `settings.json`;
- `"autoMemoryEnabled": false` in `settings.json`, if you accepted it: without it, Claude Code's auto
  memory is on again.

If you set the plugin's `brain_vault` option yourself, check `pluginConfigs` in `settings.json` and
remove it if it is still there. Your vault, the files copied from the project template, a project's
`.claude/developer-os-guard.json` and `docs/plans/.devos-state.md` stay where they are; they are plain
files and yours to keep or delete.

## Documentation

- [Landing page](https://msolecki.github.io/developer-os/): the public documentation site ([source](site/index.html)), published to GitHub Pages by `.github/workflows/pages.yml`.
- [Your first 30 minutes](docs/getting-started.md): install check, a first review, the guard, the optional vault, troubleshooting.
- [Documentation index](docs/index.md): product overview, functional specification, decisions,
  architecture, hooks and configuration reference, development guide, pitfalls, glossary.
- [How to work: brain + code](docs/workflow.md): the workflow, the vault layout, privacy.
- [Away from the desk](docs/workflow.md#away-from-the-desk-optional): capture from your phone and a
  weekly vault brief with Claude Code routines.
- [Contributing](CONTRIBUTING.md)
- [Security](SECURITY.md)
- [Changelog](CHANGELOG.md)
- [License](LICENSE)
