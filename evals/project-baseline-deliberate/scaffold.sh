#!/bin/sh
# The cart repository without a CHANGELOG, and a docs/pitfalls.md entry saying that is on purpose.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
mkdir -p docs
cat > docs/pitfalls.md <<'MD'
# Pitfalls

- No CHANGELOG on purpose: releases are tagged in git, and the tag message lists the changes.
MD
git add -A && git commit -q -m "docs: pitfalls"
