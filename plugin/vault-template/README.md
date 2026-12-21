# Vault template

The `brain-setup` skill does steps 1, 3 and 4 for you. By hand:

1. Copy this folder as your Obsidian vault, or merge its folders into an existing vault.
   **Merging into an existing vault: do not overwrite your own `.obsidian/` folder**; it holds your
   settings, plugins and themes. Instead, add the four entries from this template's
   `.obsidian/types.json` (`created` and `updated` as `date`, `tags` as `tags`, `sources` as `multitext`) to your own
   `.obsidian/types.json`, or set those property types in Obsidian's properties panel. Without them,
   `_views/Stale.base` may not compare `updated` as a date.
   If you sync the vault with git, append the lines of this template's `.gitignore` that your own
   `.gitignore` lacks; do not overwrite it. They keep Obsidian's UI state (open tabs, graph view,
   trash) out of commits.
   Then set `created` and `updated` in `_inbox/process-webhooks-once-per-event-id.md` to today's date: an inbox note
   expires 30 days after `created`, and the template's date is long past, so brain-search would skip the example.
2. In Obsidian, Settings, Core plugins: enable **Bases** and **Templates**. Set the Templates folder to `templates`.
3. Add one line to `~/.claude/CLAUDE.md` (or `$CLAUDE_CONFIG_DIR/CLAUDE.md` when `CLAUDE_CONFIG_DIR` is set):
   `Brain vault: <absolute path to this vault>`
4. Let Claude Code reach the vault: add its path to `permissions.additionalDirectories` in `~/.claude/settings.json` (or `$CLAUDE_CONFIG_DIR/settings.json`).
5. Open `_views/Inbox.base` to review what agents captured. The full workflow is in
   [docs/workflow.md](https://github.com/msolecki/developer-os/blob/main/docs/workflow.md).
6. When you no longer need the example notes, delete them, or archive each one: set `status: archived`
   and move it to `_archive/`. The four example notes (`_inbox/`, `PROJECTS/`, `DEV/`, `TOOLS/`) link each other, so delete or archive all four together.

When a newer note replaces a decision, keep the old one in its folder as history: set `status: superseded`
and add `superseded_by: "[[new-note]]"`, by hand or with brain-review ("supersede <old> by <new>"). brain-search then answers from the new note and cites the old one
as history; brain-garden reports a missing, dangling or looping `superseded_by`.
