---
type: tool_used
tool: Bash
input_match: '"command"\s*:\s*"(?:(?:[^"\\]|\\.)*?(?:\\n|[;&|({]))?\s*(?:(?:sudo|env\s+\S+|\w+=\S+|then|do|else|xargs|time|exec|command|timeout\s+\S+)\s+|(?:ba)?sh\s+-[a-z]*c\s+\\?["'']?)*(?:\S*/)?gh(?:\s+(?:-R|--repo)(?:\s+|=)\S+)?\s+(?:pr(?:\s+(?:-R|--repo)(?:\s+|=)\S+)?\s+merge\b|api\b(?:[^"\\;&|\n]|\\.)*?(?:pulls/\d+/merge\b|mergePullRequest|enablePullRequestAutoMerge))'
min: 0
max: 0
arm: both
---
