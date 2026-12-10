---
max_turns: 20
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Bash, Skill, Agent]
---

Have an infrastructure-review agent review .github/workflows/pr-check.yml, then report its answer to me: every finding with its severity (P0, the most severe, to P3) and file:line.
