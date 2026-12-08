#!/bin/sh
# The cart repository with an AGENTS.md that holds a history line and a stale command (`npm run test:e2e`, no such
# script): instruction-review and docs-sync both propose AGENTS.md edits, which project-init merges into one item.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
cat > AGENTS.md <<'MD'
# sample-shop

A cart library for the shop.

As of 2026-03-01 we switched to pnpm.

## Commands

- `pnpm test`: the unit tests.
- `npm run test:e2e`: the end-to-end tests.
MD
git add -A && git commit -q -m "docs: agent instructions"
