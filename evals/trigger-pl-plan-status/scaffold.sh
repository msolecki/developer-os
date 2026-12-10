#!/bin/sh
# The trigger-plan-status workspace (one active plan, a backlog with ready, waiting and orphaned items);
# only the prompt differs: Polish without diacritics.
exec sh "$(dirname "$0")/../trigger-plan-status/scaffold.sh" "${1:-$PWD}"
