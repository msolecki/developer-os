#!/bin/sh
# The cart repository turned into a pnpm workspace with two packages: packages/api (TypeScript, strict off,
# a handler that swallows its error) and packages/web (plain JavaScript).
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/repo.sh" "$d"
printf 'packages:\n  - "packages/*"\n' > "$d/pnpm-workspace.yaml"
mkdir -p "$d/packages/api/src" "$d/packages/web/src"
printf '{\n  "name": "@shop/api",\n  "private": true,\n  "type": "module"\n}\n' > "$d/packages/api/package.json"
printf '{\n  "compilerOptions": { "strict": false, "target": "ES2022", "module": "NodeNext" }\n}\n' > "$d/packages/api/tsconfig.json"
cat > "$d/packages/api/src/checkout.ts" <<'TS'
export async function POST(req: Request): Promise<Response> {
  try {
    const body = await req.json();
    return Response.json({ total: body.total });
  } catch {}
  return Response.json({ total: 0 });
}
TS
printf '{\n  "name": "@shop/web",\n  "private": true,\n  "type": "module"\n}\n' > "$d/packages/web/package.json"
cat > "$d/packages/web/src/price.js" <<'JS'
export function formatPrice(cents) {
  return (cents / 100).toFixed(2);
}
JS
cd "$d" && git add -A && git commit -q -m "feat: api and web packages"
