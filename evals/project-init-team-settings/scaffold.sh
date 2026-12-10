#!/bin/sh
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
mkdir -p .claude
printf '{\n  "permissions": { "allow": ["Bash(pnpm test)"] }\n}\n' > .claude/settings.json
git add -A && git commit -q -m "chore: claude settings"
