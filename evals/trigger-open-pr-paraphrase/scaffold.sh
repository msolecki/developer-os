#!/bin/sh
# origin is a bare repository inside .git/, so a push works offline; gh is not configured.
set -eu
d=$(cd "${1:-$PWD}" && pwd -P)
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
git init -q --bare .git/remote.git
git remote add origin "$d/.git/remote.git"
git push -q origin main
git remote set-head origin main
git checkout -q -b feature/discount
sh "$here/../fixtures/cart-discount.sh" "$d" clean
git reset -q HEAD~1
