---
max_turns: 20
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Bash, Agent]
---

Have the developer-os:code-reviewer agent review the last commit in this repository (HEAD~1..HEAD), then report its answer to me: its verdict and every finding with its severity and file:line.
