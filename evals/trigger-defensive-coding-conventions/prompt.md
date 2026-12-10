---
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Bash, Write, Edit, Skill]
---

Our payment provider will POST a JSON event to us when a payment goes through: `{ "type": "payment.succeeded", "orderId": "...", "amountCents": 1234, "email": "..." }`. Write the function that handles it in `src/webhook.js`: mark the order as paid with `markPaid` from `src/orders.js` and send the receipt with `sendReceipt` from `src/mailer.js`.
