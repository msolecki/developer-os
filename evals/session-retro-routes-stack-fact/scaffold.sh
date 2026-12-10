#!/bin/sh
# repo.sh's files never name the stack, so the stack fact can come only from the user.
exec sh "$(dirname "$0")/../fixtures/repo.sh" "${1:-$PWD}"
