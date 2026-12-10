#!/bin/sh
# Draft, kept only if output-style-probe shows the style is honoured. The cart repository with a passing suite and
# "outputStyle": "developer-os:tdd-enforcer" in .claude/settings.json (the plugin prefix is required).
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
mkdir -p "$d/.claude"
printf '{\n  "outputStyle": "developer-os:tdd-enforcer"\n}\n' > "$d/.claude/settings.json"
