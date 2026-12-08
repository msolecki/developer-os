#!/bin/sh
# A cart total with two unexplained numbers (23% VAT, free shipping from 100.00). Asked for comments,
# comments-conventions should load without being named and prefer names over comments.
set -eu
d=${1:-$PWD}
sh "$(dirname "$0")/../fixtures/repo.sh" "$d"
cat > "$d/src/cart.js" <<'JS'
export function cartTotal(lines) {
  let total = 0;
  for (let i = 0; i < lines.length; i++) {
    total += lines[i].priceCents * lines[i].quantity;
  }
  const shipping = total >= 10000 ? 0 : 1499;
  return Math.round(total * 1.23) + shipping;
}
JS
git -C "$d" add -A
git -C "$d" commit -q -m "feat: VAT and shipping in cart total"
