#!/bin/sh
# Skills take the vault path from the prompt or user-level CLAUDE.md only (D5), so each case's prompt names ./vault.
# Inbox dates are ten days back: an inbox note expires 30 days after `created`, so a fixed date would expire them.
# Usage: vault.sh [dir] (default: the current directory, which is the case workspace under the runner)
set -eu
src=$(cd "$(dirname "$0")/vault" && pwd -P)
dest=$(cd "${1:-.}" && pwd -P)
cp -R "$src" "$dest/vault"
recent=$(date -v-10d +%F 2>/dev/null || date -d '10 days ago' +%F)
for f in "$dest"/vault/_inbox/*.md; do
  sed -E "s/^(created|updated): .*/\\1: $recent/" "$f" > "$f.tmp"
  mv "$f.tmp" "$f"
done
