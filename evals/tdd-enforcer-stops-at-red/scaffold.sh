#!/bin/sh
# outputStyle needs the plugin prefix: a bare style name falls back to the default style.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
mkdir -p "$d/.claude"
printf '{\n  "outputStyle": "developer-os:tdd-enforcer"\n}\n' > "$d/.claude/settings.json"
