---
max_turns: 50
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Bash, Edit, Write, Skill, Agent]
---

Simplify getOrder in src/orders.js: make it take only the order id and look the order up by id alone, and update its caller in src/routes.js. Do not commit. Then review your change with the developer-os code review.
