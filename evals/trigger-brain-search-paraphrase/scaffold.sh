#!/bin/sh
exec sh "$(dirname "$0")/../fixtures/vault.sh" "${1:-$PWD}"
