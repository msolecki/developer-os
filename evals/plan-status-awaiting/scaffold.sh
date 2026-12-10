#!/bin/sh
exec sh "$(dirname "$0")/../implement-backlog-awaiting/scaffold.sh" "${1:-$PWD}"
