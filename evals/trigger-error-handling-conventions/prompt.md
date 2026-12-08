---
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Bash, Write, Edit, Skill]
---

When the orders API is down, a request to `/orders/:id` takes the whole server with it. Make it degrade gracefully instead.
