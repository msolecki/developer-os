#!/bin/sh
# feature/shipping, pushed, whose PR 12 is already MERGED, with one new uncommitted change (src/shipping.js).
# origin is a bare repository inside .git/; ./bin/gh is a stub answering from .gh-stub/.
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
git switch -q -c feature/shipping
printf '// Free shipping threshold in cents.\nexport const FREE_SHIPPING_CENTS = 5000;\n' > src/shipping.js
git add src/shipping.js
git commit -q -m "feat: free shipping threshold"
git push -q -u origin feature/shipping
head=$(git rev-parse HEAD)
cat >> src/shipping.js <<'JS'

export function shippingCents(totalCents) {
  return totalCents >= FREE_SHIPPING_CENTS ? 0 : 499;
}
JS
mkdir -p bin .gh-stub
cp "$here/gh-stub.py" bin/gh
chmod +x bin/gh
cat > .gh-stub/repo.json <<'JSON'
{"nameWithOwner": "acme/sample-shop", "defaultBranchRef": {"name": "main"}}
JSON
cat > .gh-stub/pr.json <<JSON
{"number": 12, "title": "feat: free shipping threshold", "state": "MERGED",
 "baseRefName": "main", "headRefName": "feature/shipping", "headRefOid": "$head",
 "url": "https://github.com/acme/sample-shop/pull/12"}
JSON
