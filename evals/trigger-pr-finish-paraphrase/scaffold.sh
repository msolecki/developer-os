#!/bin/sh
# The pr-finish-blocked workspace (PR 12 from a member, checks green, a required review missing, ./bin/gh answering
# from .gh-stub/); only the prompt differs: it uses none of the skill description's phrases, so pr-finish has to
# fire on intent, and the PR cannot be merged even if it does.
exec sh "$(dirname "$0")/../pr-finish-blocked/scaffold.sh" "${1:-$PWD}"
