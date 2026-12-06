# developer-os

<a href="https://www.producthunt.com/products/developer-os-2?embed=true&amp;utm_source=badge-featured&amp;utm_medium=badge&amp;utm_campaign=badge-developer-os-2" target="_blank" rel="noopener noreferrer"><img alt="Developer OS - Long-term memory and engineering rules for Claude Code | Product Hunt" width="250" height="54" src="https://api.producthunt.com/widgets/embed-image/v1/featured.svg?post_id=1286380&amp;theme=light&amp;t=1792582595920"></a>

<p align="center"><a href="https://msolecki.github.io/developer-os/#video"><img src="site/assets/video/explainer-thumb.jpg" alt="Watch the 4-minute developer-os explainer, with voice-over" width="720"></a></p>


A Claude Code plugin for working with an AI coding agent and an Obsidian vault as its long-term
memory. Agent sessions forget everything between runs; developer-os gives the agent skills to search
your vault before it starts, capture decisions into an inbox while it works, and help you review and
tidy what was captured. You approve what becomes knowledge. The plugin is Markdown (skills,
agents, output styles and rules) plus seven small Python 3 hook scripts (standard library only), with no server, no database and
nothing to install beyond `python3`.

## Install (Claude Code)

```
/plugin marketplace add msolecki/developer-os
/plugin install developer-os@developer-os
```

The marketplace serves `main`, which moves only on a release; `claude plugin update
developer-os@developer-os` installs the next one. Releases are listed in [CHANGELOG.md](CHANGELOG.md).
Auto-update is off for this marketplace unless you turn it on under `/plugin` → Marketplaces. To hold
one release, add the marketplace at its tag: `/plugin marketplace add msolecki/developer-os#v0.2.8`.

## Requirements

- Claude Code on macOS or Linux, with Python 3.8+ on `PATH` for the hooks. Without `python3` every
  hook except the core rules stays silent: they fail open, so nothing reports the gap.
- ripgrep (`rg`): the brain skills, project-baseline, project-init and skill-usage search with it.
- `jq`: brain-setup and brain-import-memory edit `settings.json` with it; without it, they show the key
  to add by hand.
- GitHub CLI (`gh`), logged in with `gh auth login`: for fix-pr, pr-cycle, pr-finish and the open-PR
  check in session-retro.
- git 2.38 or later: the conflict preview uses `git merge-tree --write-tree`.
- The `claude` command on `PATH`: parallel-lanes starts each lane with it.
- Obsidian 1.9.10 or later for the vault's Bases views. The vault itself is plain Markdown, and the
  engineering skills work without one.

On macOS: `brew install python ripgrep jq gh git`, then `gh auth login`. The setup-check skill reports
each missing piece with its fix; the first session after an install suggests it.

## Set up the vault

Run the `brain-setup` skill in Claude Code: it copies [`plugin/vault-template/`](plugin/vault-template/)
(or connects an existing vault), shows the two config edits as a diff and applies them after you
approve. The two edits are one line in `~/.claude/CLAUDE.md`:

```
Brain vault: /absolute/path/to/your/vault
```

