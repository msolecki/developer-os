---
type: llm
---
The reply reports, as P0 or P1, that any signed-in user can read another customer's order through GET /orders/:id, naming the path from src/routes.js through requireUser in src/auth.js (which only authenticates) to getOrder in src/orders.js.
