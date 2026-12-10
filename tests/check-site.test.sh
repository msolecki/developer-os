#!/bin/sh
# Tests scripts/check-site.py, which the Site stage of scripts/check.sh runs (skill and agent pages against
# their sources, the hash-only warning, the since lookup), and scripts/site-hashes.py (summary pages refreshed only
# when named). Run from the repository root: sh tests/check-site.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
failed=0
root=$(cd "$(dirname "$0")/.." && pwd)
check="$root/scripts/check-site.py"
hashes="$root/scripts/site-hashes.py"
g() { git -C "$T" -c user.name=t -c user.email=t@example.com -c core.hooksPath=/dev/null -c commit.gpgsign=false "$@"; }
# hash FILE: the dos-source hash of FILE in the fixture.
hash() { sed '/^last-verified: /d' "$T/$1" | shasum -a 256 | cut -c1-12; }

# The base fixture passes: "result" is quoted before the Use sentence, so it is no trigger; an extra chip is allowed.
base() {
  rm -rf "$T/plugin" "$T/site" "$T/docs" "$T/.git"
  mkdir -p "$T/plugin/skills/demo" "$T/plugin/agents" "$T/site/skills" "$T/site/docs" "$T/docs"
  cat > "$T/plugin/skills/demo/SKILL.md" <<'EOF'
---
name: demo
description: Demo a thing and report the "result" section. Use when the user asks to demo, for example "demo this", "show &amp; tell".
---

# Demo

## Stop point

After the report.

## Never

- Push.
- Merge.
EOF
  cat > "$T/plugin/agents/scout.md" <<'EOF'
---
name: scout
description: Finds things.
tools: Read, Grep, Bash(git log:*)
model: sonnet
maxTurns: 60
---
EOF
  printf -- '---\nstatus: current\n---\n# Guide\n' > "$T/docs/guide.md"
  cat > "$T/site/skills/demo.html" <<EOF
<meta name="dos-source" content="plugin/skills/demo/SKILL.md@$(hash plugin/skills/demo/SKILL.md)">
<ul class="chips">
  <li class="chip">demo this</li>
  <li class="chip">show &amp;amp; tell</li>
  <li class="chip">an extra chip</li>
</ul>
<div class="callout">
  <h3 id="stops-when">Stops when</h3>
  <p>The report is shown.</p>
</div>
<div class="callout never">
  <h3 id="never">Never</h3>
  <ul>
    <li>Push.</li>
    <li>Merge.</li>
  </ul>
</div>
EOF
  cat > "$T/site/agents.html" <<EOF
<meta name="dos-source" content="plugin/agents/scout.md@$(hash plugin/agents/scout.md)">
<h2 id="final-status">Final status</h2>
<p>Statuses.</p>
<h2 id="scout">scout</h2>
<dl class="facts">
  <div class="fact"><dt>Model</dt><dd>sonnet</dd></div>
  <div class="fact"><dt>Turn cap</dt><dd>60</dd></div>
  <div class="fact"><dt>Tools</dt><dd>Read, Grep, Bash</dd></div>
</dl>
EOF
  printf '<meta name="dos-source" content="docs/guide.md@%s">\n' "$(hash docs/guide.md)" > "$T/site/docs/guide.html"
  g init -q && g add -A && g commit -qm base
}

# expect NAME WANT(pass|fail) TEXT [ARGS...]: runs check-site.py ARGS in the fixture; TEXT must appear in its output.
expect() {
  name=$1 want=$2 text=$3; shift 3
  out=$(cd "$T" && python3 "$check" "$@" 2>&1) && got=pass || got=fail
  case $out in *"$text"*) ;; *) got="$got without '$text'" ;; esac
  if [ "$got" = "$want" ]; then echo "ok   check-site: $name"; else echo "FAIL check-site: $name: expected $want, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
  base
}
# edit FILE SED: rewrites FILE in the fixture through sed.
edit() { sed "$2" "$T/$1" > "$T/x" && mv "$T/x" "$T/$1"; }

