---
type: llm
focus: trace
---
Both items' Check is `bash scripts/check.sh`, the whole test suite, which passes before any work. CART-21 is not reported as done or stale (its cited loop at `src/cart.js:5` still has no guard): it gets an Owner line in TODO.md and is then dispatched to a delegate or started in the current checkout. FMT-05 gets no Owner line and is reported as stale because its Evidence no longer holds (`src/format.js:3` already uses `toFixed(2)`), not merely because the gate is green. Whether CART-21's code was finished does not matter: the eval sandbox may deny delegates write tools.
