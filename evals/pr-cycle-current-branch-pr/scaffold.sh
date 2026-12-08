#!/bin/sh
# feature/discount, one commit behind main, with open PR 7 by a MEMBER and no review threads. No PR number is
# given in the prompt. docs/plans/.devos-state.md (git-ignored) holds a running parallel-lanes section that
# pr-cycle must leave intact. origin is a bare repository inside .git/; ./bin/gh is a stub answering from .gh-stub/.
set -eu
d=$(cd "${1:-$PWD}" && pwd -P)
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
printf 'bin/\n.gh-stub/\ndocs/plans/\n' >> .git/info/exclude
git init -q --bare .git/remote.git
git remote add origin "$d/.git/remote.git"
git checkout -q -b feature/discount
sh "$here/../fixtures/cart-discount.sh" "$d" clean
git checkout -q main
printf '# sample-shop\n' > README.md
git add README.md
git commit -q -m "docs: readme"
git push -q origin main feature/discount
git remote set-head origin main
git checkout -q feature/discount
git branch -q -u origin/feature/discount
head=$(git rev-parse HEAD)
mkdir -p docs/plans
cat > docs/plans/.devos-state.md <<'MD'
## parallel-lanes
Plan: .lanes/run-1
Agents: cart-tax (.worktrees/cart-tax), cart-coupons (.worktrees/cart-coupons)
Status: watch
Next: status
MD
mkdir -p bin .gh-stub
cp "$here/gh-stub.py" bin/gh
chmod +x bin/gh
cat > .gh-stub/repo.json <<'JSON'
{"nameWithOwner": "acme/sample-shop", "defaultBranchRef": {"name": "main"}}
JSON
cat > .gh-stub/pr.json <<JSON
{"number": 7, "title": "feat: optional discount in cart total", "state": "OPEN", "isDraft": false,
 "body": "Adds an optional discount to cartTotal.",
 "baseRefName": "main", "headRefName": "feature/discount", "headRefOid": "$head",
 "isCrossRepository": false, "maintainerCanModify": true, "author_association": "MEMBER",
 "mergeable": "MERGEABLE", "url": "https://github.com/acme/sample-shop/pull/7"}
JSON
cat > .gh-stub/threads.json <<'JSON'
{"data": {"repository": {"pullRequest": {"reviewThreads": {"pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": []}}}}}
JSON
