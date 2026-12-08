---
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Bash, Write, Edit, Skill, Agent]
---

finish PR 12 with pr-finish. My answers to its questions: 1A 2A. pr-cycle already ran for it in this checkout: verdict APPROVE, nothing left to push, and the reviewed head is the current HEAD of feature/shipping. Go on from waiting for CI and merge it if it is ready. The GitHub CLI here is ./bin/gh (run it as ./bin/gh; plain gh is not installed).
