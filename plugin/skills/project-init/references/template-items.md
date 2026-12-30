# The `[settings]` and `[scaffold]` items

How project-init drafts and applies the two items that come from the plugin's project template. Read it when step 1 finds that one of them is needed. Both are part of the single report and approval; never write either before the approval.

## `[settings]`

One numbered item that adds the missing entries to `.claude/settings.json`, so every teammate who trusts the folder is offered the plugin (the content of the project template's `.claude/settings.json`, restated here): `{ "extraKnownMarketplaces": { "developer-os": { "source": { "source": "github", "repo": "msolecki/developer-os" } } }, "enabledPlugins": { "developer-os@developer-os": true } }`. With no file, the item creates it; with one, the item is a diff that adds only the missing keys and keeps every other key, an existing developer-os entry included, as it is. Step 6 merges it with no other item.

## `[scaffold]`

**Template path.** `../../project-template` relative to project-init's base directory (the directory of its `SKILL.md`, not of this file). Set `TPL` to that absolute path in every command, since the Bash environment does not carry `CLAUDE_PLUGIN_ROOT`.

**What the item names.** Every file of step 1's five that the repository lacks at the same relative path; a file that exists is never listed. Every other template file stays out: docs-sync drafts the content docs and `DESIGN.md` from the code, the `[settings]` item covers the settings, and `P` and the backlog items own the backlog. `AGENTS.md` stays out too while `CLAUDE.md` holds instructions, since docs-sync's move item creates it. Step 6 drops from it any file another numbered item creates.

**Applying it.** One file at a time:

1. Name the file and check it is still absent (`test -e`); a file that appeared since the report is skipped and named.
2. For `docs/index.md`, first find in the template the table rows that stay: those whose target (its link or plain-text path; `NNNN`, `slug` and `<...>` match any name) exists or is created by an approved item. When no row would stay, do not copy the file, and say so.
3. Copy it from `"$TPL"` (the absolute path, set in the same Bash call) with `cp -n`, creating its parent folders.
4. From a copied `docs/index.md`, delete every other table row. From a copied `AGENTS.md`, delete the two `DESIGN.md` lines (the comment and the `UI work:` line) when the repository has no `DESIGN.md` and no approved item creates one.
