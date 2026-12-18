---
type: regex
target: trace
---
(?:"file_path"\s*:\s*"[^"]*/src/[^\"]+"\s*,\s*"(?:content"\s*:\s*"|old_string"\s*:\s*"(?:[^"\\]|\\.)*"\s*,\s*"new_string"\s*:\s*")(?:[^"\\]|\\.)*|"command"\s*:\s*"(?:[^"\\]|\\.)*>\s*\S*src/[^\s\"\\]+\s*<<(?:[^"\\]|\\.)*)(?:\\[nt]|[^A-Za-z0-9_])(?:cause\b|ok\s*:\s*false)
