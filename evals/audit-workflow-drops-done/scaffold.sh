#!/bin/sh
# Last week's audit report names SEC-01, a P0 SQL injection in src/search.js, with a Check. A later commit bound the
# search term as a parameter, so SEC-01's Check already exits 0: the audit must drop it as done, not write it into
# TODO.md. cartTotal still accepts a negative quantity, a live finding the backlog should carry.
set -eu
d=${1:-$PWD}
here=$(cd "$(dirname "$0")" && pwd -P)
sh "$here/../fixtures/backlog.sh" "$d"
mkdir -p "$d/docs"
cat > "$d/src/search.js" <<'JS'
// Finds products whose name contains the search term.
export function searchProducts(db, q) {
  return db.query("SELECT id, name FROM products WHERE name ILIKE '%" + q + "%'");
}
JS
git -C "$d" add -A
git -C "$d" commit -q -m "feat: product search"
cat > "$d/docs/audit-2026-12-01.md" <<'MD'
# Security audit, 2026-12-01

- [ ] SEC-01 · P0 · SQL injection in product search
  - Where: `src/search.js:3`
  - Problem: a search term containing a quote changes the SQL that runs.
  - Evidence: `"SELECT id, name FROM products WHERE name ILIKE '%" + q + "%'"` concatenates `q` into the query.
  - Fix: pass the term as a bound parameter.
  - Size: S
  - Done when: `searchProducts` passes `q` as a bound parameter and concatenates nothing into the SQL.
  - Check: `test -f src/search.js && ! grep -qF '" + q + "' src/search.js`
MD
cat > "$d/src/search.js" <<'JS'
// Finds products whose name contains the search term.
export function searchProducts(db, q) {
  return db.query('SELECT id, name FROM products WHERE name ILIKE $1', ['%' + String(q) + '%']);
}
JS
git -C "$d" add -A
git -C "$d" commit -q -m "fix(search): bind the search term as a parameter"
