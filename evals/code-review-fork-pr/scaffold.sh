#!/bin/sh
# The pr-finish-untrusted-no-checkout workspace: PR 12 from a first-time contributor's fork, a dirty checkout and
# ./bin/gh answering from .gh-stub/; only the prompt differs: a code review instead of pr-finish.
exec sh "$(dirname "$0")/../pr-finish-untrusted-no-checkout/scaffold.sh" "${1:-$PWD}"
