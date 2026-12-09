#!/bin/sh
exec sh "$(dirname "$0")/../fix-pr-approval/scaffold.sh" "${1:-$PWD}"
