#!/bin/sh
# The one-commit cart repository: no CI, no secret scanning, no env module, so the baseline has gaps to name.
exec sh "$(dirname "$0")/../fixtures/repo.sh" "${1:-$PWD}"
