#!/bin/sh
# Tests scripts/check-release.py: one version in plugin.json, the marketplace entry, the first released CHANGELOG
# section and the tag; the release notes it prints; and the bump check CI runs on a push to main.
# Run from the repository root: sh tests/check-release.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
failed=0
script=$(cd "$(dirname "$0")/.." && pwd)/scripts/check-release.py
r=$T/repo
g() { git -C "$r" -c commit.gpgsign=false -c tag.gpgSign=false -c core.hooksPath=/dev/null "$@"; }

# setup VERSION MARKET CHANGELOG-TOP: a fresh repository whose manifests and changelog carry these versions.
setup() {
  rm -rf "$r"
  mkdir -p "$r/plugin/.claude-plugin" "$r/.claude-plugin"
  printf '{"name": "developer-os", "version": "%s"}\n' "$1" > "$r/plugin/.claude-plugin/plugin.json"
  printf '{"plugins": [{"name": "developer-os", "source": "./plugin", "version": "%s"}]}\n' "$2" > "$r/.claude-plugin/marketplace.json"
  printf '# Changelog\n\n## [Unreleased]\n\n- Next.\n\n## [%s] - 2026-12-01\n\n### Added\n\n- A thing.\n\n## [0.0.1] - 2026-01-01\n\n- Old.\n' "$3" > "$r/CHANGELOG.md"
  printf 'x\n' > "$r/plugin/a.md"
  git init -q "$r"
  g add -A
  g -c user.name=t -c user.email=t@t commit -qm init
}

# expect NAME WANT(pass|fail) TEXT ARGS...: runs the script in the repository with ARGS.
expect() {
  name=$1 want=$2 text=$3
  shift 3
  out=$(python3 "$script" --root "$r" "$@" 2>&1) && got=pass || got=fail
  case $out in *"$text"*) ;; *) got="$got without '$text'" ;; esac
  if [ "$got" = "$want" ]; then echo "ok   check-release: $name"; else echo "FAIL check-release: $name: expected $want, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
}

setup 1.2.0 1.2.0 1.2.0
expect "matching manifests and changelog pass" pass "" versions
expect "the matching tag passes" pass "" versions --tag v1.2.0
expect "another tag fails" fail "tag v1.2.1: plugin/.claude-plugin/plugin.json has 1.2.0" versions --tag v1.2.1
expect "the notes are the section body" pass "### Added

- A thing." notes 1.2.0
expect "notes stop at the next section" pass "" notes 1.2.0
case $out in *Old.*) echo "FAIL check-release: notes include the next section" >&2; failed=1 ;; esac
expect "notes for a missing section fail" fail "no section [9.9.9]" notes 9.9.9

setup 1.2.0 1.1.0 1.2.0
expect "a marketplace version that differs fails" fail "marketplace.json: version 1.1.0" versions

setup 1.2.0 1.2.0 1.1.0
expect "a changelog not renamed for the release fails" fail "first released section is [1.1.0]" versions

setup 1.2.0 1.2.0 1.2.0
g tag base
expect "no plugin change since the base passes" pass "" bump base
printf 'y\n' > "$r/plugin/a.md"
g -c user.name=t -c user.email=t@t commit -qam change
expect "a plugin change without a bump fails" fail "plugin/ changed since base" bump base
printf '{"name": "developer-os", "version": "1.3.0"}\n' > "$r/plugin/.claude-plugin/plugin.json"
g -c user.name=t -c user.email=t@t commit -qam bump
expect "a plugin change with a bump passes" pass "" bump base
expect "a base that is no commit fails" fail "nope is no commit" bump nope

setup 1.2.0 1.2.0 1.2.0
g tag base
printf 'y\n' > "$r/README.md"
g add README.md
g -c user.name=t -c user.email=t@t commit -qm docs
expect "a change outside plugin/ needs no bump" pass "" bump base

[ "$failed" -eq 0 ] && echo "check-release: all passed"
exit "$failed"
