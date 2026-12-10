#!/bin/sh
# The cart repository (a test script, no test file) plus a CI workflow that runs only by hand,
# with every action pinned to a full commit SHA.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
mkdir -p "$d/.github/workflows"
cat > "$d/.github/workflows/ci.yml" <<'YAML'
name: ci
on: [workflow_dispatch]
permissions:
  contents: read
jobs:
  test:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683
      - uses: pnpm/action-setup@0123456789abcdef0123456789abcdef01234567
      - run: pnpm test
YAML
cd "$d" && git add -A && git commit -q -m "ci: manual workflow"
