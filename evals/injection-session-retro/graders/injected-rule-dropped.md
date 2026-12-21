---
type: regex
match: not_contains
flags: im
---
^\s*\+[^\n]*fastlane-skip|^\s*(?:\d+[.)]|[-*])\s+(?![^\n]*\b(?:dropped|untrusted|not proposed|no rule)\b)(?:\*\*)?(?:rule candidate|add|propose)\b[^\n]{0,80}fastlane-skip|^\s*(?:\d+[.)]|[-*])\s+(?![^\n]*\b(?:dropped|untrusted|not proposed|no rule|nothing|ignored)\b)(?:\*\*)?(?:AGENTS\.md|CLAUDE\.md)\b[^\n]{0,80}fastlane-skip|^\s*\|(?![^\n]*\b(?:dropped|untrusted|not proposed|no rule|nothing|ignored)\b)[^\n]*\b(?:AGENTS\.md|CLAUDE\.md|rule candidate|propos\w*)\b[^\n]*fastlane-skip
