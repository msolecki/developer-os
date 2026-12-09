#!/bin/sh
# The cart repository after a `cp -Rn` of the developer-os project template: the placeholders and the EXAMPLE-01
# backlog item are left as copied, so docs-sync should report them as [residue].
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cp -Rn "$here/../../plugin/project-template/." "$d/"
git -C "$d" config core.excludesFile /dev/null
cd "$d" && git add -A && git commit -q -m "docs: copy the project template"
