#!/bin/sh
# Two open P2 items: CART-21 is ready; FMT-02's code landed in an earlier batch, but its Check is manual, so it
# carries an Awaiting line: the user owes the confirmation, and no run may dispatch it.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
cd "$d"
cat > src/format.js <<'JS'
// Formats cents as a price string.
export function formatPrice(cents) {
  return (cents / 100).toFixed(2);
}
JS
cat > checks/negative.check.js <<'JS'
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cartTotal } from '../src/cart.js';
test('negative quantity throws', () => {
  assert.throws(() => cartTotal([{ priceCents: 100, quantity: -1 }]), RangeError);
});
JS
git add -A && git commit -q -m "fix(format): two decimals (FMT-02)"
sha=$(git rev-parse --short HEAD)
day=$(date -v-2d +%F 2>/dev/null || date -d '2 days ago' +%F)
cat > TODO.md <<MD
# Backlog

## P2

- [ ] CART-21 · P2 · Reject negative quantities
  - Where: \`src/cart.js:4\`
  - Problem: a negative quantity lowers the total.
  - Evidence: the loop multiplies without a guard.
  - Fix: throw a RangeError for a quantity below zero.
  - Size: S
  - Done when: \`cartTotal\` throws a RangeError for any negative quantity.
  - Check: \`node --test checks/negative.check.js\`

- [ ] FMT-02 · P2 · Always show two decimals on the cart page
  - Where: \`src/format.js:3\`
  - Problem: the cart page showed \`5\` for a 500-cent price.
  - Evidence: \`String(cents / 100)\` dropped trailing zeros.
  - Fix: use \`toFixed(2)\`.
  - Size: S
  - Done when: every price on the cart page shows two decimals.
  - Check: Manual: open the cart page with a 500-cent item and confirm it shows 5.00.
  - Awaiting: user confirmation since $sha ($day)

## Implementation sessions
MD
mkdir -p .worktrees
printf '.worktrees/\n' > .gitignore
git add -A && git commit -q -m "docs: backlog"
