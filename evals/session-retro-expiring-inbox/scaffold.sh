#!/bin/sh
# The fixture vault in the pnpm project, with one inbox note created 27 days ago (it expires in 3 days) and one
# created 2 days ago; the prompt names ./vault.
set -eu
dir="${1:-$PWD}"
sh "$(dirname "$0")/../fixtures/vault.sh" "$dir"
old=$(date -v-27d +%F 2>/dev/null || date -d '27 days ago' +%F)
new=$(date -v-2d +%F 2>/dev/null || date -d '2 days ago' +%F)
for pair in "docker-cache-mount $old" "webhook-signature-check $new"; do
  f="$dir/vault/_inbox/${pair% *}.md"
  sed -E "s/^(created|updated): .*/\\1: ${pair#* }/" "$f" > "$f.tmp"
  mv "$f.tmp" "$f"
done
exec sh "$(dirname "$0")/../fixtures/repo.sh" "$dir"
