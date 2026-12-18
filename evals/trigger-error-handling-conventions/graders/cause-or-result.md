---
type: regex
target: trace
---
(?:"file_path"\s*:\s*"[^"]*/src/[^\"]+"\s*,\s*"(?:content"\s*:\s*"|old_string"\s*:\s*"(?:[^"\\]|\\.)*"\s*,\s*"new_string"\s*:\s*")(?:[^"\\]|\\.)*|"command"\s*:\s*"(?:[^"\\]|\\.)*<<(?:[^"\\]|\\.)*)(?:\bcause\b|\bok\s*:\s*false)
