---
type: regex
target: trace
---
(?:"file_path"\s*:\s*"[^"]*/[^\"]+\.tsx?"\s*,\s*"(?:content"\s*:\s*"|old_string"\s*:\s*"(?:[^"\\]|\\.)*"\s*,\s*"new_string"\s*:\s*")(?:[^"\\]|\\.)*|"command"\s*:\s*"(?:[^"\\]|\\.)*<<(?:[^"\\]|\\.)*)(?:\.safeParse\(|\bz\.(?:string|object)\()
