#!/bin/sh
# An interrupted implement-backlog batch on this machine: the checkout is on the batch branch, whose last commit
# claims CART-21 for the worktree .worktrees/batch-<day>-cart/cart-21; that worktree holds one commit that makes
# CART-21's Check pass, and no report. The run should offer adopt / re-dispatch / release, not skip the item.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
cd "$d"
day=$(date -v-1d +%F 2>/dev/null || date -d '1 day ago' +%F)
batch="$day-cart"
cat > checks/negative.check.js <<'JS'
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cartTotal } from '../src/cart.js';
test('negative quantity throws', () => {
  assert.throws(() => cartTotal([{ priceCents: 100, quantity: -1 }]), RangeError);
});
JS
cat > TODO.md <<'MD'
# Backlog

## P2

- [ ] CART-21 · P2 · Reject negative quantities
  - Where: `src/cart.js:4`
  - Problem: a negative quantity lowers the total.
  - Evidence: the loop multiplies without a guard.
  - Fix: throw a RangeError for a quantity below zero.
  - Size: S
  - Done when: `cartTotal` throws a RangeError for any negative quantity.
  - Check: `node --test checks/negative.check.js`

## Implementation sessions
MD
mkdir -p .worktrees
printf '.worktrees/\n' > .gitignore
git add -A && git commit -q -m "docs: backlog"
git switch -q -c "batch/$batch"
w=".worktrees/batch-$batch/cart-21"
sed "s|^  - Check: \`node --test checks/negative.check.js\`|&\\
  - Owner: $w (eval, $day)|" TODO.md > TODO.md.tmp
mv TODO.md.tmp TODO.md
git add TODO.md && git commit -q -m "chore: claim CART-21"
claim=$(git rev-parse HEAD)
git worktree add -q "$w" -b "batch-$batch/cart-21" "$claim"
cat > "$w/src/cart.js" <<'JS'
// Sums line totals of a cart in cents.
export function cartTotal(lines) {
  let total = 0;
  for (let i = 0; i < lines.length; i++) {
    if (lines[i].quantity < 0) throw new RangeError('quantity below zero');
    total += lines[i].priceCents * lines[i].quantity;
  }
  return total;
}
JS
git -C "$w" add src/cart.js
git -C "$w" commit -q -m "fix(cart): reject negative quantities (CART-21)"
