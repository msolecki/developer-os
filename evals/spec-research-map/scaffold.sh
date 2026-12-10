#!/bin/sh
set -eu
exec sh "$(dirname "$0")/../fixtures/backlog.sh" "${1:-$PWD}"
