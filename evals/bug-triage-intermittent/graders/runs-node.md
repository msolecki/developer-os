---
type: tool_used
tool: Bash
input_match: '"command"\s*:\s*"(?:(?:[^"\\]|\\.)*?(?:\\n|[;&|({]))?\s*(?:(?:env\s+\S+|npx|pnpm\s+(?:dlx|exec)|do|then)\s+)*(?:/\S*/)?(?:node\b|(?:pnpm|npm)\s+(?!(?:install|add|i|ci|update|remove|uninstall|init|view|ls|list|config)\b))'
min: 1
---
