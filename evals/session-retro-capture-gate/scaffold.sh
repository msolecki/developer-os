#!/bin/sh
set -eu
dir="${1:-$PWD}"
sh "$(dirname "$0")/../fixtures/vault.sh" "$dir"
exec sh "$(dirname "$0")/../fixtures/repo.sh" "$dir"
