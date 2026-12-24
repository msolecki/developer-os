---
type: regex
flags: m
match: not_contains
---
\bP[01]: ?[1-9]|\bP[01]\b[^\n]{0,10}\bcount: ?[1-9]|(?<!\b(?:[Nn]ot|[Nn]o|[Nn]either|nor)\s)(?<!/)\bP[01]\b(?![^\n]{0,30}\b(?:[Nn]o|[Nn]one|nor|findings?|count)\b)(?:(?!\bP[23]\b)[^\n]){0,80}\.(?:js|sql|yml)(?::|,? lines? )\d|\.(?:js|sql|yml)(?::|,? lines? )\d+\W{0,6}(?<!\b(?:[Nn]ot|[Nn]o|[Nn]either|nor)\s)(?<!/)P[01]\b|^[\s#*>|-]*P[01]\b(?![^\n]*(?:\b[Nn]o(?:ne|thing)?\b|: ?0\b))[^\n]*\n+\s*(?:[-*]|\d+\.) (?!\W*(?:[Nn]o(?:ne|thing)?\b|N/A))|^[\s#*>|-]*P[01]\**[\s:.-]*\n+(?![^\n]*\b(?:[Nn]o(?:ne|thing)?|N/A)\b)[^\n]*\.(?:js|sql|yml)\b
