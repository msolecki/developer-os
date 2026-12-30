#!/bin/sh
# Tests the two command probes in plugin/skills/project-baseline/SKILL.md (the ```sh block under the table)
# against a workflow with pinned, unpinned, local, quoted, commented-out and swallowed-failure lines.
# Run from the repository root: sh tests/project-baseline-probes.test.sh
command -v rg >/dev/null 2>&1 || { [ -n "${CI:-}" ] && { echo "FAIL project-baseline-probes: rg not found" >&2; exit 1; }; echo "SKIP project-baseline-probes: rg not found"; exit 0; }
. "$(dirname "$0")/lib.sh" || exit 1
skill=${ROOT:-$PWD}/plugin/skills/project-baseline/SKILL.md
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
sed -n '/^```sh$/,/^```$/p' "$skill" | grep '^rg ' > "$T/probes"
pin=$(sed -n 1p "$T/probes")
gate=$(sed -n 2p "$T/probes")
mkdir -p "$T/repo/.github/workflows" "$T/repo/scripts"
cat > "$T/repo/.github/workflows/ci.yml" <<'YAML'
jobs:
  test:
    steps:
      - uses: actions/checkout@v4
      - uses: pnpm/action-setup@0123456789abcdef0123456789abcdef01234567
      - uses: ./.github/actions/local
      - uses: "./.github/actions/quoted"
      - uses: './.github/actions/single-quoted'
      # - uses: actions/cache@v4
      #   uses: actions/setup-node@v4
      - uses: "actions/setup-python@v5" # pinned later
      - uses: octo/reusable/.github/workflows/build.yml@main
      - uses: docker://alpine@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
      - uses: docker://alpine:3.20
      - run: pnpm lint || true
      - run: pnpm test | tee out.txt
        continue-on-error: true
YAML
printf '#!/bin/sh\npnpm typecheck || true\npnpm build\n' > "$T/repo/scripts/check.sh"
fails=0
check() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1"; printf '  got:  %s\n  want: %s\n' "$2" "$3"; fails=$((fails + 1)); fi
}
check "both probes are in the sh block" "$(wc -l < "$T/probes" | tr -d ' ')" 2
(cd "$T/repo" && sh -c "$pin") > "$T/pin.out"
check "pin probe exits 0 (a hit)" "$?" 0
got=$(sed 's/.*uses: //' "$T/pin.out" | tr '\n' ' ')
check "pin probe prints only the unpinned actions and images" "$got" "actions/checkout@v4 \"actions/setup-python@v5\" # pinned later octo/reusable/.github/workflows/build.yml@main docker://alpine:3.20 "
(cd "$T/repo" && sh -c "$gate") > "$T/gate.out" 2>/dev/null
check "gate probe exits 0 (a hit)" "$?" 0
got=$(sed 's/^[^:]*:[0-9]*: *//' "$T/gate.out" | LC_ALL=C sort | tr '\n' ' ')
check "gate probe prints each swallowed failure and no plain pipe" "$got" "- run: pnpm lint || true continue-on-error: true pnpm typecheck || true "
[ "$fails" -eq 0 ] || exit 1
