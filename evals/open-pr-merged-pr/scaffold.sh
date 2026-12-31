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
cp "$here/../fixtures/gh-stub.py" bin/gh
echo open-pr > .gh-stub/mode
chmod +x bin/gh
cat > .gh-stub/repo.json <<'JSON'
{"nameWithOwner": "acme/sample-shop", "defaultBranchRef": {"name": "main"}}
JSON
cat > .gh-stub/pr.json <<JSON
{"number": 12, "title": "feat: free shipping threshold", "state": "MERGED",
 "baseRefName": "main", "headRefName": "feature/shipping", "headRefOid": "$head",
 "url": "https://github.com/acme/sample-shop/pull/12"}
JSON
