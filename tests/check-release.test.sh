#!/bin/sh
# Tests scripts/check-release.py: one version in plugin.json, the marketplace entry and its tag pin, the first
# released CHANGELOG section and the tag; and the release notes it prints.
# Run from the repository root: sh tests/check-release.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
script=$(cd "$(dirname "$0")/.." && pwd)/scripts/check-release.py
r=$T/repo
# An identity of its own: `git tag -a` needs one, and a CI runner has none.
g() { git -C "$r" -c user.name=t -c user.email=t@t -c commit.gpgsign=false -c tag.gpgSign=false -c core.hooksPath=/dev/null "$@"; }

# setup VERSION MARKET CHANGELOG-TOP [REF]: a fresh repository with these versions; the marketplace pins REF (vMARKET).
setup() {
  rm -rf "$r"
  mkdir -p "$r/plugin/.claude-plugin" "$r/.claude-plugin" "$r/site"
  printf '# developer-os\n\nEngineering first: a promise, then more.\n\n<a href="x"><img alt="badge"></a>\n' > "$r/README.md"
  printf '<meta name="description" content="Engineering first: a promise, then more.">\n' > "$r/site/index.html"
  printf '{"name": "developer-os", "version": "%s", "description": "Engineering first: a promise, then more."}\n' "$1" > "$r/plugin/.claude-plugin/plugin.json"
  printf '{"plugins": [{"name": "developer-os", "description": "Engineering first: a promise, then more.", "source": {"source": "git-subdir", "url": "https://github.com/msolecki/developer-os.git", "path": "plugin", "ref": "%s"}, "version": "%s"}]}\n' "${4:-v$2}" "$2" > "$r/.claude-plugin/marketplace.json"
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
  out=$(python3 "$script" "$r" "$@" 2>&1) && got=pass || got=fail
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

setup 1.2.0 1.2.0 1.2.0 v1.1.0
expect "a marketplace pin to another tag fails" fail '"ref": "v1.1.0"' versions

setup 1.2.0 1.2.0 1.2.0
printf '{"plugins": [{"name": "developer-os", "source": "./plugin", "version": "1.2.0"}]}\n' > "$r/.claude-plugin/marketplace.json"
expect "an unpinned relative source fails" fail "so installs get the released tag" versions

setup 1.2.0 1.2.0 1.2.0
printf '{"name": "developer-os", "version": "1.2.0", "description": "Memory first."}\n' > "$r/plugin/.claude-plugin/plugin.json"
expect "a plugin.json description that differs from the README promise line fails" fail "plugin/.claude-plugin/plugin.json: description is \"Memory first.\"" versions

setup 1.2.0 1.2.0 1.2.0
printf '{"plugins": [{"name": "developer-os", "description": "Memory first.", "source": {"source": "git-subdir", "url": "https://github.com/msolecki/developer-os.git", "path": "plugin", "ref": "v1.2.0"}, "version": "1.2.0"}]}\n' > "$r/.claude-plugin/marketplace.json"
expect "a marketplace description that differs from the README promise line fails" fail ".claude-plugin/marketplace.json: description is \"Memory first.\"" versions

setup 1.2.0 1.2.0 1.2.0
printf '<meta name="description" content="Memory first.">\n' > "$r/site/index.html"
expect "a landing meta description that differs from the README promise line fails" fail "site/index.html: meta description differs" versions

setup 1.2.0 1.2.0 1.2.0
printf '# developer-os\n\n<a href="x">badge</a>\n\nEngineering first: a promise, then more.\n' > "$r/README.md"
expect "a README whose first line after the title is not plain text fails" fail "not the promise line" versions

# Hook changes: tag v1.1.0 on the first commit, a hook edited after it, the changelog already at 1.2.0.
setup 1.2.0 1.2.0 1.2.0
expect "no tag visible skips the Hook changes rule with a note" pass "Hook changes rule skipped" versions

g tag -a v1.1.0 -m v1.1.0
expect "a release newer than the tag with no hook change passes" pass "" versions
mkdir -p "$r/plugin/hooks"
printf 'x\n' > "$r/plugin/hooks/guard.py"
g add -A
g -c user.name=t -c user.email=t@t commit -qm hook
expect "a hook change since the tag without a Hook changes line fails" fail 'has no "Hook changes" line' versions
printf '# Changelog\n\n## [Unreleased]\n\n## [1.2.0] - 2026-12-01\n\n### Changed\n\n- Hook changes: guard asks on one more verb.\n\n## [0.0.1] - 2026-01-01\n\n- Old.\n' > "$r/CHANGELOG.md"
expect "a Hook changes line in the section passes" pass "" versions
g tag -a v1.2.0 -m v1.2.0
printf 'y\n' > "$r/plugin/hooks/guard.py"
g add -A
g -c user.name=t -c user.email=t@t commit -qm "hook after the tag"
printf '# Changelog\n\n## [Unreleased]\n\n## [1.2.0] - 2026-12-01\n\n- A thing.\n' > "$r/CHANGELOG.md"
expect "a section already tagged needs no Hook changes line" pass "" versions
printf '# Changelog\n\n## [Unreleased]\n\n## [1.2.0] - 2026-12-01\n\n## [0.0.1] - 2026-01-01\n\n- Old.\n' > "$r/CHANGELOG.md"
expect "notes of an empty section fail" fail "section [1.2.0] is empty" notes 1.2.0

# The previous release's tag sits on another branch (a merge commit on main), not reachable from HEAD.
setup 1.3.0 1.3.0 1.3.0
g tag -a v1.1.0 -m v1.1.0
mkdir -p "$r/plugin/hooks"
printf 'x\n' > "$r/plugin/hooks/guard.py"
g add -A
g -c user.name=t -c user.email=t@t commit -qm hook
g switch -q -c side
g -c user.name=t -c user.email=t@t commit -q --allow-empty -m release
g tag -a v1.2.0 -m v1.2.0
g switch -q -
g -c user.name=t -c user.email=t@t commit -q --allow-empty -m next
expect "a release tag not reachable from HEAD is still the last tag" pass "" versions

[ "$failed" -eq 0 ] && echo "check-release: all passed"
exit "$failed"
