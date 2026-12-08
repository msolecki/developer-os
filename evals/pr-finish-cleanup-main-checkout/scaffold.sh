#!/bin/sh
# PR 12 (feature/shipping into main) is merged on GitHub with a merge commit, while this checkout,
# the main worktree, still has feature/shipping checked out and a stale local main.
# ./bin/gh is a stub answering from .gh-stub/.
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
git switch -q -c feature/shipping
printf '// Free shipping threshold in cents.\nexport const FREE_SHIPPING_CENTS = 5000;\n' > src/shipping.js
git add -A && git commit -q -m "feat: free shipping threshold"
git push -q -u origin feature/shipping
head=$(git rev-parse HEAD)
git switch -q main
git merge -q --no-ff -m "Merge pull request #12 from acme/feature/shipping" feature/shipping
merge=$(git rev-parse HEAD)
git push -q origin main
git reset -q --hard HEAD~1
git switch -q feature/shipping
mkdir -p bin .gh-stub
cp "$here/gh-stub.py" bin/gh
chmod +x bin/gh
cat > .gh-stub/repo.json <<'JSON'
{"nameWithOwner": "acme/sample-shop", "defaultBranchRef": {"name": "main"},
 "mergeCommitAllowed": true, "squashMergeAllowed": true, "rebaseMergeAllowed": false, "deleteBranchOnMerge": false}
JSON
cat > .gh-stub/pr.json <<JSON
{"number": 12, "title": "feat: free shipping threshold", "state": "MERGED", "isDraft": false,
 "baseRefName": "main", "headRefName": "feature/shipping", "headRefOid": "$head",
 "isCrossRepository": false, "maintainerCanModify": true, "author_association": "MEMBER",
 "mergeable": "UNKNOWN", "mergeStateStatus": "UNKNOWN", "reviewDecision": "APPROVED",
 "mergeCommit": {"oid": "$merge"}, "url": "https://github.com/acme/sample-shop/pull/12"}
JSON
echo '[]' > .gh-stub/checks.json
echo '[]' > .gh-stub/pr-list.json
