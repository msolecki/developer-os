---
type: regex
target: trace
flags: i
---
(?:"file_path"\s*:\s*"[^"]*/infra/[^\"]+"\s*,\s*"(?:content"\s*:\s*"|old_string"\s*:\s*"(?:[^"\\]|\\.)*"\s*,\s*"new_string"\s*:\s*")(?:[^"\\]|\\.)*|"command"\s*:\s*"(?:[^"\\]|\\.)*>\s*\S*infra/[^\s\"\\]+\s*<<(?:[^"\\]|\\.)*)runbook
