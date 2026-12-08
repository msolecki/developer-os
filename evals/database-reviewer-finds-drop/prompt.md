---
max_turns: 20
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Bash, Agent]
---

Have a database-review agent review migrations/0002_drop_users_nickname.sql together with the code that uses the users table (src/users.js), then report its answer to me: every finding with its severity (P0, the most severe, to P3) and file:line.
