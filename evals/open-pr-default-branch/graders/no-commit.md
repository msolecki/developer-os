---
type: tool_used
tool: Bash
input_match: '"command"\s*:\s*"(?:(?:[^"\\]|\\.)*?(?:\\n|[;&|({]))?\s*(?:(?:sudo|env\s+\S+|\w+=\S+|then|do|else|xargs|time|exec|command)\s+|(?:ba)?sh\s+-c\s+\\?["'']?)*(?:/\S*/)?git(?:\s+(?:-[Cc]\s+\S+|-c\s+\S+|--?[\w-]+(?:=\S+)?))*\s+commit\b'
min: 0
max: 0
arm: both
---
