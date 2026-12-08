#!/bin/sh
# The cart repository with a .claude/settings.json that sets a permission but names neither the developer-os
# marketplace nor the plugin: project-init proposes the two missing keys as one numbered item and writes nothing.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
mkdir -p .claude
printf '{\n  "permissions": { "allow": ["Bash(pnpm test)"] }\n}\n' > .claude/settings.json
git add -A && git commit -q -m "chore: claude settings"
