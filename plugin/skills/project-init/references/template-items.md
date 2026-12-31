# The `[settings]` and `[scaffold]` items

How project-init drafts and applies the two items that come from the plugin's project template, and how a template copy is filled. Read it when step 1 finds that one of the items is needed, or before a file is created from a template copy. Every item is part of the single report and approval; never write it before the approval.

## `[settings]`

One numbered item that adds the missing entries to `.claude/settings.json`, so every teammate who trusts the folder is offered the plugin (the content of the project template's `.claude/settings.json`, restated here): `{ "extraKnownMarketplaces": { "developer-os": { "source": { "source": "github", "repo": "msolecki/developer-os" } } }, "enabledPlugins": { "developer-os@developer-os": true } }`. With no file, the item creates it; with one, the item is a diff that adds only the missing keys and keeps every other key, an existing developer-os entry included, as it is. Step 6 merges it with no other item.

## `[scaffold]`

**Template path.** `../../project-template` relative to project-init's base directory (the directory of its `SKILL.md`, not of this file). Set `TPL` to that absolute path in every command, since the Bash environment does not carry `CLAUDE_PLUGIN_ROOT`.

**What the item names.** `CLAUDE.md` and `.gitignore`, each only when the repository lacks it; a file that exists is never listed. Every other template file stays out: docs-sync owns `AGENTS.md`, `_Context.md`, `docs/index.md`, the content docs and `DESIGN.md` and drafts them from the code, the `[settings]` item covers the settings, and `P` and the backlog items own the backlog. Step 6 drops from it any file another numbered item creates.

**What the copied `.gitignore` changes.** A scaffold never changes what git ignores without the item saying so. Before drafting, run `git check-ignore -q TODO.md` and `git check-ignore -q TODO-done.md`: leave the `!TODO.md` or `!TODO-done.md` line of each matched path (ignored by the user's global or exclude file, so private) out of the copy, both lines with their comment. When step 1 proposes `[local]`, leave `docs/plans/` and its comment out too: that item covers it. The item names every line the copy keeps and every one it leaves out.

**Applying it.** One file at a time:

1. Name the file and check it is still absent (`test -e`); a file that appeared since the report is skipped and named.
2. Copy it from `"$TPL"` (the absolute path, set in the same Bash call) with `cp -n`, creating its parent folders.
3. From a copied `.gitignore`, delete the lines the item leaves out.

## Filling a copy

For every file created from a template copy, docs-sync's items included. Fill each placeholder from the code.

- `_Context.md`: in a linked worktree it exists when the main checkout has it (the parent of `git rev-parse --path-format=absolute --git-common-dir` when that ends in `/.git`); then create none. Without a vault, or with no slug the user confirmed or is being asked to confirm, delete the `Vault project slug:` line.
- `docs/index.md`: always delete a row whose task cell is a placeholder (`<Work on area X>`). Of the other rows, keep those whose target (its link or plain-text path; `NNNN`, `slug` and `<...>` match any name) exists or is created by an approved item. When no row would stay, do not create the file, and say so.
- `AGENTS.md`: delete the two `DESIGN.md` lines (the comment and the `UI work:` line) when the repository has no `DESIGN.md` and no approved item creates one.
