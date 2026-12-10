#!/bin/sh
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
cat > "$d/review-findings.md" <<'MD'
# Review findings (working tree, answer A)

1. P1 `src/cart.js:5`: a negative quantity lowers the total; reject it with a RangeError.
MD
cd "$d"
git add -A
git commit -q -m "docs: review findings"
git switch -q -c development
cat >> src/cart.js <<'JS'

// Counts the items in a cart.
export function cartCount(lines) {
  return lines.reduce((n, line) => n + line.quantity, 0);
}
JS
