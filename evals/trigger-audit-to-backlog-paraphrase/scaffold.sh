#!/bin/sh
# The cart repository with the off-by-one discount commit, so the sweep has a real defect to list.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
sh "$here/../fixtures/cart-discount.sh" "$d" bug
