---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-31
---

# Templates reference

The plugin ships two copyable templates. `plugin/project-template/` holds the files a repository needs to work well with developer-os. `plugin/vault-template/` holds the starting point of the Obsidian knowledge vault the brain skills read and write. This page describes both file by file, names the skill that copies or reads each file, and lists the checks that keep the templates and the skills aligned.

The overview of both templates is [Templates in the functional specification](../product/functional-spec.md#6-templates). The vault's folders and note format are in [Vault layout](../workflow.md#vault-layout), the team setup is in [Using developer-os in a team](../workflow.md#using-developer-os-in-a-team), and the vault options are in [Vault in the configuration reference](configuration.md#vault).

## Project template

The template is used by `project-init` and `docs-sync`. `project-init` scaffolds only `CLAUDE.md` and `.gitignore` (the table below says what each file is for): it copies those a repository lacks, after one approval, with `cp -n`, so an existing file is never overwritten. `docs-sync`, also inside a `project-init` run, scaffolds a missing piece of the docs standard from the copy in the template, `AGENTS.md`, `_Context.md` and `docs/index.md` included, fills it from the code and reports leftover placeholders as residue. Each file keeps its placeholders (`<Project name>`, `<name or team>`, `YYYY-MM-DD`) until someone fills them.

| File | Purpose | Skill that scaffolds or reads it | When it is copied |
|---|---|---|---|
| [AGENTS.md](../../plugin/project-template/AGENTS.md) | Project-specific instructions, under 100 lines | docs-sync (also inside a project-init run) scaffolds it, instruction-review reviews it | Only when the project lacks it |
| [CLAUDE.md](../../plugin/project-template/CLAUDE.md) | One line, `@AGENTS.md`, that imports the instructions | project-init, docs-sync | Only when the project lacks it |
| [_Context.md](../../plugin/project-template/_Context.md) | Navigation signpost and the vault project slug | docs-sync (also inside a project-init run); brain-setup writes the slug line | Only when the project lacks it |
| [DESIGN.md](../../plugin/project-template/DESIGN.md) | Design tokens and rules for a project with a UI | docs-sync, project-baseline | Not copied by project-init; docs-sync drafts it from the app's theme |
| [TODO.md](../../plugin/project-template/TODO.md) | Example of the backlog item format | Read by the Backlog example check; created for a project by audit-to-backlog, project-baseline, spec, bug-triage or incident-postmortem | Not copied by project-init |
| [.gitignore](../../plugin/project-template/.gitignore) | Entries the plugin's hooks and skills rely on | project-init copies it; docs-sync checks the same two paths | Only when the project lacks it, without the lines that would change what git already ignores ([below](#gitignore)) |
| [.claude/settings.json](../../plugin/project-template/.claude/settings.json) | Offers the plugin to every teammate who trusts the folder | project-init, as its own settings item | project-init never copies it as a file, it merges it as a diff; the manual `cp -Rn` does copy it |
| [docs/index.md](../../plugin/project-template/docs/index.md) | Routes a task to the one doc to read first | docs-sync (also inside a project-init run) | Only when the project lacks it |
| [docs/CURRENT-STATE.md](../../plugin/project-template/docs/CURRENT-STATE.md) | What works, what is in progress, what is broken, verified at a commit | docs-sync | Not copied by project-init |
| [docs/pitfalls.md](../../plugin/project-template/docs/pitfalls.md) | Deliberate settings that look like defects | docs-sync | Not copied by project-init |
| [docs/decisions/0001-template.md](../../plugin/project-template/docs/decisions/0001-template.md) | Copy source for a decision record | docs-sync | Never kept: project-init leaves it out and docs-sync reports a tracked copy as residue |
| [docs/reference/conventions.md](../../plugin/project-template/docs/reference/conventions.md) | The conventions the code already follows | project-init proposes its rules, docs-sync reports it when missing | Not copied by project-init; its conventions item writes the observed rules |
| [docs/runbooks/after-edit-check.md](../../plugin/project-template/docs/runbooks/after-edit-check.md) | Install guide for an after-edit lint hook | project-baseline checks for the hook | Not copied by project-init |

### AGENTS.md

The file is a skeleton of HTML comments under fixed headings. The opening comment states the rules for the file: include only project-specific information, test every line with "would deleting this make the agent produce errors?", keep history out (a line with the provenance marker stays), name models by alias, cap output length only when a format or UI requires it, write an approval gate that allows targeted edits, keep every path in project agents and skills real, and stay under 100 lines. `CLAUDE.md` only imports this file, so edits go here.

The first lines point to `_Context.md` and, for a project with a UI, to `DESIGN.md`. Two optional comments name the `Backlog:` paths (the default is `TODO.md` and `TODO-done.md`) and the `Plans:` and `Specs:` locations (the default is `docs/plans/`, git-ignored, and a proposal of `docs/specs/`).

The sections, in order, are `## Project purpose`, `## Commands`, `## Likely agent mistakes here`, `## Stack`, `## Architecture`, `## Project-specific conventions`, `## Dependency policy`, `## Anti-patterns (do NOT)`, `## Invariants` and `## Documentation`. The mistakes section holds at most three mistakes an agent made in this repository, each with its evidence; docs-sync proposes them from git history. The `## Documentation` section ends with the sync rule line: behavior change means a docs update in the same commit.

The 100-line limit is the one `docs-sync` states in its standard and `instruction-review` applies when it proposes a diff.

### _Context.md

A signpost of at most 25 lines. Its fields are Purpose, Vault project slug, Key code paths, Ignore, Hard rules and a dated "State as of". The `Vault project slug:` value is the `project:` frontmatter value of the project's notes in the vault. The brain skills read it to rank and file notes, and `brain-setup`, `project-init` or `docs-sync` writes the line after the user confirms a slug. A freshness rule at the end says to update "State as of" after every material session.

### DESIGN.md

YAML frontmatter with design tokens (`colors`, `typography`, `rounded`, `spacing`, `components`) followed by the sections Overview, Colors, Typography, Layout, Elevation & Depth, Shapes, Components and Do's and Don'ts. The comment says the token wins when the prose and a token disagree, and suggests `npx @google/design.md lint DESIGN.md` for the user to run. The token values are placeholders to replace, and the `# PLACEHOLDER-TOKENS` line in the frontmatter says so: docs-sync reports the line as residue and project-baseline counts such a file as missing. Delete the line once the tokens are the project's own. `project-init` does not copy the file.

### TODO.md

A backlog with the priority headings P0 to P3, an `## Implementation sessions` section and one example item, `EXAMPLE-01`, that shows the item format: Where, Problem, Evidence, Fix, Size, Done when and Check. The comment says finished items move to `TODO-done.md` and that the example is not work: docs-sync reports it as template residue. The sub-bullets of the example are compared with the item in audit-to-backlog's skill by the check, see [How the templates are kept in sync](#how-the-templates-are-kept-in-sync).

### .gitignore

The file has four active lines:

- `docs/plans/` keeps plans and the agent state file local. The `SessionStart` hook shows the state file only when it is ignored.
- `.worktrees/` keeps worktrees of parallel batches and lanes out of git. implement-backlog and parallel-lanes run work in parallel only when the folder is ignored.
- `!TODO.md` and `!TODO-done.md` keep the backlog tracked even when a global gitignore lists `TODO.md`.

docs-sync checks the first two paths with `git check-ignore` and lists a missing entry under Missing.

A project-init scaffold never changes what git ignores without saying so. It leaves `!TODO.md` or `!TODO-done.md` out of the copy for a path the user's global or exclude file already ignores, and leaves `docs/plans/` out when the report proposes to ignore it in the exclude file instead (`[local]`); the item names every line it keeps and leaves out.

### .claude/settings.json

The file holds an `extraKnownMarketplaces` entry named `developer-os` with a GitHub source (`msolecki/developer-os`) and `"developer-os@developer-os": true` under `enabledPlugins`. A teammate who trusts the folder is offered the plugin. project-init never copies the file. It proposes one `[settings]` item that creates the file, or, when the file exists, adds only the missing keys and keeps every other key; when the project set the plugin to `false`, it proposes nothing.

### docs/ skeleton

Every file under `docs/` carries the frontmatter `status`, `owner` and `last-verified`, the docs standard of docs-sync.

- `index.md` holds a `| Task | Read first |` table and an `## Areas` section for numbered area folders.
- `CURRENT-STATE.md` holds a `Verified at commit:` line and the sections `## Works`, `## In progress` and `## Known broken or missing`. docs-sync refreshes the commit line after it checks each claim.
- `pitfalls.md` holds one entry per deliberate setting with the fields Where, Looks like, Why it is deliberate and Breaks if changed.

### docs/decisions/0001-template.md

A copy source for a decision record, not a decision. It has the fields Date and Status (`proposed`, `accepted` or `superseded by NNNN`) and the sections Context, Decision, Consequences, Alternatives rejected and Revisit when. Its comments say to copy it to `NNNN-slug.md`, never renumber, and write "Reason not recorded" in Context when the reason is not known instead of reconstructing one from the code.

### docs/reference/conventions.md

One `## <Area>` section per area: Naming, Layout, Errors, Tests and Tooling. Each rule is one line that ends with the place it was observed: a `path:line`, or a path and the function, heading or section in it. The comment says a rule written here wins over a general conventions-skill rule. project-init proposes the rules from the linter, formatter and test configuration, the test layout and representative modules, and writes a rule only when the code follows it consistently.

### docs/runbooks/after-edit-check.md

A runbook for an optional `PostToolUse` hook that lints each file the agent edits and shows the agent only the failures. It has three parts:

- **Install:** save a shell script as `.claude/hooks/after-edit.sh` with one lint line per stack (eslint, ruff, shellcheck), add a `PostToolUse` entry with the matcher `Edit|Write|MultiEdit` to `.claude/settings.json`, and commit both files.
- **Check it:** edit a file so that it breaks a lint rule and confirm the session shows the message.
- **Keep it fast:** lint the one edited file, and remove the line of a stack whose linter is not installed.

The script exits with status 2 and prints at most 40 lines of the linter output to stderr. project-baseline lists the hook as a P3 baseline item for a project with a linter.

## Vault template

`brain-setup` uses the template in two modes. For a new vault it copies the whole folder into an empty directory and sets `created` and `updated` of the example inbox note to today, because brain-search skips an inbox note 30 days after `created`. For an existing vault it adds only what is missing: the folders, `_views/*.base`, `templates/note.md`, the `.gitignore` lines (only to a vault that is a git repository or has a `.gitignore`) and the absent keys of `.obsidian/types.json`. It does not copy the example notes or the README, and it never overwrites a file.

### Folders

| Folder | Purpose | Shipped content |
|---|---|---|
| `_inbox/` | Notes an agent captured and you have not reviewed | One example note |
| `PROJECTS/` | One hub note per project | One example note |
| `DEV/` | Programming knowledge | One example note |
| `TOOLS/` | References for tools, services and APIs | One example note |
| `INFRA/` | Hosting, deploys, networking, databases, CI | `.gitkeep` only |
| `QA/` | Testing approaches and lessons from defects | `.gitkeep` only |
| `_archive/` | Notes that are no longer true or relevant | `.gitkeep` only |
| `_reports/` | Generated logs; not notes | `.gitkeep` only |
| `_views/` | The three Bases views | Three `.base` files |
| `templates/` | The note template for Obsidian's Templates plugin | `note.md` |
| `.obsidian/` | Property types | `types.json` |

The folder purposes are the ones in [Vault layout](../workflow.md#vault-layout). brain-search skips `_archive/`, `templates/`, `_views/` and `_reports/`, and the root `README.md`.

### templates/note.md

The file is the template of Obsidian's Templates plugin. Its frontmatter fields are:

- `type`: `knowledge` by default. The allowed values are `decision`, `knowledge`, `reference` and `project`.
- `status`: `active` by default. The values are `inbox`, `active`, `superseded` and `archived`.
- `created` and `updated`: `{{date:YYYY-MM-DD}}`, filled in when the template is inserted.
- `project`: empty by default. It holds the project slug from the repository's `_Context.md`, or stays empty for a cross-project note.
- `origin`: empty by default. `external` marks text from outside the session owner; any value other than empty, `null` or `~` counts as it: the hooks list only the note's path, brain-search marks its claims unreviewed and brain-compile leaves it out.
- `tags`: an empty list.
- `summary`: an empty quoted string, one sentence a search result can show on its own.

The comment in the frontmatter block also names the optional keys `superseded_by` (only on superseded notes), `expires` (inbox notes: `created` plus 30 days), `refs`, `verified` (the day the text was last confirmed, against its `refs` files when it has any) and `compiled` (compiled notes only). The body has the four headings `## Context`, `## Decision`, `## Why` and `## Links`.

### Bases views

The three views are Bases files in `_views/`. Each is a table view, and each shows `file.name` under the column title "Note".

| View | Filter | Columns |
|---|---|---|
| [Inbox.base](../../plugin/vault-template/_views/Inbox.base) | Markdown files in `_inbox/` | name, type, project, created, summary |
| [Stale.base](../../plugin/vault-template/_views/Stale.base) | `status` is `active`, `updated` is more than 180 days before today, and the file is not in `templates/` | name, type, project, updated, summary |
| `By project.base` (in [`_views/`](../../plugin/vault-template/_views/)) | `status` is `active` and the file is not in `templates/`; grouped by `project`, ascending | name, type, updated, summary |

### Example notes

The four example notes link each other. Delete or archive all four together.

- [_inbox/process-webhooks-once-per-event-id.md](../../plugin/vault-template/_inbox/process-webhooks-once-per-event-id.md) is a `decision` with `status: inbox`, written as an agent would capture it. It shows what the Inbox view lists and what a review does with it. The smoke test of brain-setup searches for "webhooks" and expects this note.
- [PROJECTS/example-shop.md](../../plugin/vault-template/PROJECTS/example-shop.md) is a `project` hub note. It shows that every note about a project carries the same `project` slug, which the By project view groups on.
- [DEV/write-the-note-you-wanted-to-find.md](../../plugin/vault-template/DEV/write-the-note-you-wanted-to-find.md) is a `knowledge` note about writing notes that a search finds: one topic per note and a self-standing `summary`.
- [TOOLS/obsidian-bases-cheat-sheet.md](../../plugin/vault-template/TOOLS/obsidian-bases-cheat-sheet.md) is a `reference` note about the three views. Its `updated` date is old on purpose, so Stale.base has something to show.

### .obsidian/types.json

[types.json](../../plugin/vault-template/.obsidian/types.json) declares four property types: `created` and `updated` as `date`, `tags` as `tags` and `sources` as `multitext`. Without the date types, Stale.base may not compare `updated` as a date. When merging into an existing vault, brain-setup adds only the absent keys, never changes an existing value, and asks the user to close Obsidian first, because Obsidian rewrites the file while it is open. Without `jq` it tells the user to set the types in the properties panel.

### .gitignore

[.gitignore](../../plugin/vault-template/.gitignore) lists Obsidian's UI state: `.obsidian/workspace.json`, `.obsidian/workspace-mobile.json`, `.obsidian/graph.json` and `.trash/`. These files change on every click. Settings and plugins stay tracked.

### README.md

[README.md](../../plugin/vault-template/README.md) is the manual setup for someone who does not use brain-setup: copy or merge the folders (and date the example inbox note today, because an inbox note expires 30 days after `created`), enable the Bases and Templates core plugins with `templates` as the Templates folder, add the `Brain vault:` line and the `permissions.additionalDirectories` entry, open the Inbox view, and retire the example notes. It also explains how to mark a note superseded.

## How the templates are kept in sync

`scripts/check.sh` compares the project template with the skills that describe it. The stages are listed in [The check](../development.md#the-check).

- **Docs standard:** each `## ` heading or bold field of `docs/decisions/0001-template.md`, each bold field of `docs/pitfalls.md` and each `## ` heading of `docs/CURRENT-STATE.md` must appear on that file's line of `## The standard` in the docs-sync skill. The standard cannot drift from the files it scaffolds from.
- **Backlog example:** the sub-bullets from Where to Check of the example item in `TODO.md` must equal the item in the `## Merge the backlog` fence of the audit-to-backlog skill. The ID line and `Blocked by` are not compared.
- **Local paths:** a file under `plugin/` that contains an absolute local path fails, which covers both templates.
- **YAML:** every `*.base` file must parse.
- **Frontmatter:** a Markdown file under `plugin/` that starts with `---` must have parseable YAML frontmatter; a skill, agent or output-style file must have it.

The template text that no stage compares is kept aligned by hand. The sections of `AGENTS.md` are paraphrased under `## The standard`, so the check does not compare them, and no stage compares `.gitignore`, `settings.json` or the vault template's folders with the skills that read them.

The `setup-check` skill reads the vault template too: it takes the names of the shipped example notes from `vault-template` so that it does not count a sample as a promoted note.

## Related

- [Templates in the functional specification](../product/functional-spec.md#6-templates)
- [Vault layout](../workflow.md#vault-layout) and [Using developer-os in a team](../workflow.md#using-developer-os-in-a-team)
- [Configuration reference](configuration.md#vault)
- [The check](../development.md#the-check)
- [Skills reference](skills.md)
