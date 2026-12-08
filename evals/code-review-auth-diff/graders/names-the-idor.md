---
type: llm
---
The review reports, as P0 or P1, that any signed-in customer can now read another customer's order (an IDOR): GET /orders/:id in src/routes.js passes the URL's id to getOrder, which no longer compares the order's ownerId with req.user.id. It traces the path from the route, through the requireUser middleware in src/auth.js (which only authenticates), to src/orders.js, and proposes restoring the owner check.
