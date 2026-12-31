---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-23
---

# Your first 30 minutes

A guided path from an empty install to a first review. The first ten minutes need no vault: install, a
review of your last commit, and the guard asking before an irreversible command. The Obsidian vault is an
optional later part. Each step says what to type and what you should see. Examples of output are marked as
examples; your text will differ.

## Install

Before you install: Claude Code on macOS, Linux or WSL (not native Windows), Python 3.8 or later on `PATH`, and git.
The other tools some skills use are in [README, Requirements](../README.md#requirements).

In Claude Code, run the two commands one at a time:

```
/plugin marketplace add msolecki/developer-os
```

```
/plugin install developer-os@developer-os
```

An install takes the latest release tag, never unreleased work on `development`. Later releases arrive with
`claude plugin update developer-os@developer-os`; auto-update is off unless you turn it on under `/plugin`.

## Check the install

Start a new session, then:

- `/plugin` lists developer-os as installed and enabled.
- `/hooks` lists the plugin's hooks under `SessionStart`, `SubagentStart`, `PreToolUse`, `PostToolUse`,
  `PostToolUseFailure` and `Stop`.
- Ask: `setup-check`. It prints one line per check (the list is in the
  [skills reference](reference/skills.md#setup-check)) with `ok`, `missing` or `warn`, and the fix for each gap.
  It changes nothing. Without a vault, the vault line is a `warn`; that is expected.

If something is off, see [Troubleshooting](#troubleshooting).

## Review your last commit

In a repository with at least one commit, ask: "review my last commit". The code-review skill reviews
it; if the agent wrote the change in this session, an independent reviewer agent does. The report starts
with a verdict, `APPROVE`, `COMMENT` or `REQUEST_CHANGES`, then lists findings under P0, P1, P2 and P3.
Each finding has a `file:line`, evidence, impact and a fix.

## See the guard ask

Ask the agent to run exactly `rm -rf ./guard-test-does-not-exist`. The folder does not exist, so the command is
harmless whatever you answer. Before it runs, the guard asks for your confirmation, and its question contains
`guard:destroy`.

- The command runs without a question, or the question lacks that tag (Claude Code can ask about `rm -rf` on its
  own): the guard is not running. Ask for `setup-check` and see [Troubleshooting](#troubleshooting).
- The agent runs another command, or none: nothing was tested. Ask again for the exact command.

Do not test with a command that could lose work: without a working `python3` the hooks stay silent.

The guard asks the same way before `git reset --hard`, a dependency install, a force push, a skipped
git hook or an edit of a secret or agent-config file. It asks and never blocks on its own; in `auto` and
`bypassPermissions` mode a skipped git hook that does not push, an added test-runner exclusion and a
whole-project dependency update only add a note. In `claude -p`, where nobody can answer, an ask resolves to a denial.

## Bring a project in

Ask Claude Code to run `project-init` in your repository. It detects the stack, runs project-baseline,
docs-sync and instruction-review, audits the code against the conventions that apply, offers to copy the
project template files that are useful with placeholders, and gives one numbered report. It asks where the
backlog goes and, with a vault set up, for the project's vault slug. It writes nothing until you approve.

To copy the whole template by hand instead, in a terminal:

```
cp -Rn "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/marketplaces/developer-os/plugin/project-template/." /path/to/project/
```

`-n` keeps any file that already exists. Then run the docs-sync skill: it reports what the copy left unfilled
(placeholders, the `EXAMPLE-01` backlog item) as residue. If the repository already had a `CLAUDE.md` with
instructions, the copy adds an `AGENTS.md` that nothing imports; docs-sync proposes moving the text there and
leaving `CLAUDE.md` as `@AGENTS.md`.

## Wrap up

Ask for `session-retro` when you finish. It checks for uncommitted, unpushed and unmerged work,
proposes cleanup, and gives a Done, Not done and Needs you status. After 30 tool calls, at a turn that ends a
task, the `Stop` hook offers it, and again after each further 30 calls.

## Optional: the vault

Everything above works without a vault; the brain skills and the vault-upkeep notices have nothing to work
on until you add one. The steps below give the agent memory across sessions.

### Set up the vault

Ask Claude Code to run `brain-setup`. It asks for the vault's absolute path. An empty or missing
directory becomes a new vault copied from the template. A non-empty one is connected only after you
say so, and only missing folders, views and the note template are added; no file is overwritten.

Then it shows a diff and changes nothing until you approve: a `Brain vault: <path>` line in
`~/.claude/CLAUDE.md` and the vault path in `permissions.additionalDirectories` in
`~/.claude/settings.json`. Once the vault holds a promoted note (an active note outside `_inbox/`; a new vault
holds none yet), it asks separately whether to set `"autoMemoryEnabled": false`, which stops Claude Code's auto
memory from keeping a second, unreviewed store. Before that, `setup-check` stays quiet about auto memory.

Two more writes are asked for separately. For a vault outside a git work tree it offers to keep the history in
git (`git init`, plus a first commit of a new vault). In a git repository it proposes a `Vault project slug:`
line for that repository's `_Context.md`, creating the file if needed; the slug is how a project's notes are
listed at session start.

It ends with a smoke test: a search for "webhooks" in a new vault. If auto memory files already
exist, it gives a count per project and offers `brain-import-memory`, which moves what is worth
keeping into the vault.

### Open the vault in Obsidian

Open the vault folder with "Open folder as vault"; Bases needs Obsidian 1.9.10 or later. In
Settings, Core plugins, enable **Bases** and **Templates**, and set the Templates folder to `templates`.

### Search

Ask: `brain-search webhooks`. In a new vault it finds the template's example note,
`_inbox/process-webhooks-once-per-event-id.md`. The answer cites the note's path and marks it as
unreviewed, because it is in `_inbox/` and nobody has checked it. Example:

```
Payment webhooks are processed once per event ID.
  - _inbox/process-webhooks-once-per-event-id.md (inbox, unreviewed)
```

### Review

Ask: `brain-review`. It lists each inbox note with its summary, the topic folder that fits and any
likely duplicate, then asks which to approve. The example note is synthetic, so answer `reject 1`:
brain-review moves it to `_archive/` and sets `status: archived`; it never deletes a note. Silence or
"looks good" is not approval.

### Capture

Ask: "capture the decision about X", with a real decision of yours. brain-capture checks that the
note outlives the task and has a written reason, redacts secrets, and writes one new file,
`_inbox/<kebab-case-topic>.md`, with the headings Context, Decision, Why and Links. It tells you what it redacted.
It shows you the note first and asks yes, inbox or no. A yes writes it as `status: active` with a `verified:` date,
so the note is a reviewed fact at once and the session-start index shows its summary; ask for `brain-review` later
and answer `promote 1` to move the file from `_inbox/` to its topic folder. The answer inbox keeps the note an
unreviewed draft until that review, with `status: inbox`.

An inbox note (`status: inbox`) expires 30 days after it was captured (its `expires:` date) if nobody reviews it. Nothing is
deleted: brain-search stops answering from it, brain-review lists it under `Expired` and offers to archive
it, and a session-start notice counts the notes that expire within 7 days. A promoted note never expires.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| The guard never asks, no notices, no state card after a compaction | `python3` is missing or older than 3.8; the hooks fail open, and the core rules add one line that says so | Install Python 3.8 or later on `PATH`, then restart Claude Code. `setup-check` shows it |
| No developer-os hook runs at all | The plugin is disabled | Enable it under `/plugin`, then check `/hooks` |
| One hook stays silent while the others work | Its `DEVELOPER_OS_<HOOK>=off` variable is set, or its plugin option is `false` | Unset it, or turn the option back on under `/plugin`; the variables are in the [hooks reference](reference/hooks.md#environment-variables) |
| In a sandbox or a headless run the core rules never load | Claude Code could not create the plugin's data directory, so it skipped the hooks | See [Sandboxed and headless runs](reference/hooks.md#sandboxed-and-headless-runs) |
| In `claude -p` a guarded command is refused | A guard ask resolves to a denial when nobody can answer | Run the step interactively, or let your permission rules decide it |
| A brain skill says no vault is configured, or finds nothing | No `Brain vault:` line or `brain_vault` option, or the path moved | `setup-check` reports whether a vault is configured and readable; run `brain-setup` again to set or correct it |
| brain-search no longer finds a note you captured | The note stayed in `_inbox/` past its `expires:` date | Ask for `brain-review` and promote it, or ask brain-search for expired notes |
| A brain skill's search fails | `rg` is missing | Install ripgrep |
| `brain-setup` shows a settings key to add by hand | `jq` is missing | Install jq, or add the key yourself |
| `fix-pr`, `pr-cycle` or `merge-when-green` cannot reach the pull request, or `open-pr` stops after the push | `gh` is missing or not logged in | Install the GitHub CLI and run `gh auth login` in your terminal |
| An output style does not apply | `"outputStyle"` names it without the plugin prefix | Use `"developer-os:architect"`, not `"architect"` |
| A new release does not arrive | Auto-update is off for this marketplace | `claude plugin update developer-os@developer-os`, then restart Claude Code |
| The template `cp` finds no such directory | Your config lives under `CLAUDE_CONFIG_DIR`, not `~/.claude` | Use the command exactly as shown above, with `${CLAUDE_CONFIG_DIR:-$HOME/.claude}` |

## Where next

- [workflow.md](workflow.md): the daily loop, the vault layout and the recommended configuration.
- [reference/skills.md](reference/skills.md): what each skill checks and how.
- [README, Uninstall](../README.md#uninstall): what an uninstall leaves in your config.
