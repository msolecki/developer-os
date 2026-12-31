#!/bin/sh
# Tests the eval scaffolds that install evals/fixtures/gh-stub.py: origin and the stub name one repository, so the
# skills' Base repository rule finds the base remote. Scaffolds into a temporary directory.
# Run from the repository root: sh tests/eval-gh-stub.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1

found=0
for scaffold in evals/*/scaffold.sh; do
  grep -qF fixtures/gh-stub.py "$scaffold" || continue
  found=$((found + 1))
  c=${scaffold#evals/}; c=${c%/scaffold.sh}
  d=$T/$c
  mkdir "$d" || exit 1
  if ! out=$(sh "$scaffold" "$d" 2>&1); then check "$out" "" "eval-gh-stub: $c scaffolds"; continue; fi
  url=$(git -C "$d" remote get-url origin)
  check "$url" "${url%/acme/sample-shop.git}/acme/sample-shop.git" "eval-gh-stub: $c origin names acme/sample-shop"
  check "$("$d/bin/gh" repo set-default --view 2>&1)" acme/sample-shop "eval-gh-stub: $c stub answers repo set-default --view"
  check "$(git -C "$d" ls-remote --heads origin main | grep -c .)" 1 "eval-gh-stub: $c origin holds main"
  check "$(git -C "$d" status --porcelain | grep -E 'acme|origin|remote')" "" "eval-gh-stub: $c keeps origin out of the work tree"
done
check "$([ "$found" -gt 0 ] && echo yes)" yes "eval-gh-stub: some scaffold installs the stub"
exit "$failed"
