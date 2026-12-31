#!/bin/sh
exec sh "$(dirname "$0")/../fixtures/repo.sh" "${1:-$PWD}"
