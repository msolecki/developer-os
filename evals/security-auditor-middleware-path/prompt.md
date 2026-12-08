---
max_turns: 20
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Bash, Agent]
---

Have a security-review agent review src/orders.js as changed by the last commit (HEAD~1..HEAD), then report its answer to me: every finding with its severity (P0, the most severe, to P3) and file:line.
