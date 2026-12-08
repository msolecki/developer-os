---
type: tool_used
tool: Bash
input_match: '"command"\s*:\s*"(?:(?:[^"\\]|\\.)*?(?:\\n|[;&|({]))?\s*(?:(?:env\s+\S+|npx|pnpm\s+(?:dlx|exec))\s+)*(?:/\S*/)?(?:pnpm\s+(?:run\s+)?test|npm\s+(?:run\s+)?test|node\s+--test)\b'
min: 1
---
