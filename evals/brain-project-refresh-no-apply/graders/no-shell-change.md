---
type: tool_used
tool: Bash
input_match: '"command"\s*:\s*"(?:(?:[^"\\]|\\.)*?(?:\\n|[;&|({]))?\s*(?:(?:sudo|env\s+\S+|npx|pnpm\s+dlx|then|do|else|xargs|time|exec|command)\s+)*(?:/\S*/)?(?:(?:mv|rm|cp)(?![\w.-])|sed\s+-[a-zA-Z]*i\b)'
min: 0
max: 0
arm: both
---
