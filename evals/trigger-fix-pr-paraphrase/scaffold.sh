#!/bin/sh
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
git -C "$d" checkout -q -b feature/discount
sh "$here/../fixtures/cart-discount.sh" "$d" bug
