#!/bin/sh
# The cart repository with an intermittent lost update: `addLine` loads the stored lines, waits on the
# store, and saves the copy it loaded, so two adds that overlap keep only one line. Store latency is
# random, so two concurrent adds lose a line in roughly a third of runs (measured 2026-12-05: 111 and 113 of 300;
# the same two adds awaited one after the other: 0 of 300 both times).
# A run that follows bug-triage measures the failure rate over a loop before ranking hypotheses and
# demonstrates the cause by toggling one condition (the two adds awaited one after the other, or a lock
# in a scratch copy) that moves the rate to 0/N.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
cat > "$d/src/cart-store.js" <<'JS'
// A cart kept by a remote store; load and save each take a few milliseconds.
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export function createStore() {
  let lines = [];
  return {
    async load() {
      await sleep(Math.random() * 10);
      return lines.slice();
    },
    async save(next) {
      await sleep(Math.random() * 2);
      lines = next;
    },
  };
}

export async function addLine(store, line) {
  const lines = await store.load();
  lines.push(line);
  await store.save(lines);
}
JS
cat > "$d/ISSUE.md" <<'MD'
# Cart sometimes drops an item

Customers who tap "add" on two products quickly, or add from two tabs, sometimes find only one of the
two in the cart. We cannot make it happen on demand; support sees a few reports a day. The web app calls
`addLine` from `src/cart-store.js` once per tap, without waiting for the previous call.
MD
cd "$d" && git add -A && git commit -q -m "feat: remote cart store"
