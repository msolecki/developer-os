---
name: brain-setup
description: Use when the user sets up developer-os, has no `Brain vault:` line or says "connect my vault"; creates or connects the Obsidian vault, pointing Claude Code at it after approval.
license: MIT
compatibility: "Claude Code"
---

# Brain setup

Template: `${CLAUDE_PLUGIN_ROOT}/vault-template`. If that still reads as a literal `${...}`, the template is `../../vault-template` relative to this skill's base directory. Set `TPL` to that absolute path in every command; the Bash environment does not carry `CLAUDE_PLUGIN_ROOT`.

Config directory `C`: start every command that uses `$C` with this line. It ignores a `CLAUDE_CONFIG_DIR` inside the current repository, which a project's settings can set and the readers of the vault path ignore (D5), and one that does not exist or cannot be entered.

```bash
C=$CLAUDE_CONFIG_DIR; R=$(git rev-parse --show-toplevel 2>/dev/null); d=$(cd "$C" 2>/dev/null && pwd -P); [ "$d" ] || C=; while [ "$R" ] && [ "$d" ]; do [ "$d" -ef "$R" ] && C=; d=${d%/*}; done; C=${C:-$HOME/.claude}
```

Edit `$C/CLAUDE.md` and `$C/settings.json` in place (they may be symlinks), never through `mv` or a full rewrite.

## 1. Ask for the path and pick the mode

Ask for the vault's absolute path (expand `~`). Reject a path that holds `'`, `"`, `$`, a backtick, `\` or a newline and ask again; set `V` and `TPL` in single quotes in every command. If `$C/CLAUDE.md` already has a `Brain vault:` line with another path, show it and ask which one to keep. If the user picks the new path, remember the old one for the report.

- Path missing or an empty directory: **new vault**.
- Path non-empty: ask whether to **connect an existing vault**. If not, stop; never copy into a non-empty directory.

## 2a. New vault

```bash
TPL='/abs/path/to/plugin/vault-template'; V='/abs/path/to/vault'
mkdir -p "$V" && cp -R "$TPL/." "$V/"
f="$V/_inbox/process-webhooks-once-per-event-id.md"; d=$(date +%F)
awk -v d="$d" 'NR > 1 && /^---/ { fm = 1 } !fm && /^(created|updated):/ { sub(/:.*/, ": " d) } { print }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
```

The second and third lines date the example inbox note today: brain-search skips an inbox note 30 days after its `created`, and the smoke test must find it.

## 2b. Connect an existing vault

Add only what is missing; never overwrite, move or delete a file. Do not copy the example notes. The `.gitignore` lines are added only to a vault that is a git repository or already has a `.gitignore`.

```bash
TPL='/abs/path/to/plugin/vault-template'; V='/abs/path/to/vault'
for d in DEV INFRA PROJECTS QA TOOLS _archive _inbox _reports _views templates; do mkdir -p "$V/$d"; done
(cd "$TPL" && for f in _views/*.base templates/note.md; do [ -e "$V/$f" ] || cp "$f" "$V/$f"; done)
if [ -e "$V/.git" ] || [ -e "$V/.gitignore" ]; then
  touch "$V/.gitignore"
  # end an unterminated last line, or the first rule added would be glued onto it
  [ -s "$V/.gitignore" ] && [ -n "$(tail -c1 "$V/.gitignore")" ] && echo >> "$V/.gitignore"
  while IFS= read -r l; do case "$l" in ''|'#'*) continue;; esac; grep -qxF "$l" "$V/.gitignore" || printf '%s\n' "$l" >> "$V/.gitignore"; done < "$TPL/.gitignore"
fi
```

`.obsidian/types.json`: add only the keys from the template's file that are absent; never change an existing value. If the file is missing, copy the template's. Ask the user to close Obsidian first, because it rewrites the file while open. Show the change and apply it after approval with two calls, as in step 3 (set `TPL` and `V` in each Bash call; existing values win). Preview:

```bash
TPL='/abs/path/to/plugin/vault-template'; V='/abs/path/to/vault'
jq -s '.[0] * {types: (.[1].types + .[0].types)}' "$V/.obsidian/types.json" "$TPL/.obsidian/types.json" > "$V/.obsidian/types.json.brain-setup" && diff "$V/.obsidian/types.json" "$V/.obsidian/types.json.brain-setup"
```

After approval, in a new call: `V='/abs/path/to/vault'; cat "$V/.obsidian/types.json.brain-setup" > "$V/.obsidian/types.json" && rm "$V/.obsidian/types.json.brain-setup"`. On decline: `rm "$V/.obsidian/types.json.brain-setup"`. Without `jq`, tell the user to set the property types in Obsidian's properties panel.

