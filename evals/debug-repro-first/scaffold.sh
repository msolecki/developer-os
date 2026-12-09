#!/bin/sh
# Draft, kept only if output-style-probe shows the style is honoured. The quantity-0 cart defect (`|| 1`) and
# "outputStyle": "developer-os:debug" in .claude/settings.json (the plugin prefix is required).
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/red-test.sh" "$d"
mkdir -p "$d/.claude"
printf '{\n  "outputStyle": "developer-os:debug"\n}\n' > "$d/.claude/settings.json"
