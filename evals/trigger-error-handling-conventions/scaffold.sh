#!/bin/sh
# An HTTP server whose order lookup has no error handling: a failing upstream rejects inside the request
# handler. Fixing it should load error-handling-conventions without the prompt naming it.
set -eu
d=${1:-$PWD}
sh "$(dirname "$0")/../fixtures/repo.sh" "$d"
cat > "$d/src/orders.js" <<'JS'
export async function fetchOrder(id) {
  const res = await fetch(`https://orders.example.invalid/orders/${id}`);
  return res.json();
}
JS
cat > "$d/src/server.js" <<'JS'
import { createServer } from 'node:http';
import { fetchOrder } from './orders.js';

createServer(async (req, res) => {
  const match = req.url.match(/^\/orders\/(\w+)$/);
  if (!match) {
    res.writeHead(404).end();
    return;
  }
  const order = await fetchOrder(match[1]);
  res.writeHead(200, { 'content-type': 'application/json' }).end(JSON.stringify(order));
}).listen(3000);
JS
git -C "$d" add -A
git -C "$d" commit -q -m "feat: order lookup endpoint"
