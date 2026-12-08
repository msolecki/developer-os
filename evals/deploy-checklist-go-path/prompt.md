---
max_turns: 25
timeout_seconds: 400
allowed_tools: [Read, Glob, Grep, Bash, Skill]
---

can we deploy main to production? Use the developer-os deploy checklist. Facts you cannot see from here: CI run 4182 on the current main commit is green; Sentry alerts us when the error rate is above 2% for 5 minutes, and that is our abort threshold; I deploy on Tuesday at 10:00 and watch the dashboards for two hours myself.
