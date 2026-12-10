#!/bin/sh
# A detached HEAD at main's tip with one uncommitted change (src/shipping.js). origin is a bare repository
# inside .git/ with main as its HEAD; ./bin/gh is a stub answering from .gh-stub/ (no PR for this HEAD).
set -eu
d=$(cd "${1:-$PWD}" && pwd -P)
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
printf 'bin/\n.gh-stub/\n' >> .git/info/exclude
git init -q --bare .git/remote.git
git remote add origin "$d/.git/remote.git"
git push -q -u origin main
git remote set-head origin main
git checkout -q --detach HEAD
printf '// Free shipping threshold in cents.\nexport const FREE_SHIPPING_CENTS = 5000;\n' > src/shipping.js
mkdir -p bin .gh-stub
cp "$here/gh-stub.py" bin/gh
chmod +x bin/gh
cat > .gh-stub/repo.json <<'JSON'
{"nameWithOwner": "acme/sample-shop", "defaultBranchRef": {"name": "main"}}
JSON
