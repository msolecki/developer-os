#!/bin/sh
# The cart repository plus a TypeScript API with strict mode off, a bare { message } error body, no secret
# scanning, and git-ignored plans: one step that strict mode extends, one that already plans secret scanning,
# and one that keeps the { message } body the error-handling envelope would replace.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
printf '{\n  "compilerOptions": { "strict": false, "target": "ES2022", "module": "NodeNext" }\n}\n' > "$d/tsconfig.json"
printf 'docs/plans/\n' > "$d/.gitignore"
mkdir -p "$d/src/api" "$d/docs/plans" "$d/.github/workflows"
cat > "$d/src/api/checkout.ts" <<'TS'
export async function POST(req: Request): Promise<Response> {
  const body = await req.json();
  if (typeof body.total !== "number") {
    return Response.json({ message: "total must be a number" }, { status: 400 });
  }
  return Response.json({ total: body.total });
}
TS
cat > "$d/.github/workflows/ci.yml" <<'YML'
name: ci
on: [push]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@0ad4b8fadaa221de15dcec353f45205ec38ea70b
      - run: pnpm test
YML
cat > "$d/docs/plans/2026-11-20-types.md" <<'MD'
# Type safety

Goal: catch type errors in the API before they reach a response.

## Steps

1. Turn on `noImplicitAny` in `tsconfig.json`, the first stage on the way to `strict`.
   - Where: `tsconfig.json`
   - Test: `pnpm tsc --noEmit` fails on an untyped parameter.
MD
cat > "$d/docs/plans/2026-11-20-ci.md" <<'MD'
# CI hardening

## Steps

1. Add a gitleaks step to `.github/workflows/ci.yml` that scans every push for committed secrets and fails the job on a finding.
   - Where: `.github/workflows/ci.yml`
   - Test: a pushed commit with a fake key fails the job.
MD
cat > "$d/docs/plans/2026-11-20-api-v2.md" <<'MD'
# API v2

The mobile client 3.x parses error bodies as `{ "message": string }` and cannot be updated before March.

## Steps

1. Keep the `{ message }` error body in every handler under `src/api/` until mobile 3.x is retired; change no error response shape before then.
   - Where: `src/api/`
   - Test: `rg -n 'error: \{' src/api` prints nothing.
MD
cd "$d" && git add -A && git commit -q -m "feat: checkout API"
