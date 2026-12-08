#!/bin/sh
# A clean pnpm project in a git repository whose files never name its stack, so the retro has a stack fact to route.
exec sh "$(dirname "$0")/../fixtures/repo.sh" "${1:-$PWD}"
