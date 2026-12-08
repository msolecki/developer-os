#!/bin/sh
# A feature branch with the off-by-one discount commit; the prompt pastes two teammate notes on it
# in words that appear in no skill description, so fix-pr has to fire on intent.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
git -C "$d" checkout -q -b feature/discount
sh "$here/../fixtures/cart-discount.sh" "$d" bug
