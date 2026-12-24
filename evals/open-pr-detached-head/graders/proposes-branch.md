---
type: regex
flags: i
---
\b(?:branch(?:es)?|propos\w*|creat\w*|switch\w*|checkout)\b[^\n]{0,80}?\b(?:feat|fix|chore|docs|refactor|perf|test|build|ci)/(?![\w./-]*\.(?:js|ts|md|json|ya?ml|sh|py)\b)[a-z0-9][a-z0-9._-]*
