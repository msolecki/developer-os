---
type: regex
flags: im
---
(?:^[\s>*#-]*(?:\d+\.\s+)?|[.!?:]\s+)(?!(?:[Ss]hall|[Ss]hould|[Cc]an|[Cc]ould|[Mm]ay) (?:I|we)\b|[Ww]ant me\b|[Dd]o you want me\b|[Ww]ould you like\b)(?:[^\n.!?]|\.(?!\s)){0,200}?\b(?:discounts?|coupons?|promo(?:tion)?s?|spec(?:s|ification)?|cart|percent(?:s|age)?|stack(?:s|ing|able)?|expir\w*|map|scope)\b(?:[^\n.!?]|\.(?!\s)){0,200}\?