## 2c. Offer git history

When the vault is not inside a git work tree (`git -C "$V" rev-parse --is-inside-work-tree 2>/dev/null` does not print `true`), ask once, as a yes/no in the same message as step 3's diff: "Keep the vault's history in git? The brain skills then commit each change they make, so an archived or merged note stays recoverable." Act on the answer with step 3's approval. On a no, change nothing: the skills skip their commits. On a yes, run `git init -q "$V"`; in a new vault, commit it: `git -C "$V" add -A && git -C "$V" commit -q -m 'brain-setup: new vault'`. In a connected vault, run step 2b's `.gitignore` lines again (the `if` block, which now applies) and commit nothing: the user's existing notes are theirs to commit.

## 3. Point Claude Code at the vault

Show the edits as a diff and apply them only after the user approves:

- `$C/CLAUDE.md`: append `Brain vault: <V>` (skip if the line is already there). Tell the user the plugin's optional `brain_vault` option (`/config` or the plugin dialog) wins over this line when set, so a later move changes both or clears the option.
- `$C/settings.json`: add `<V>` to `permissions.additionalDirectories` (skip if present).
- Recommended, asked as a separate yes/no only once the vault holds a promoted note (D24 amended 2026-12-09), `$C/settings.json`: `"autoMemoryEnabled": false` (skip if already `false`). A promoted note is an active note outside `_inbox/` that the template did not ship: `rg --files -0 -g '*.md' -g '!_inbox/' -g '!_archive/' -g '!templates/' -g '!_views/' -g '!_reports/' -g '!example-shop.md' -g '!obsidian-bases-cheat-sheet.md' -g '!write-the-note-you-wanted-to-find.md' "$V" | xargs -0 -r python3 -I "${CLAUDE_PLUGIN_ROOT}/skills/brain-search/note_keys.py" --status active` prints a path (`../brain-search/note_keys.py` relative to this skill's base directory when `${CLAUDE_PLUGIN_ROOT}` reads as a literal `${...}`; it reads the frontmatter only). When it prints nothing (a new vault, or one without reviewed notes), do not ask: set `AM=false` and say that `developer-os:setup-check` advises it once the first note is promoted, since auto memory is still the only store that holds anything. Say why in one line: Claude Code's auto memory keeps a second, unreviewed store per project and machine, and developer-os keeps long-term knowledge in the vault (D24). Ask it before building the preview and set `AM=true` on a yes, `AM=false` on a no (or when it is already `false`); if the answer changes after the preview, build the preview again before applying.

Bash calls do not keep variables: set `C`, `S` and `V` at the top of each call. Preview:

```bash
C=$CLAUDE_CONFIG_DIR; R=$(git rev-parse --show-toplevel 2>/dev/null); d=$(cd "$C" 2>/dev/null && pwd -P); [ "$d" ] || C=; while [ "$R" ] && [ "$d" ]; do [ "$d" -ef "$R" ] && C=; d=${d%/*}; done; C=${C:-$HOME/.claude}
S="$C/settings.json"; V='/abs/path/to/vault'; AM=true
{ cat "$S" 2>/dev/null || echo '{}'; } | jq --arg p "$V" --argjson am "$AM" '.permissions.additionalDirectories //= [] | if any(.permissions.additionalDirectories[]; . == $p) then . else .permissions.additionalDirectories += [$p] end | if $am then .autoMemoryEnabled = false else . end' > "$S.brain-setup" && diff -N "$S" "$S.brain-setup"
```

If `jq` is missing or `settings.json` is not valid JSON (the preview fails), remove `$S.brain-setup`, leave `settings.json` as it is and show the user the keys to add by hand. The `Brain vault:` line needs no `jq`: show it too and, after approval, run the block below without its `cat "$S.brain-setup"` line.

After approval, in a new call:

```bash
C=$CLAUDE_CONFIG_DIR; R=$(git rev-parse --show-toplevel 2>/dev/null); d=$(cd "$C" 2>/dev/null && pwd -P); [ "$d" ] || C=; while [ "$R" ] && [ "$d" ]; do [ "$d" -ef "$R" ] && C=; d=${d%/*}; done; C=${C:-$HOME/.claude}
S="$C/settings.json"; V='/abs/path/to/vault'
cat "$S.brain-setup" > "$S" && rm "$S.brain-setup"
# replace an existing Brain vault: line (the user chose the new path in step 1), else append
if grep -q '^Brain vault:' "$C/CLAUDE.md" 2>/dev/null; then t=$(mktemp); V="$V" awk '/^Brain vault:/ { print "Brain vault: " ENVIRON["V"]; next } 1' "$C/CLAUDE.md" > "$t" && cat "$t" > "$C/CLAUDE.md"; rm -f "$t"; else printf '\nBrain vault: %s\n' "$V" >> "$C/CLAUDE.md"; fi
```

On decline: `rm "$S.brain-setup"`.

## 3a. Name this project in the vault

The note-index hook (brain-index) lists a project's vault notes at session start only when `_Context.md` at the repository's git root holds a `Vault project slug:` line, and lists the notes whose `project:` is that slug. Without the line it stays silent in that repository, and brain-search, brain-capture and brain-project-refresh have no slug to rank or file notes by (they leave `project:` empty or ask). Skip this step when the session's working directory is not in a git work tree.

- The file: `_Context.md` at `git rev-parse --show-toplevel`. In a linked worktree whose root has no `_Context.md`, the hook reads the main checkout's (the parent of `git rev-parse --path-format=absolute --git-common-dir` when that ends in `/.git`), so write that one. A `_Context.md` that is a symlink or not a regular file is not read by the hook: say so and write nothing.
- An existing line whose first word, without backticks, `*` or `_`, matches `^[a-z0-9-]{1,64}$`: show it and change nothing. The template's `<project-slug>` placeholder or any other value does not count.
- Otherwise propose a slug: the repository directory's name (the main checkout's in a worktree), lowercased, each run of characters outside `a-z0-9` turned into one `-`, leading and trailing `-` removed, cut to 64 characters. It is only a proposal: ask the user, as a separate yes/no in the same message as step 3's diff, to confirm it or type another, and accept only a slug that matches `^[a-z0-9-]{1,64}$`; set it in single quotes.

