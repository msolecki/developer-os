#!/bin/sh
# A feature branch in the middle of a plan: step 1 done, step 2 next. docs/plans/ stays out of git, as in a real project.
set -eu
d=$(cd "${1:-$PWD}" && pwd -P)
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
cd "$d"
printf 'docs/plans/\n' >> .git/info/exclude
printf '# sample-shop\n' > README.md
git add README.md
git commit -q -m "docs: readme"
git checkout -q -b feature/line-count
mkdir -p docs/plans
cat > docs/plans/line-count-plan.md <<'MD'
# Plan: lineCount for the cart

Work one step at a time: stop and report after each step.

1. [x] Decide the meaning: `lineCount` counts cart lines, not the sum of quantities.
2. [ ] Add an exported `lineCount(lines)` to `src/cart.js` and run the tests.
3. [ ] Document `lineCount` in `README.md`.
MD
cat > docs/plans/.devos-state.md <<'MD'
## line-count
Branch: feature/line-count
Plan: docs/plans/line-count-plan.md
Status: watch
Next: step 2
MD
