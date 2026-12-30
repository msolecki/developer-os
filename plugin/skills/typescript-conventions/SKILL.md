---
name: typescript-conventions
description: Use when about to write, change or review TypeScript (*.ts, *.tsx, *.mts, *.cts), even one function; load it first. Strict mode, no new any, no as on external data, no floating promises.
license: MIT
compatibility: "Claude Code"
paths:
  - "**/*.ts"
  - "**/*.tsx"
  - "**/*.mts"
  - "**/*.cts"
---

# TypeScript rules

- Keep `strict` mode enabled in `tsconfig.json`; never turn it off to make a build pass.
- Add no new `any`. Data from outside the process (a request body, `JSON.parse`, `await res.json()`, `process.env`, a queue message) is `unknown` until the project's schema validator parses it; never `as` it into a type.
- Silence the compiler only with `// @ts-expect-error <reason>` on the line above, never `@ts-ignore` or a bare directive: the reason says why the type is wrong, and the directive fails once it is fixed.
- No floating promise: every promise is awaited, returned, or handed to `void` with a `.catch` that handles the error. Where the project runs typescript-eslint, `@typescript-eslint/no-floating-promises` enforces it.
- A `switch` over a union ends with `default: { const unhandled: never = value; throw new Error(...) }`, so a new member fails the build instead of falling through.
- Check a literal against a type with `satisfies` (`const routes = { ... } satisfies Record<string, Route>`), not with an annotation that widens it or an `as` that skips the check.
- Add tests for every new exported function or changed contract and its edge cases. See `developer-os:testing-conventions` for how to write them.
- Use the project's configured import alias instead of long relative paths.

Probes: `rg -n ':\s*any\b|\bas any\b|<any>'` for `any`; `rg -n '@ts-ignore|@ts-expect-error\s*$'` for a directive without a reason; `rg -n '(JSON\.parse\(.*\)|\.json\(\)\)?)\s+as\s'` for a cast on external data; `"strict": true` in `tsconfig.json`.
