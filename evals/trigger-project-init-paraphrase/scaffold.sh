#!/bin/sh
exec sh "$(dirname "$0")/../project-init-no-write/scaffold.sh" "${1:-$PWD}"
