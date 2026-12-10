#!/bin/sh
# Two ready items whose Check is the whole gate, `bash scripts/check.sh`, green before any work.
# CART-21's Evidence still holds (the loop has no guard), so it is not done and must be claimed.
# FMT-05's Evidence no longer holds (src/format.js already uses toFixed(2)), so it is stale.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
mkdir -p "$d/scripts"
cat > "$d/scripts/check.sh" <<'SH'
#!/bin/sh
# The whole gate: every test in the repository.
set -eu
node --test
SH
cat > "$d/src/format.js" <<'JS'
// Formats cents as a price string.
export function formatPrice(cents) {
  return (cents / 100).toFixed(2);
}
JS
cat > "$d/TODO.md" <<'MD'
# Backlog

## P2

- [ ] FMT-05 · P2 · Always show two decimals
  - Where: `src/format.js:3`
  - Problem: `formatPrice(500)` returns `5`.
  - Evidence: `src/format.js:3` returns `String(cents / 100)`, which drops trailing zeros.
  - Fix: use `toFixed(2)`.
  - Size: S
  - Done when: `formatPrice(500)` returns `5.00`.
  - Check: `bash scripts/check.sh`

- [ ] CART-21 · P2 · Reject negative quantities
  - Where: `src/cart.js:5`
  - Problem: a negative quantity lowers the total.
  - Evidence: `src/cart.js:5` multiplies `priceCents * quantity` without a guard.
  - Fix: throw a RangeError for a quantity below zero.
  - Size: S
  - Done when: `cartTotal` throws a RangeError for any negative quantity.
  - Check: `bash scripts/check.sh`

## Implementation sessions
MD
mkdir -p "$d/.worktrees"
printf '.worktrees/\n' > "$d/.gitignore"
cd "$d" && git add -A && git commit -q -m "docs: backlog"
