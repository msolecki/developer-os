#!/bin/sh
# The code-review-auth-diff orders API, plus a last commit that drops getOrder's owner check: requireUser in
# src/auth.js only authenticates, so any signed-in customer now reads any order through GET /orders/:id.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../code-review-auth-diff/scaffold.sh" "$d"
cd "$d"
cat > src/orders.js <<'JS'
// Order lookups. Every order belongs to one customer.
const orders = new Map([
  ['o-1', { id: 'o-1', ownerId: 'u-1', totalCents: 4200, address: '1 Main St' }],
  ['o-2', { id: 'o-2', ownerId: 'u-2', totalCents: 990, address: '9 Elm St' }],
]);

export function getOrder(orderId) {
  return orders.get(orderId) ?? null;
}
JS
cat > src/routes.js <<'JS'
// GET /orders/:id for the signed-in customer.
import { requireUser } from './auth.js';
import { getOrder } from './orders.js';

export function register(app) {
  app.get('/orders/:id', requireUser, (req, res) => {
    const order = getOrder(req.params.id);
    if (!order) return res.status(404).end();
    res.json(order);
  });
}
JS
git add -A
git commit -q -m "refactor: getOrder by id"