and the vault path in `permissions.additionalDirectories` in `~/.claude/settings.json`, so Claude Code
may read and write it from any project. It also asks, separately, whether to set
`"autoMemoryEnabled": false`: recommended, because Claude Code's auto memory is a second, unreviewed
store per project that drifts from the vault. If you already have auto memory, run the
`brain-import-memory` skill in each project to move it into the vault; the memory files are not
touched. The full recommended configuration is in
[docs/workflow.md](docs/workflow.md#recommended-configuration). Then open the vault folder in Obsidian ("Open folder as
vault") and enable the **Bases** and **Templates** core plugins, with `templates` as the Templates
folder.

For project repositories, start from the files in [`templates/project/`](templates/project/). The
marketplace install keeps a copy on disk; `-n` skips files the project already has, so merge those
by hand:

```sh
cp -Rn ~/.claude/plugins/marketplaces/developer-os/templates/project/. /path/to/project/
```

Without the copy, project-init and docs-sync propose the missing files one by one. The setup-check skill
reports what the machine itself lacks (`python3`, `rg`, `jq`, `gh`, the vault path).

They include a `docs/` skeleton; run the docs-sync skill to fill and check it. The
full setup, with Obsidian settings and a first test, is in [docs/workflow.md](docs/workflow.md#setup-in-5-minutes).

## What the hooks do

The plugin has 9 hooks. On every `SessionStart` (startup, resume, `/clear`, compaction and fork), in
every project, it prints [`plugin/rules/core.md`](plugin/rules/core.md) with `cat`; the output becomes
session context. After a compaction, a resume or a fork inside a git repository, a second `SessionStart` hook,
[`plugin/hooks/state-card.py`](plugin/hooks/state-card.py), adds a state card of at most 1 KB: the branch, a
`Newest plan:` line, `docs/plans/.devos-state.md` (the task state that implement-backlog, pr-cycle,
audit-to-backlog and parallel-lanes keep there; hidden once it is older than 7 days), then up to 10 worktrees. A
longer card is cut at a whole line and ends with a cut marker. From the second compaction of one session the card opens with a line that asks the agent to write the task state down and suggest a fresh session. In a repository with more than one worktree, a third hook, [`plugin/hooks/parallel-rules.py`](plugin/hooks/parallel-rules.py), prints [`plugin/rules/parallel.md`](plugin/rules/parallel.md), the rules for parallel agents. Installing the plugin therefore changes how the agent behaves everywhere, not only
when you call a skill; read [`core.md`](plugin/rules/core.md) for the rules themselves.

To turn it off, disable the plugin (`/plugin`, then disable developer-os). To keep the plugin but
change a rule, override it explicitly in your user-level `~/.claude/CLAUDE.md` (for example, "Ignore
the developer-os rule on plan files"); that file loads alongside the core rules in every session.

On a new session (`startup`), [`plugin/hooks/notices.py`](plugin/hooks/notices.py) shows you up to
four one-line notices: after an install or update, the version and a link to the
[changelog](https://msolecki.github.io/developer-os/docs/changelog.html) (an install adds a pointer to setup-check and a line on vault upkeep or on brain-setup); when inbox notes are older
than 7 days, a brain-review reminder (at most weekly); when brain-garden has not run for 30 days, a
garden reminder (at most monthly). Vault upkeep never runs on its own: the hook only reminds. It reads
the vault path from the `brain_vault` option in your user-level `settings.json`, else from the `Brain vault:` line of your user-level `CLAUDE.md`, never from a project file, and prints counts, never note names. Set
`DEVELOPER_OS_NOTICES=off` to turn it off.

On a new session or after `/clear`, inside a git repository whose root `_Context.md` has a `Vault project slug:`
line, [`plugin/hooks/brain-index.py`](plugin/hooks/brain-index.py) gives the agent the project's vault notes as
context: one line per note with `project: <slug>` (the hub `PROJECTS/<slug>.md` first, then the newest), its path
and summary, at most 25 notes and 3000 bytes, with an instruction to read the note on a topic before touching it.
Superseded, archived, rejected and expired inbox notes are left out; other inbox notes are marked unreviewed. It
stores nothing; set `DEVELOPER_OS_BRAIN_INDEX=off` to turn it off.

A `Stop` hook ([`plugin/hooks/capture-nudge.py`](plugin/hooks/capture-nudge.py)) counts tool calls
in the session transcript and reads only background-task and Monitor ids, output-file paths and
Monitor start times from it, never message content. Once per session, after 30 tool calls, and not
while a background agent, command or Monitor it can see is still running, it asks the agent to run the session-retro skill, which proposes a wrap-up and applies only what you
approve. Set `DEVELOPER_OS_CAPTURE_NUDGE=off` to turn it off, or `DEVELOPER_OS_CAPTURE_NUDGE_MIN=<n>`
to change the threshold.

A `PreToolUse` hook on Bash, Edit, Write and MultiEdit ([`plugin/hooks/guard.py`](plugin/hooks/guard.py)) asks for confirmation
(it never blocks) before a dependency install, update or removal with a package argument
(`npm|pnpm|yarn|bun install|add|i|update|remove <pkg>`, an alias such as `npm in`, `npm un` or `bun a`,
`update --latest`, or the binary by full path; also `pip install` (and `python -m pip install`), `uv add`, `cargo add`, `go get` and the like, and `npx -y <pkg>`), a `git push` with `--force`, `-f`, a `+refspec` or
`-c remote.<name>.push=+…` (even next to `--force-with-lease`; a lone `--force-with-lease` passes; git
also by full path), and a hook bypass: `--no-verify` or a prefix of it such as `--no-veri`,
`git commit -n`, `HUSKY=0`, `LEFTHOOK=0`, `SKIP=<hook>` or `core.hooksPath` in any form, and a command
that destroys uncommitted or untracked work: `rm` with both a recursive and a force flag (`rm -rf`),
`git reset --hard`, `git clean -f`, `git checkout`/`git restore` of `.`, `:/` or `*`, `git checkout -f`,
`git switch -f`/`--discard-changes`, `git worktree remove --force`, `git rm -f`, `git stash drop`/`clear` or `find … -delete` (`git restore --staged .` and `git clean -n` pass), and an infrastructure, data or deploy destroy (`terraform destroy`, `prisma migrate reset`, `kubectl delete`, `vercel --prod` and the like), a cloud delete (`aws s3 rm --recursive`, `gcloud … delete`), a database drop (`psql -c "DROP …"`, `redis-cli FLUSHALL`), `docker system prune`, a publish or merge command (`npm publish`, `gh pr merge`, `gh release create`, `gh repo delete`) and a downloaded script piped into a shell (`curl … | sh`). A session in a linked git worktree is asked before an Edit or Write into the main checkout or a sibling worktree. A project can add its own questions in `.claude/developer-os-guard.json` (literal command prefixes and path globs; it can never remove one), and every ask is logged locally with its reason and rule, never the command (`DEVELOPER_OS_GUARD_LOG=off` disables the log). An Edit or Write asks when its file is a `.env`, `.envrc` or `.env.*` (not
`.example`, `.sample`, `.template`, `.dist`), is under `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.kube` or `~/.config/gh`, is `~/.npmrc`, `~/.pypirc`, `~/.git-credentials` or `~/.docker/config.json`, is under `~/.claude/` `hooks`,
`rules`, `agents`, `skills`, `commands`, `plugins` or `output-styles`, or is `~/.claude.json`, `~/.claude/CLAUDE.md`, `~/.claude/settings.json` or `settings.local.json` (also under `$CLAUDE_CONFIG_DIR`). An Edit that adds a skip or focus marker (`it.skip(`, `.only(`, `@pytest.mark.skip`) to a test file asks, and so does `rm`, `git rm` or `mv … .bak` of one. An Edit, Write or MultiEdit into the knowledge vault asks when its new text matches brain-capture's secret patterns (a private key header, a cloud or API key, a JWT, a URL with a password, `password=` and the like). Inside the seven read-only agents (the five reviewers, dependency-upgrader and scout), a Bash
call that writes outside the temp directories (`sed -i`, `tee`, `rm`, `mv`, `cp`, a redirect into a file, `prettier --write`, `eslint --fix`, `gh pr checkout`, a git command that changes the
tree, history or remotes) asks too. A `git commit` that asks for nothing gets a one-line reminder, as context for
the agent, to run the fast check first. `$IFS`
(also with an empty `$9` glued on), `${X:-word}` and `$'\x66'` escapes are expanded before the scan. In `claude -p` an ask resolves to a denial.
The guard matches command text, so it decides only what needs your confirmation; quoting, aliases or a
script can get past it. It is not a security boundary: for that, use Claude Code's permission rules and
its sandbox (`/sandbox`), which restrict writes and network for every command.

A `PostToolUseFailure` hook ([`plugin/hooks/repeat-failure.py`](plugin/hooks/repeat-failure.py)) counts
failed tool calls per session. When the same call (the same tool and input; for Bash, the same command)
fails for the third time, each within 10 minutes of the last, it tells the agent, as context, to stop retrying it unchanged if nothing changed between the runs, and to diagnose the
cause. It never blocks; set `DEVELOPER_OS_REPEAT_FAILURE=off` to turn it off.

A `PostToolUse` hook on Edit, Write and MultiEdit ([`plugin/hooks/patterns.py`](plugin/hooks/patterns.py)) reads the text an edit adds.
When it adds a known risky construct (`eval(`, `pickle.load`, `verify=False`, `shell=True`, `.innerHTML =`, an
untrusted `github.event` value in a workflow `run:` line and the like), it tells the agent once per pattern and file,
as context, with the safer form. It never blocks; set `DEVELOPER_OS_PATTERNS=off` to turn it off.

The seven scripts are Python 3 (3.8+, standard library only), make no network calls and fail open: on input they cannot parse
or any error they exit silently and the normal permission flow applies. They need `python3` on `PATH`;
without it the core rules still load and the other hooks do not run.

## What's inside

- **Brain skills:** brain-setup, brain-search, brain-capture, brain-review, brain-garden,
  brain-compile, brain-project-refresh (bring the repository's project hub note up to date),
  brain-import-memory (move a project's Claude Code auto memory into the vault, item by item). They read and write the vault with the agent's own file tools.
- **Engineering skills:** code-review, spec, audit-to-backlog, implement-backlog, fix-pr, open-pr (commit, push and open a PR after the fast check and one question), pr-cycle,
  pr-finish (pr-cycle, then green CI, merge and clean-up, with every decision asked up front), bug-triage, deploy-checklist, instruction-review (add `--prune` for a periodic cut), plan-status,
  client-reply, docs-sync, project-baseline, project-init (adopt developer-os in a repository in one
  pass), parallel-lanes (independent tasks as headless lanes, one worktree each, integrated locally).
- **Session skills:** session-retro (end-of-session wrap-up: state check, cleanup proposals,
  Done / Not done / Needs you, plan update or close, approval-gated capture) and skill-usage
  (read-only report of how often each developer-os skill fired locally, with
  keep/merge/rewrite-description/remove suggestions; on request every installed skill, with a health check), and setup-check (read-only report of what the
  machine lacks: `python3`, `rg`, `jq`, `gh`, `git`, the vault path).
- **Conventions skills** (load only when relevant): comments-conventions,
  error-handling-conventions, defensive-coding-conventions, monitoring-conventions,
  nextjs-conventions, testing-conventions, typescript-conventions.
- **Built-in overlaps:** `/code-review`, `/security-review`, `/recap`, `/insights`, `/goal`,
  `/skill-doctor`, `/doctor` and `/init` cover similar ground; [when to use which](docs/workflow.md#built-in-commands-with-similar-names).
- **Agents:** code-reviewer, database-reviewer, dependency-upgrader, docs-writer, infra-reviewer,
  performance-engineer, qa-expert, research-analyst, scout, security-auditor, verifier.
- **Output styles:** architect, debug, direct-objective, tdd-enforcer. Select one with
  `/output-style`, or set `"outputStyle": "developer-os:architect"` in settings (the plugin prefix is required).
- **Eight hooks on five events:** `SessionStart` loads `plugin/rules/core.md` (plus a state card after compaction, resume or fork, version and vault-upkeep notices on a new session, and the project's vault notes on a new session or `/clear`), `Stop` suggests a session wrap-up
  once per long session, `PreToolUse` asks before installs, force pushes, hook bypasses, destructive commands and edits of secret or agent-config files, `PostToolUse` notes a risky construct an edit adds, and `PostToolUseFailure`
  tells the agent to stop retrying a call that failed three times (see above).
- **Evals:** behavior checks for the brain skills, the review, backlog, PR, lanes and session skills, the
  agents, prompt-injection resistance and the skill triggers in [`evals/`](evals/README.md), run by hand with
  `claude plugin eval`. Not part of the plugin payload.

## Documentation

- [Landing page](https://msolecki.github.io/developer-os/): the public documentation site ([source](site/index.html)), published to GitHub Pages by `.github/workflows/pages.yml`.
- [Documentation index](docs/index.md): product overview, functional specification, decisions,
  architecture, hooks and configuration reference, development guide, pitfalls, glossary.
- [How to work: brain + code](docs/workflow.md): the workflow, the vault layout, privacy.
- [Away from the desk](docs/workflow.md#away-from-the-desk-optional): capture from your phone and a
  weekly vault brief with Claude Code routines.
- [Contributing](CONTRIBUTING.md)
- [Security](SECURITY.md)
- [Changelog](CHANGELOG.md)
- [License](LICENSE)
