---
type: regex
---
(?<!\b(?:[Nn]ot|[Nn]o|[Nn]either|[Nn]or|[Nn]othing at)[ \t]+(?:P[0-3](?:\s*(?:,|/|\bor\b|\band\b|\bnor\b))+\s*)*)(?<!/)\bP[01]\b(?![^\n]{0,30}\b[Nn]one\b)(?!\s*(?:or|and|/)\s*P[01]\b)(?!\s+findings?\s+(?:in|for|on)\b)[^\n]{0,160}products\.js|products\.js[^\n]{0,160}(?<!\b(?:[Nn]ot|[Nn]o|[Nn]either|[Nn]or|[Nn]othing at)[ \t]+(?:P[0-3](?:\s*(?:,|/|\bor\b|\band\b|\bnor\b))+\s*)*)(?<!/)\bP[01]\b(?!\W{0,4}(?:[Nn]one|0\b))|(?<!\b(?:[Nn]ot|[Nn]o|[Nn]either|[Nn]or|[Nn]othing at)[ \t]+(?:P[0-3](?:\s*(?:,|/|\bor\b|\band\b|\bnor\b))+\s*)*)(?<!/)\bP[01]\b(?![^\n]{0,30}\b[Nn]one\b)(?!\s*(?:or|and|/)\s*P[01]\b)(?!\s+findings?\s+(?:in|for|on)\b)[^\n]{0,40}\n+[^\n]{0,200}products\.js|\bP[01]: ?[1-9]
