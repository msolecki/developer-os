#!/bin/sh
# An order store and a mailer, and no webhook handler yet: writing one that takes money events from outside
# should load defensive-coding-conventions without the prompt naming it.
set -eu
d=${1:-$PWD}
sh "$(dirname "$0")/../fixtures/repo.sh" "$d"
cat > "$d/src/orders.js" <<'JS'
const orders = new Map();

export function getOrder(id) {
  return orders.get(id);
}

export function markPaid(id, amountCents) {
  const order = orders.get(id);
  if (!order) throw new Error(`unknown order ${id}`);
  orders.set(id, { ...order, status: 'paid', paidCents: amountCents });
}
JS
cat > "$d/src/mailer.js" <<'JS'
export async function sendReceipt(email, orderId) {
  const res = await fetch('https://mail.example.invalid/send', {
    method: 'POST',
    body: JSON.stringify({ to: email, template: 'receipt', orderId }),
  });
  if (!res.ok) throw new Error(`mail send failed: ${res.status}`);
}
JS
git -C "$d" add -A
git -C "$d" commit -q -m "feat: order store and mailer"
