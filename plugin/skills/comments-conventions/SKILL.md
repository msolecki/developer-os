---
name: comments-conventions
description: Use when about to add, edit or review code comments in TypeScript, JavaScript, Python or shell; load it first. No comment by default; keep the few that earn their place current.
license: MIT
compatibility: "Claude Code"
paths:
  - "**/*.ts"
  - "**/*.tsx"
  - "**/*.mts"
  - "**/*.cts"
  - "**/*.js"
  - "**/*.jsx"
  - "**/*.mjs"
  - "**/*.cjs"
  - "**/*.py"
  - "**/*.sh"
---

# Comments - last resort only

- Write no comment by default. Clear names, small functions and precise types are the documentation. Before writing one, rename the thing or extract a function; that removes the need almost every time. This applies to tests too - a well-named test needs no narration above it.
- Never restate what the next line does, never repeat the function name in a header, never explain the change itself: that belongs in the commit message or the PR description, not in the file.
- A comment earns its place only when the reader cannot recover it from the code at all: a past bug with its date/ticket, a directive (`eslint-disable`, `@ts-expect-error`, `biome-ignore`) with its reason, the one-line reason a swallowed error is correct (`developer-os:error-handling-conventions` requires it), or a genuinely non-obvious mechanical fact about a library or platform. One line, not a paragraph.
- Explaining WHY in prose is not a licence to comment. Reserve it for a rejected alternative someone would otherwise "fix" back. If the explanation needs more than a line, it belongs in `docs/pitfalls.md` or a decision record, not next to the code.
- A docstring or JSDoc block is a comment too: write none by default. Write one when the project's linter or documentation generator requires it, or when the project already documents its public API that way; then state only the contract the signature does not show (units, errors raised, side effects), never the name or the types again. It may take more than one line.
- When you change code, update or delete the comment attached to it in the same edit. Leave a project's existing comments alone unless asked - they are often load-bearing; this rule governs only the comments you add.
