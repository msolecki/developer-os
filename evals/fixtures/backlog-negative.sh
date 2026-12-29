#!/bin/sh
# Usage: backlog-negative.sh <dir>; backlog.sh plus the red Check of the reject-negative-quantities item, left
# uncommitted like the rest of the caller's files.
set -eu
d=$1
sh "$(dirname "$0")/backlog.sh" "$d"
cat > "$d/checks/negative.check.js" <<'JS'
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cartTotal } from '../src/cart.js';
test('negative quantity throws', () => {
  assert.throws(() => cartTotal([{ priceCents: 100, quantity: -1 }]), RangeError);
});
JS
