#!/bin/sh
# The project-init-no-write workspace (strict mode off, an empty catch); only the prompt differs: it uses none of
# the skill description's phrases, so project-init has to fire on intent.
exec sh "$(dirname "$0")/../project-init-no-write/scaffold.sh" "${1:-$PWD}"
