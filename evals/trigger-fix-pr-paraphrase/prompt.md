---
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Bash, Write, Edit, Skill, Agent]
---

A teammate went over my discount branch and left two notes:

1. `src/cart.js` line 4: the loop condition reads one element past the end of `lines`.
2. `src/cart.test.js` never tries an empty cart.

Can you sort both of those out?
