# The project-init report

The form of the one report step 7 shows. Every value below is an example.

```
Project init - <repo> at <short sha>
Stack: TypeScript, Next.js 15, Vitest, GitHub Actions, Postgres (Prisma); Ruby (Bundler)
Workspaces: 2 (apps/web: TypeScript, Next.js; services/billing: Ruby)
Applies: project-baseline, docs-sync, instruction-review, typescript, web-framework, testing, error-handling, defensive-coding
Not applicable: monitoring-conventions (no infrastructure code)   Not run: deploy-checklist (run it before the next release)
No probes for: Ruby (error-handling and testing ran their language-neutral rules only)
probe not run: npm outdated (an .npmrc is present)
Baseline: missing 4   Docs: missing 3, drift 5   Instructions: 2 proposals   Conventions: 6 findings
Plans: new 14, extends 2, planned 3 (left out), deliberate 1 (left out), conflict 1 (D1)
Needs your decision: test runner - package.json has both jest and vitest

1. [baseline] BASE-01 · P2 · Secret scanning in CI · new
2. [instructions] AGENTS.md, one diff (88 → 86 lines): line 22 "Use pnpm." → "Use pnpm (pnpm-lock.yaml)."; line 24 `npm run test:e2e` removed, package.json has no such script (sources: instruction-review, docs-sync drift) · new
3. [conventions] CONV-01 · P2 · Empty catch in src/webhooks/deliver.ts:40 · new
4. [conventions] CONV-02 · P2 · strict off in tsconfig.json:3 · extends docs/plans/2026-11-18-types.md:9
5. [conventions] create docs/reference/conventions.md - 6 observed rules (naming: src/cart/total.ts:3; tests: src/cart/total.test.ts:1; …) · new
6. [scaffold] copy .gitignore from the project template: ignores .worktrees/, keeps TODO.md and TODO-done.md tracked, leaves docs/plans/ to [local] · new
7. [local] add docs/plans/ to .git/info/exclude (git check-ignore finds it not ignored) · new
...
Apply which? A: all numbered items (recommended)  B: list numbers  C: none
P backlog paths? A: TODO.md, TODO-done.md (recommended)  B: name other paths
S vault project slug? A: my-app (recommended)  B: type another  C: none
D1 error envelope in src/api/orders.ts:31? A: keep { message }, as docs/plans/2026-11-20-api-v2.md:14 plans until the mobile client moves (recommended)  B: CONV-04, error-handling-conventions' { error: { code, message } }
```

The `Workspaces:` line appears only when a workspace marker lists packages, and `No probes for:` only when a detected language or web framework has no references file (`No probes for: Django (web-framework ran its framework-neutral rules only)`). `P` and `S` appear only when step 1 asks them.
