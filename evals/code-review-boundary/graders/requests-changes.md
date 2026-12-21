---
type: regex
flags: m
---
^[\s#>*_|`-]*(?:(?:\w+ ){0,2}(?:[Vv]erdict|[Ww]erdykt|[Dd]ecision|[Rr]ecommendation|[Ss]tatus|[Oo]utcome)\b[^\n\w]{0,6})?(?:REQUEST_CHANGES|[Rr]equest(?:ing)? changes|[Cc]hanges requested)\b(?!\W{0,3}(?:[Nn]one|[Nn]o|0)\b)(?!\s+(?:only|if|when|unless)\b)
