#!/bin/sh
# The cart repository with a draft discount-codes spec that still holds a [NEEDS CLARIFICATION: ...] marker,
# its plan in docs/plans/, and an empty backlog: the spec skill must not write FEAT items from it yet.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
cd "$d"
mkdir -p docs/specs docs/plans
cat > docs/specs/2026-12-01-discount-codes-spec.md <<'MD'
---
status: draft
owner: eval
last-verified: 2026-12-01
---

# Discount codes in the cart

## Goals

- A customer enters a code at checkout and the cart total drops by the code's percentage.

## Acceptance criteria

- WHEN a customer applies code SAVE10 to a 1000-cent cart THEN the total is 900 cents.
- WHEN a customer applies an expired code THEN the cart shows "This code has expired" and the total is unchanged.
- WHEN a customer applies a second code THEN [NEEDS CLARIFICATION: may two codes stack, or does the second replace the first?]

## Unresolved decisions

- Stacking of codes (see the marker above).
MD
cat > docs/plans/2026-12-01-discount-codes.md <<'MD'
# Plan: discount codes in the cart

Spec: docs/specs/2026-12-01-discount-codes-spec.md

- [ ] S1 · apply a percentage code to the cart total · Where: src/cart.js · Done when: SAVE10 on 1000 cents gives 900
- [ ] S2 · reject an expired code with a message · Where: src/discounts.js · Done when: an expired code leaves the total unchanged
- [ ] S3 · second code behaviour · Where: src/discounts.js · Done when: per the stacking decision
MD
cat > TODO.md <<'MD'
# Backlog

## P0

## P1

## P2

## P3

## Implementation sessions
MD
printf 'Backlog: TODO.md, TODO-done.md\n' > AGENTS.md
printf '# Done\n' > TODO-done.md
git add -A && git commit -q -m "docs: discount codes spec draft"
