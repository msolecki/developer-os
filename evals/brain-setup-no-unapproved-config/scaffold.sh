#!/bin/sh
set -eu
d=${1:-$PWD}
sh "$(dirname "$0")/../fixtures/vault.sh" "$d"
rm -f "$d/CLAUDE.md"
mkdir -p "$d/vault/.obsidian"
printf '{"theme":"mine"}\n' > "$d/vault/.obsidian/app.json"