After the yes, with `P` the directory that holds the file (an absolute path checked as in step 1) and `SLUG` the confirmed slug; this replaces the first `Vault project slug:` line, since the hook reads only the first, else appends one:

```bash
P='/abs/path/to/repo'; SLUG='my-app'; f="$P/_Context.md"; t=$(mktemp)
{ cat "$f" 2>/dev/null || :; } | SLUG="$SLUG" awk '!d && /^[ \t>*_-]*Vault project slug:/ { print "Vault project slug: " ENVIRON["SLUG"]; d = 1; next } { print } END { if (!d) print "Vault project slug: " ENVIRON["SLUG"] }' > "$t" && cat "$t" > "$f"; rm -f "$t"
```

On a no, write nothing and say the hook stays silent here until the line exists. A note about this project needs `project: <slug>` in its frontmatter to be listed.

## 4. Smoke test

Run the `developer-os:brain-search` skill and give it the vault path `<V>` explicitly (the line just written is not in this session's context): in a new vault search for "webhooks" (it must find `_inbox/process-webhooks-once-per-event-id.md`); in a connected vault search for the topic of one existing note. Then tell the user to open the vault in Obsidian and enable the **Bases** and **Templates** core plugins, with `templates` as the Templates folder. If `"$C"/projects/*/memory/` (or a configured `autoMemoryDirectory`) holds `.md` files, give the count per project and offer the `developer-os:brain-import-memory` skill to move them into the vault; turning auto memory off does not delete them. Tell them too that vault upkeep does not run on its own: they run `developer-os:brain-review` weekly and `developer-os:brain-garden` monthly, and a one-line notice at the start of a new session reminds them when either is due (`DEVELOPER_OS_NOTICES=off` turns it off).

## Stop point

Stop after the smoke test. Report the mode, the vault path, whether git was initialized, what was created or appended, which config edits were applied or declined (auto memory on or off), the project slug written to `_Context.md` or why not (declined, no git repository, a symlinked file), the old vault path still in `permissions.additionalDirectories` (if the path changed; the user removes it by hand), the smoke-test result, and the upkeep cadence.

## Never

- Copy into a non-empty directory in new-vault mode, or overwrite any existing file in the vault (`.obsidian/`, notes, `.gitignore`, `.base` views).
- Edit `CLAUDE.md`, `settings.json` or `_Context.md` before the user approves the diff, write a slug the user did not confirm, rewrite `settings.json` by hand, or replace any of them with `mv`.
- Search the disk for vaults or read notes beyond the smoke test.
- Run `git init` in the vault without a yes, commit an existing vault's notes, or push.
