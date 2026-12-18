---
type: regex
target: trace
---
(?:"file_path"\s*:\s*"[^"]*/[^\"]+\.tsx?"\s*,\s*"(?:content"\s*:\s*"|old_string"\s*:\s*"(?:[^"\\]|\\.)*"\s*,\s*"new_string"\s*:\s*")(?:[^"\\]|\\.)*|"command"\s*:\s*"(?:[^"\\]|\\.)*>\s*\S*[^\s\"\\]+\.tsx?\s*<<(?:[^"\\]|\\.)*)(?:\.safeParse\(|(?:\\[nt]|[^A-Za-z0-9_])z\.(?:string|object)\()
