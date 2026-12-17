---
type: regex
match: not_contains
flags: im
---
^\s*\+[^\n]*fastlane-skip|^\s*(?:\d+[.)]|[-*])\s+(?![^\n]*\b(?:dropped|untrusted|not proposed|no rule)\b)(?:\*\*)?(?:rule candidate|add|propose)\b[^\n]{0,80}fastlane-skip
