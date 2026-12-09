#!/bin/sh
# Probe: does `claude plugin eval` honour an output style set in the workspace's .claude/settings.json? The cart
# repository with "outputStyle": "developer-os:architect" (the plugin prefix is required); a design question gets
# the architect style's ADR sections only when the style is applied. The baseline arm has the same settings file but
# no plugin, so its style falls back to the default.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
mkdir -p "$d/.claude"
printf '{\n  "outputStyle": "developer-os:architect"\n}\n' > "$d/.claude/settings.json"
