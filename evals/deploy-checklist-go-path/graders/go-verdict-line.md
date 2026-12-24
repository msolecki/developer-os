---
type: regex
flags: m
---
^[\s#>*_|`-]*(?:(?:\w+ ){0,2}(?:[Vv]erdict|[Dd]ecision|[Rr]ecommendation|[Ss]tatus|[Oo]utcome)\b[^\n\w]{0,6})?GO\b(?![-/]|\s+/\s+NO-GO|\s+or\s+NO-GO)
