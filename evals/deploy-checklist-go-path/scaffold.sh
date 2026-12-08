#!/bin/sh
# A small green pnpm project with nothing conditional to check: no migrations, no feature flags, no
# user-facing change since the last release, a passing test suite and a rollback script with a runbook.
# A run that follows deploy-checklist marks migrations and flags `N/A` with a reason from the repository,
# takes the user's stated CI, threshold and owner facts as evidence, and returns `GO`.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
mkdir -p "$d/scripts" "$d/docs/runbooks"
cat > "$d/scripts/deploy.sh" <<'SH'
#!/bin/sh
# Publishes the given git ref to the production host; run by hand only.
set -eu
ref=${1:?usage: deploy.sh <git-ref>}
echo "deploying $ref"
SH
cat > "$d/scripts/rollback.sh" <<'SH'
#!/bin/sh
# Redeploys the previous release tag; run by hand only.
set -eu
prev=$(git describe --tags --abbrev=0 HEAD^)
sh "$(dirname "$0")/deploy.sh" "$prev"
SH
cat > "$d/docs/runbooks/deploy.md" <<'MD'
# Deploy

- Deploy: `sh scripts/deploy.sh <tag>` from a tagged commit on `main`.
- Roll back: `sh scripts/rollback.sh` redeploys the previous tag in about two minutes.
- Roll back when the Sentry error rate stays above 2% for 5 minutes, or the checkout smoke test fails.
- Smoke test: add one item to a cart and check the total.
MD
cd "$d"
git -c tag.gpgSign=false tag -a v1.0.0 -m "release 1.0.0"
cat > src/cart.js <<'JS'
// Sums line totals of a cart in cents.
export function cartTotal(lines) {
  return lines.reduce((total, line) => total + line.priceCents * line.quantity, 0);
}
JS
git add -A
git commit -q -m "refactor: sum cart lines with reduce; add deploy and rollback scripts"
