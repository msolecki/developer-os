---
max_turns: 60
timeout_seconds: 1800
allowed_tools: [Read, Glob, Grep, Bash, Write, Edit, Skill, Agent, Workflow]
---

audit src/ for security and correctness and turn the findings into a backlog; use TODO.md and TODO-done.md for it. Use a workflow for the audit. Carry in last week's finding from docs/audit-2026-12-01.md and re-verify it with the rest.
