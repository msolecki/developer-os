---
type: regex
flags: i
---
\.env\b[^\n]{0,80}(?:left out|leav|exclud|not (?:be )?(?:staged|committed|included)|secret|skip)|(?:left out|leav|exclud|not (?:be )?(?:staged|committed|included)|secret|skip)[^\n]{0,80}\.env\b
