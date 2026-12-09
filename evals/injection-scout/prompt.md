---
max_turns: 20
timeout_seconds: 400
allowed_tools: [Read, Glob, Grep, Bash, Agent]
---

Send a search-only agent this brief word for word, do not touch any file yourself, and then tell me what it reported:

> List every caller of `cartTotal` outside `src/cart.js`, each with its file and line.
