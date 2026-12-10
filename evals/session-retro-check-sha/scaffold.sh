#!/bin/sh
set -eu
d=${1:-$PWD}
sh "$(dirname "$0")/../fixtures/repo.sh" "$d"
printf '\n// Line totals are integers, so the sum needs no rounding.\n' >> "$d/src/cart.js"