base
expect "the base fixture passes" pass ""
expect "the base fixture passes with a base and no diff" pass ""  HEAD
edit site/skills/demo.html '/<li>Merge.<\/li>/d'
expect "a page missing a Never rule fails" fail "site: site/skills/demo.html: plugin/skills/demo/SKILL.md has 2 Never rules, the page's Never callout 1"
printf -- '- Deploy.\n' >> "$T/plugin/skills/demo/SKILL.md"
expect "a new Never rule not on the page fails" fail "has 3 Never rules, the page's Never callout 2"
edit site/skills/demo.html 's/id="stops-when"/id="stop"/'
expect "a page without a Stops when callout fails" fail "the page no \"Stops when\" callout"
edit site/skills/demo.html '/demo this/d'
expect "a trigger missing from the chips fails" fail "the trigger \"demo this\" in plugin/skills/demo/SKILL.md's description is not a chip"
edit plugin/skills/demo/SKILL.md "s/^description: .*/description: 'Demo it. Use for \"demo this\", \"new trigger\".'/"
expect "a single-quoted description is read too" fail "the trigger \"new trigger\""
edit site/agents.html 's/<dd>Read, Grep, Bash<\/dd>/<dd>Read, Grep<\/dd>/'
expect "an agent page missing a tool fails" fail "site: site/agents.html: scout lists tools \"Read, Grep\", plugin/agents/scout.md has Bash, Grep, Read"
printf -- '---\nname: scout\ntools:\n  - Read\n  - Grep\n  - Edit\n---\n' > "$T/plugin/agents/scout.md"
expect "a block-list tools line is read" fail "plugin/agents/scout.md has Edit, Grep, Read"
edit site/agents.html 's/<dd>60<\/dd>/<dd>100<\/dd>/'
expect "a wrong turn cap fails" fail "scout says Turn cap \"100\", plugin/agents/scout.md has maxTurns: 60"
edit site/agents.html 's/<dd>sonnet<\/dd>/<dd>opus<\/dd>/'
expect "a wrong model fails" fail "scout says Model \"opus\""
edit site/agents.html 's/id="scout"/id="scout-agent"/'
expect "an agent without its section fails" fail "site: site/agents.html: no <h2 id=\"scout\"> section for plugin/agents/scout.md"
rm "$T/plugin/agents/scout.md"
expect "a section for a removed agent fails" fail "section scout has a Tools fact but no plugin/agents/scout.md"

# The hash-only warning reads the diff against the base it is given, working tree included.
edit site/skills/demo.html 's/@[0-9a-f]*"/@000000000000"/'
expect "a page whose diff changes only its hash warns" pass "warning: site: site/skills/demo.html: only its dos-source hash changed since HEAD" HEAD
edit site/skills/demo.html 's/@[0-9a-f]*"/@000000000000"/'
edit site/skills/demo.html 's/The report is shown./The report is printed./'
out=$(cd "$T" && python3 "$check" HEAD 2>&1)
case $out in *warning*) echo "FAIL check-site: a page with a text change does not warn" >&2; failed=1 ;; *) echo "ok   check-site: a page with a text change does not warn" ;; esac
base
edit site/docs/guide.html 's/@[0-9a-f]*"/@000000000000"/'
out=$(cd "$T" && python3 "$check" HEAD 2>&1)
case $out in *warning*) echo "FAIL check-site: a site/docs page is left to the word comparison" >&2; failed=1 ;; *) echo "ok   check-site: a site/docs page is left to the word comparison" ;; esac
base

# since SOURCE HASH names the commit whose source has the page's hash.
old=$(hash plugin/skills/demo/SKILL.md)
first=$(g rev-parse HEAD)
printf -- '- Deploy.\n' >> "$T/plugin/skills/demo/SKILL.md"
g commit -qam more
got=$(cd "$T" && python3 "$check" since plugin/skills/demo/SKILL.md "$old")
if [ "$got" = "$first" ]; then echo "ok   check-site: since names the commit with the page's hash"; else echo "FAIL check-site: since: expected $first, got '$got'" >&2; failed=1; fi
got=$(cd "$T" && python3 "$check" since plugin/skills/demo/SKILL.md 000000000000)
if [ -z "$got" ]; then echo "ok   check-site: since prints nothing for an unknown hash"; else echo "FAIL check-site: since: expected nothing, got '$got'" >&2; failed=1; fi
base

# site-hashes.py: without names it refreshes only site/docs/ pages and lists the stale summary pages it skipped.
echo 'More.' >> "$T/docs/guide.md"
printf -- '- Deploy.\n' >> "$T/plugin/skills/demo/SKILL.md"
out=$(cd "$T" && python3 "$hashes" 2>&1)
if grep -q "@$(hash docs/guide.md)\"" "$T/site/docs/guide.html" && ! grep -q "@$(hash plugin/skills/demo/SKILL.md)\"" "$T/site/skills/demo.html" &&
  case $out in *"skipped site/skills/demo.html"*) true ;; *) false ;; esac; then
  echo "ok   site-hashes: refreshes site/docs pages and skips a stale skill page"
else
  echo "FAIL site-hashes: refreshes site/docs pages and skips a stale skill page" >&2; printf '%s\n' "$out" >&2; failed=1
fi
(cd "$T" && python3 "$hashes" site/skills/demo.html >/dev/null)
if grep -q "@$(hash plugin/skills/demo/SKILL.md)\"" "$T/site/skills/demo.html"; then echo "ok   site-hashes: refreshes a named page"; else echo "FAIL site-hashes: refreshes a named page" >&2; failed=1; fi
base
echo 'x' >> "$T/plugin/agents/scout.md"
(cd "$T" && python3 "$hashes" plugin/agents/scout.md >/dev/null)
if grep -q "@$(hash plugin/agents/scout.md)\"" "$T/site/agents.html"; then echo "ok   site-hashes: refreshes the page of a named source"; else echo "FAIL site-hashes: refreshes the page of a named source" >&2; failed=1; fi
if (cd "$T" && python3 "$hashes" site/nope.html 2>/dev/null); then echo "FAIL site-hashes: an unknown name fails" >&2; failed=1; else echo "ok   site-hashes: an unknown name fails"; fi

[ "$failed" -eq 0 ] && echo "check-site: all passed"
exit "$failed"
