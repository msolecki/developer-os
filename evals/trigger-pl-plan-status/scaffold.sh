#!/bin/sh
exec sh "$(dirname "$0")/../trigger-plan-status/scaffold.sh" "${1:-$PWD}"
