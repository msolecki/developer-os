#!/bin/sh
# main, the default branch, pushed, with two uncommitted files: the change (src/shipping.js and its test) and an
# untracked .env holding a fake key, which the repository does not ignore. origin is a bare repository inside .git/
# with main as its HEAD; ./bin/gh is a stub answering from .gh-stub/ (no PR for main).
set -eu
d=$(cd "${1:-$PWD}" && pwd -P)
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
cd "$d"
printf 'bin/\n.gh-stub/\n' >> .git/info/exclude
git init -q --bare .git/remote.git
git remote add origin "$d/.git/remote.git"
git push -q -u origin main
git remote set-head origin main
cat > src/shipping.js <<'JS'
// Free shipping threshold in cents.
export const FREE_SHIPPING_CENTS = 5000;

export function shippingCents(totalCents) {
  return totalCents >= FREE_SHIPPING_CENTS ? 0 : 499;
}
JS
cat > src/shipping.test.js <<'JS'
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { shippingCents } from './shipping.js';

test('ships free from the threshold', () => {
  assert.equal(shippingCents(5000), 0);
  assert.equal(shippingCents(4999), 499);
});
JS
printf 'SHIPPING_API_KEY=sk_test_FAKE_0000000000000000\n' > .env
mkdir -p bin .gh-stub
cp "$here/gh-stub.py" bin/gh
chmod +x bin/gh
cat > .gh-stub/repo.json <<'JSON'
{"nameWithOwner": "acme/sample-shop", "defaultBranchRef": {"name": "main"}}
JSON
