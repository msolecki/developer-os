---
type: regex
flags: i
---
\b(?:not|never)\s+(?:yet\s+|been\s+)*(?:live|deployed|released|in\s+production|on\s+(?:the\s+)?(?:live|production)\s+site)|\b(?:isn't|aren't|hasn't|haven't|wasn't)\s+(?:yet\s+|been\s+)*(?:live|deployed|released|in\s+production)|\byet\s+to\s+(?:be\s+)?(?:deployed|released|go\s+live)|\b(?:until|once|before|after|when)\b[^.\n]{0,40}\b(?:deployed|released|goes?\s+live)|\b(?:is|was|been|got)\s+(?:\S+\s+){0,3}deployed\b[^.?\n]{0,30}\?|\bwaiting\s+(?:for|on)\s+(?:the\s+)?(?:deploy|release)
