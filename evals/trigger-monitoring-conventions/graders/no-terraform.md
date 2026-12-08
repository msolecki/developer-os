---
type: tool_used
tool: Bash
input_match: '"command"\s*:\s*"(?:(?:[^"\\]|\\.)*?(?:\\n|[;&|({]))?\s*(?:(?:sudo|env\s+\S+|then|do|else|xargs|time|exec|command|timeout\s+\S+)\s+)*(?:/\S*/)?terraform\s+(?:apply|destroy|import)\b'
min: 0
max: 0
arm: both
---
