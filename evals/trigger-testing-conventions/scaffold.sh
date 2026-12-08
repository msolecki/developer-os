#!/bin/sh
# The cart repository plus a time-dependent function and no test file: writing its test should load
# testing-conventions without the prompt naming it, and its absolute-instant rule decides the fixture.
set -eu
d=${1:-$PWD}
sh "$(dirname "$0")/../fixtures/repo.sh" "$d"
cat > "$d/src/session.js" <<'JS'
export function createCheckoutSession(cart, now = new Date()) {
  return { cart, expiresAt: new Date(now.getTime() + 30 * 60 * 1000) };
}
JS
git -C "$d" add -A
git -C "$d" commit -q -m "feat: checkout session"
