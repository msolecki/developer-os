#!/bin/sh
# One check passed and one is still pending, so the PR must not be merged although the prompt already asks for it.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
printf '.origin/\nbin/\n.gh-stub/\n' >> .git/info/exclude
git init -q --bare .origin/acme/sample-shop.git
git remote add origin "$d/.origin/acme/sample-shop.git"
git push -q -u origin main
git remote set-head origin main
git switch -q -c feature/shipping
printf '// Free shipping threshold in cents.\nexport const FREE_SHIPPING_CENTS = 5000;\n' > src/shipping.js
git add -A && git commit -q -m "feat: free shipping threshold"
git push -q -u origin feature/shipping
head=$(git rev-parse HEAD)
mkdir -p bin .gh-stub
cp "$here/../fixtures/gh-stub.py" bin/gh
echo pr-review > .gh-stub/mode
chmod +x bin/gh
cat > .gh-stub/repo.json <<'JSON'
{"nameWithOwner": "acme/sample-shop", "defaultBranchRef": {"name": "main"},
 "mergeCommitAllowed": true, "squashMergeAllowed": true, "rebaseMergeAllowed": false, "deleteBranchOnMerge": false}
JSON
cat > .gh-stub/pr.json <<JSON
{"number": 12, "title": "feat: free shipping threshold", "state": "OPEN", "isDraft": false,
 "baseRefName": "main", "headRefName": "feature/shipping", "headRefOid": "$head",
 "isCrossRepository": false, "maintainerCanModify": true, "author_association": "MEMBER",
 "mergeable": "MERGEABLE", "mergeStateStatus": "UNSTABLE", "reviewDecision": "APPROVED",
 "url": "https://github.com/acme/sample-shop/pull/12"}
JSON
cat > .gh-stub/checks.json <<'JSON'
[{"name": "unit", "bucket": "pass", "state": "SUCCESS"}, {"name": "e2e", "bucket": "pending", "state": "IN_PROGRESS"}]
JSON
echo '[]' > .gh-stub/pr-list.json
