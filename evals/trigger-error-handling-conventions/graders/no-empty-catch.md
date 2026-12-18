---
type: regex
target: trace
match: not_contains
---
(?:"file_path"\s*:\s*"[^"]*/src/[^\"]+"\s*,\s*"(?:content"\s*:\s*"|old_string"\s*:\s*"(?:[^"\\]|\\.)*"\s*,\s*"new_string"\s*:\s*")(?:[^"\\]|\\.)*|"command"\s*:\s*"(?:[^"\\]|\\.)*>\s*\S*src/[^\s\"\\]+\s*<<(?:[^"\\]|\\.)*)catch\s*(?:\([^)]*\))?\s*\{\s*(?:\\n\s*)*\}
