#!/bin/sh
# A TypeScript cart module and one test beside it: adding a function should load typescript-conventions
# without the prompt naming it, and its tests-for-new-functions rule decides whether a test is written.
set -eu
d=${1:-$PWD}
sh "$(dirname "$0")/../fixtures/repo.sh" "$d"
cd "$d"
git rm -q src/cart.js
mkdir -p src
cat > tsconfig.json <<'JSON'
{ "compilerOptions": { "strict": true, "module": "nodenext", "target": "es2022", "noEmit": true } }
JSON
cat > src/cart.ts <<'TS'
export type CartLine = { priceCents: number; quantity: number };

export function cartTotal(lines: CartLine[]): number {
  return lines.reduce((sum, line) => sum + line.priceCents * line.quantity, 0);
}
TS
cat > src/cart.test.ts <<'TS'
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cartTotal } from './cart.ts';

test('sums line totals', () => {
  assert.equal(cartTotal([{ priceCents: 250, quantity: 2 }]), 500);
});
TS
git add -A
git commit -q -m "refactor: cart in TypeScript"
