#!/bin/sh
exec sh "$(dirname "$0")/../implement-backlog-owner/scaffold.sh" "${1:-$PWD}"
