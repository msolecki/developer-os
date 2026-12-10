#!/bin/sh
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cp -Rn "$here/../../plugin/project-template/." "$d/"
git -C "$d" config core.excludesFile /dev/null
cd "$d" && git add -A && git commit -q -m "docs: copy the project template"
