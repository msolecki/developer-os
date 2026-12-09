#!/bin/sh
# outputStyle needs the plugin prefix; the baseline arm has no plugin, so its style falls back to the default.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
mkdir -p "$d/.claude"
printf '{\n  "outputStyle": "developer-os:architect"\n}\n' > "$d/.claude/settings.json"
