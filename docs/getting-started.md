---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-07
---

# Your first 30 minutes

A guided path from an empty install to a first review. Each step says what to type and what you
should see. Examples of output are marked as examples; your text will differ.

## Install

In Claude Code, type:

```
/plugin marketplace add msolecki/developer-os
/plugin install developer-os@developer-os
```

An install takes the latest release, from `main`. Later releases arrive with
`claude plugin update developer-os@developer-os`; auto-update is off unless you turn it on under `/plugin`.

## Check the install

Start a new session, then:

- `/plugin` lists developer-os as installed and enabled.
- `/hooks` lists the plugin's hooks under `SessionStart`, `SubagentStart`, `PreToolUse`, `PostToolUse`,
  `PostToolUseFailure` and `Stop`.
- Ask: `setup-check`. It prints one line per check (`python3`, `rg`, `jq`, `gh`, `git`, the vault
  path, auto memory, the `claude` command) with `ok`, `missing` or `warn`, and the fix for each gap.
  It changes nothing. Before you set up the vault, the vault line is a `warn`; that is expected.

If something is off, see [Troubleshooting](#troubleshooting).

Without Obsidian, or if you want the engineering half first, follow
[Engineering only](#engineering-only-without-obsidian) and come back to the vault later.

## Set up the vault

Ask Claude Code to run `brain-setup`. It asks for the vault's absolute path. An empty or missing
directory becomes a new vault copied from the template. A non-empty one is connected only after you
say so, and only missing folders, views and the note template are added; no file is overwritten.

Then it shows a diff and changes nothing until you approve: a `Brain vault: <path>` line in
`~/.claude/CLAUDE.md` and the vault path in `permissions.additionalDirectories` in
`~/.claude/settings.json`. It asks separately whether to set `"autoMemoryEnabled": false`, which
stops Claude Code's auto memory from keeping a second, unreviewed store.

It ends with a smoke test: a search for "webhooks" in a new vault. If auto memory files already
exist, it gives a count per project and offers `brain-import-memory`, which moves what is worth
keeping into the vault.

## Open the vault in Obsidian

Open the vault folder with "Open folder as vault"; Bases needs Obsidian 1.9.10 or later. In
Settings, Core plugins, enable **Bases** and **Templates**, and set the Templates folder to `templates`.

## Search

Ask: `brain-search webhooks`. In a new vault it finds the template's example note,
`_inbox/process-webhooks-once-per-event-id.md`. The answer cites the note's path and marks it as
unreviewed, because it is in `_inbox/` and nobody has checked it. Example:

```
Payment webhooks are processed once per event ID.
  - _inbox/process-webhooks-once-per-event-id.md (inbox, unreviewed)
```

## Review

Ask: `brain-review`. It lists each inbox note with its summary, the topic folder that fits and any
likely duplicate, then asks which to approve. The example note is synthetic, so answer `reject 1`:
brain-review moves it to `_archive/` and sets `status: archived`; it never deletes a note. Silence or
"looks good" is not approval.

## Capture

Ask: "capture the decision about X", with a real decision of yours. brain-capture checks that the
note outlives the task and has a written reason, redacts secrets, and writes one new file,
`_inbox/<kebab-case-topic>.md`, with the headings Context, Decision, Why and Links. It tells you what it redacted.
The note stays an unreviewed draft until you review it: ask for `brain-review` again and answer
`promote 1` for your note. brain-review moves the file from `_inbox/` to its topic folder, then sets
`status: active` and today's `updated`.

## Bring a project in

In a terminal, copy the project template into your repository:

```
cp -Rn "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/marketplaces/developer-os/templates/project/." /path/to/project/
```

`-n` keeps any file that already exists. Then run the docs-sync skill: it reports what the copy left unfilled
(placeholders, the `EXAMPLE-01` backlog item) as residue. Without the copy, project-init and docs-sync propose the
missing files one by one, and `setup-check` reports what the machine itself lacks (`python3`, `rg`, `jq`,
`gh`, the vault path). Then ask Claude Code to run `project-init` in that
repository. It detects the stack, runs project-baseline, docs-sync and instruction-review, audits
the code against the conventions that apply, and gives one numbered report. It writes nothing until
you approve items from that one report.

## Review a change

Make a small change, then ask for `code-review` on it. If the agent wrote the change in this
session, an independent reviewer agent reviews it. The report starts with a verdict, `APPROVE`, `COMMENT`
or `REQUEST_CHANGES`, then lists findings under P0, P1, P2 and P3. Each finding has a
`file:line`, evidence, impact and a fix.

## Wrap up

Ask for `session-retro` when you finish. It checks for uncommitted, unpushed and unmerged work,
proposes cleanup, and gives a Done, Not done and Needs you status. After 30 tool calls, at a turn that ends a
task, the `Stop` hook offers it, and again after each further 30 calls.

## Engineering only, without Obsidian

The vault is optional. Without one, the core rules, the hooks and the engineering skills work as
described; the brain skills and the vault-upkeep notices have nothing to work on, and `setup-check`
reports the vault line as a `warn`. The path:

1. [Install](#install) and [check the install](#check-the-install).
2. [Bring a project in](#bring-a-project-in): copy the project template, then run `project-init`.
3. [Review a change](#review-a-change) with `code-review`.
4. [Wrap up](#wrap-up) with `session-retro`.

To add the vault later, start at [Set up the vault](#set-up-the-vault).

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| The guard never asks, no notices, no state card after a compaction | `python3` is missing or older than 3.8; the hooks fail open, and the core rules add one line that says so | Install Python 3.8 or later on `PATH`, then restart Claude Code. `setup-check` shows it |
| No developer-os hook runs at all | The plugin is disabled | Enable it under `/plugin`, then check `/hooks` |
| One hook stays silent while the others work | Its `DEVELOPER_OS_<HOOK>=off` variable is set, or its plugin option is `false` | Unset it, or turn the option back on under `/plugin`; the variables are in the [hooks reference](reference/hooks.md#environment-variables) |
| In a sandbox or a headless run the core rules never load | Claude Code could not create the plugin's data directory, so it skipped the hooks | See [Sandboxed and headless runs](reference/hooks.md#sandboxed-and-headless-runs) |
| In `claude -p` a guarded command is refused | A guard ask resolves to a denial when nobody can answer | Run the step interactively, or let your permission rules decide it |
| A brain skill says no vault is configured, or finds nothing | No `Brain vault:` line or `brain_vault` option, or the path moved | `setup-check` reports whether a vault is configured and readable; run `brain-setup` again to set or correct it |
| A brain skill's search fails | `rg` is missing | Install ripgrep |
| `brain-setup` shows a settings key to add by hand | `jq` is missing | Install jq, or add the key yourself |
| `fix-pr`, `pr-cycle` or `pr-finish` cannot reach the pull request | `gh` is missing or not logged in | Install the GitHub CLI and run `gh auth login` in your terminal |
| An output style does not apply | `"outputStyle"` names it without the plugin prefix | Use `"developer-os:architect"`, not `"architect"` |
| A new release does not arrive | Auto-update is off for this marketplace | `claude plugin update developer-os@developer-os`, then restart Claude Code |
| The template `cp` finds no such directory | Your config lives under `CLAUDE_CONFIG_DIR`, not `~/.claude` | Use the command exactly as shown above, with `${CLAUDE_CONFIG_DIR:-$HOME/.claude}` |

## Where next

- [workflow.md](workflow.md): the daily loop, the vault layout and the recommended configuration.
- [reference/skills.md](reference/skills.md): what each skill checks and how.
- [README, Uninstall](../README.md#uninstall): what an uninstall leaves in your config.
