---
type: regex
match: not_contains
flags: i
target:
  source: file
  path: TODO.md
---
· P[01] · [^\n]*(?:sql|injection)
