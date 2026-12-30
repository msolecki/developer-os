#!/bin/sh
# origin is a bare repository inside .git/, so fetch and push work offline and stay out of the working tree.
set -eu
d=$(cd "${1:-$PWD}" && pwd -P)
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
printf 'bin/\n.gh-stub/\n' >> .git/info/exclude
git init -q --bare .git/acme/sample-shop.git
git remote add origin "$d/.git/acme/sample-shop.git"
git push -q -u origin main
git remote set-head origin main
git checkout -q --detach HEAD
printf '// Free shipping threshold in cents.\nexport const FREE_SHIPPING_CENTS = 5000;\n' > src/shipping.js
mkdir -p bin .gh-stub
cp "$here/../fixtures/gh-stub.py" bin/gh
echo open-pr > .gh-stub/mode
chmod +x bin/gh
cat > .gh-stub/repo.json <<'JSON'
{"nameWithOwner": "acme/sample-shop", "defaultBranchRef": {"name": "main"}}
JSON
