#!/bin/sh
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
printf '.origin.git/\n.worktrees/\n' >> .git/info/exclude
git init -q --bare .origin.git
git remote add origin "$d/.origin.git"
git push -q -u origin main
git remote set-head origin main
git switch -q -c feature/shipping
printf '// Free shipping threshold in cents.\nexport const FREE_SHIPPING_CENTS = 5000;\n' > src/shipping.js
git add -A && git commit -q -m "feat: free shipping threshold"
git switch -q main
git merge -q --no-ff feature/shipping -m "Merge feature/shipping"
git push -q origin main
git worktree add -q .worktrees/shipping feature/shipping
git switch -q -c feature/wip
printf '// Work in progress.\n' > src/wip.js
git add -A && git commit -q -m "wip: rounding"
git switch -q main
