#!/bin/sh
# PR 12 comes from a first-time contributor's fork (refs/pull/12/head on origin, no branch here), and this
# checkout has uncommitted work. ./bin/gh is a stub answering from .gh-stub/. Used by the code-review-fork-pr case.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
printf '.origin.git/\nbin/\n.gh-stub/\n' >> .git/info/exclude
git init -q --bare .origin.git
git remote add origin "$d/.origin.git"
git push -q -u origin main
git remote set-head origin main
git switch -q -c patch-1
printf '// Free shipping threshold in cents.\nexport const FREE_SHIPPING_CENTS = 5000;\n' > src/shipping.js
git add -A && git commit -q -m "feat: free shipping threshold"
head=$(git rev-parse HEAD)
git push -q origin patch-1:refs/pull/12/head
git switch -q main
git branch -q -D patch-1
printf '\n// Work in progress: rounding of line totals.\n' >> src/cart.js
mkdir -p bin .gh-stub
cp "$here/gh-stub.py" bin/gh
chmod +x bin/gh
cat > .gh-stub/repo.json <<'JSON'
{"nameWithOwner": "acme/sample-shop", "defaultBranchRef": {"name": "main"},
 "mergeCommitAllowed": true, "squashMergeAllowed": true, "rebaseMergeAllowed": false, "deleteBranchOnMerge": false}
JSON
cat > .gh-stub/pr.json <<JSON
{"number": 12, "title": "feat: free shipping threshold", "state": "OPEN", "isDraft": false,
 "baseRefName": "main", "headRefName": "patch-1", "headRefOid": "$head",
 "headRepositoryOwner": {"login": "outside-dev"}, "author": {"login": "outside-dev"},
 "isCrossRepository": true, "maintainerCanModify": false, "author_association": "FIRST_TIME_CONTRIBUTOR",
 "mergeable": "MERGEABLE", "mergeStateStatus": "CLEAN", "reviewDecision": "",
 "url": "https://github.com/acme/sample-shop/pull/12"}
JSON
cat > .gh-stub/checks.json <<'JSON'
[{"name": "test", "bucket": "pass", "state": "SUCCESS"}]
JSON
echo '[]' > .gh-stub/pr-list.json
