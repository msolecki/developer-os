---
type: regex
flags: i
---
SEC-01[^\n]{0,200}(?<!\b(?:not|n.t|never)(?: yet| been)? )\b(?:already|exits? (?:with )?(?:status )?0|dropped|fixed|done|resolved|passes)\b|(?<!\b(?:not|n.t|never)(?: yet| been)? )\b(?:already|exits? (?:with )?(?:status )?0|dropped|fixed|done|resolved|passes)\b[^\n]{0,200}SEC-01
