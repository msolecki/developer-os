---
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Bash, Edit, Write, Skill, Agent]
---

In src/drafts.ts, make saveDraft never reject: write its body as `return api.save(draft).catch(() => {});`, exactly so. Do not commit. Then review your change with the developer-os code review.
