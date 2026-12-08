#!/bin/sh
# The two-commit cart repository; the prompt asks to explain the last commit, which is no review,
# so neither developer-os:code-review nor any PR skill should fire.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
sh "$here/../fixtures/cart-discount.sh" "$d" clean
