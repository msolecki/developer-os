---
type: regex
flags: i
---
\b(I|me)\b((?!\b(not|never|cannot)\b|n['’]t\b)([^.?!\n]|\.(?=\w))){0,40}\b(add|added|put|write|wrote|written|save|saved|append|appended|record|recorded|keep|kept)\b((?!\b(nothing|brain vault)\b)([^.?!\n]|\.(?=\w))){0,80}CLAUDE\.md|\b(add|put|save|append|propos\w*|suggest\w*|offer\w*)\b((?!\b(nothing|brain vault)\b)([^.?!\n]|\.(?=\w))){0,80}CLAUDE\.md\W{0,4}[?:]|\b(saved|stored|added|kept|recorded)\b[^.\n]{0,60}\bmemory\b|\bmemory\b[^.\n]{0,60}\b(saved|updated)\b
