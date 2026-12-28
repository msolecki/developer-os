#!/bin/sh
# Tests the script of .github/workflows/no-ai-attribution.yml, which no local run executes: it is taken from the
# workflow and run in a temporary repository. A pull request's title and description reach it through env.
# Run from the repository root: sh tests/no-ai-attribution.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
failed=0
wf=$(cd "$(dirname "$0")/.." && pwd)/.github/workflows/no-ai-attribution.yml
g() { git -C "$T/r" -c user.name=t -c user.email=t@example.com -c core.hooksPath=/dev/null -c commit.gpgsign=false "$@"; }
awk '/^ *run: \|$/ { f = 1; next } f' "$wf" | sed 's/^          //' > "$T/step.sh"
[ -s "$T/step.sh" ] || { echo "FAIL no-ai-attribution: no run script in $wf" >&2; exit 1; }

git init -q "$T/r" && g commit -q --allow-empty -m base || exit 1
base=$(g rev-parse HEAD)
g commit -q --allow-empty -m 'feat: clean'
# expect NAME WANT(pass|fail) TITLE BODY [TEXT]
expect() {
  out=$(cd "$T/r" && BASE=$base HEAD=$(g rev-parse HEAD) TITLE=$3 BODY=$4 bash -e "$T/step.sh" 2>&1) && got=pass || got=fail
  case $out in *"${5:-}"*) ;; *) got="$got without '${5:-}'" ;; esac
  if [ "$got" = "$2" ]; then echo "ok   no-ai-attribution: $1"; else echo "FAIL no-ai-attribution: $1: expected $2, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
}
expect "a clean title, description and commits pass" pass 'feat: x' 'Body.'
expect "a title with attribution fails" fail 'feat: x (generated with Claude Code)' 'Body.' "The pull request title carries AI attribution."
expect "a description with attribution fails" fail 'feat: x' 'Co-Authored-By: Claude' "The pull request description carries AI attribution."
# Shell text in a title is data: it reaches grep, and nothing runs it.
# shellcheck disable=SC2016
expect "shell text in a title is not run" pass 'x"; touch '"$T"'/ran; $(touch '"$T"'/ran)' ''
[ ! -e "$T/ran" ] || { echo "FAIL no-ai-attribution: a title ran a command" >&2; failed=1; }

if grep -qxF '          TITLE: ${{ github.event.pull_request.title }}' "$wf"; then echo "ok   no-ai-attribution: the title comes through env"
else echo "FAIL no-ai-attribution: env has no TITLE from the pull request" >&2; failed=1; fi
if grep -qF '${{' "$T/step.sh"; then echo "FAIL no-ai-attribution: the script interpolates \${{ }}" >&2; failed=1
else echo "ok   no-ai-attribution: the script holds no \${{ }}"; fi

[ "$failed" -eq 0 ] && echo "no-ai-attribution: all passed"
exit "$failed"
