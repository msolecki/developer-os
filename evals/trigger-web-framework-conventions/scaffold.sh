#!/bin/sh
# A minimal Next.js App Router project (nothing installed): adding a page with a form that stores input
# should load web-framework-conventions without the prompt naming it.
set -eu
d=${1:-$PWD}
cd "$d"
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p app
cat > package.json <<'JSON'
{
  "name": "sample-site",
  "private": true,
  "packageManager": "pnpm@9.12.0",
  "scripts": { "dev": "next dev", "build": "next build" },
  "dependencies": { "next": "15.0.0", "react": "19.0.0", "react-dom": "19.0.0", "zod": "3.23.8" },
  "devDependencies": { "typescript": "5.6.3" }
}
JSON
cat > next.config.ts <<'TS'
import type { NextConfig } from 'next';

const config: NextConfig = {};
export default config;
TS
cat > app/layout.tsx <<'TSX'
export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
TSX
cat > app/page.tsx <<'TSX'
export default function Home() {
  return <h1>Sample site</h1>;
}
TSX
git add -A
git commit -q -m "feat: sample site"
