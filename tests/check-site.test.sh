#!/bin/sh
# Tests scripts/check-site.py, which the Site stage of scripts/check.sh runs (skill and agent pages against
# their sources, the hash-only warning, the since lookup), and scripts/site-hashes.py (summary pages refreshed only
# when named). Run from the repository root: sh tests/check-site.test.sh
T=$(mktemp -d) || exit 1
# O holds the file outside the fixture: a sandbox may allow writes only inside mktemp's own directories.
O=
trap 'rm -rf "$T" "$O"' EXIT
O=$(mktemp -d) || exit 1
. "$(dirname "$0")/lib.sh" || exit 1
root=$(cd "$(dirname "$0")/.." && pwd)
check="$root/scripts/check-site.py"
hashes="$root/scripts/site-hashes.py"
g() { git -C "$T" -c user.name=t -c user.email=t@example.com -c core.hooksPath=/dev/null -c commit.gpgsign=false "$@"; }
# hash FILE: the dos-source hash of FILE in the fixture.
hash() { sed '/^last-verified: /d' "$T/$1" | shasum -a 256 | cut -c1-12; }

# The base fixture passes: "result" is quoted before the Use sentence, so it is no trigger; an extra chip is allowed.
base() {
  rm -rf "$T/plugin" "$T/site" "$T/docs" "$T/scripts" "$T/.git"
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
  g init -q && g add -A && python3 "$hashes" --root "$T" site/skills/demo.html >/dev/null &&
    python3 "$hashes" --root "$T" --rules site/skills/demo.html >/dev/null && g add -A && g commit -qm base
}

# expect NAME WANT(pass|fail) TEXT [ARGS...]: runs check-site.py ARGS in the fixture; TEXT must appear in its output.
expect() {
  name=$1 want=$2 text=$3; shift 3
  out=$(cd "$T" && python3 "$check" "$@" 2>&1) && got=pass || got=fail
  case $out in *"$text"*) ;; *) got="$got without '$text'" ;; esac
  if [ "$got" = "$want" ]; then echo "ok   check-site: $name"; else echo "FAIL check-site: $name: expected $want, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
  base
}
edit() { sed "$2" "$T/$1" > "$T/x" && mv "$T/x" "$T/$1"; }

base
expect "the base fixture passes" pass ""
expect "the base fixture passes with a base and no diff" pass "" . HEAD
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

# The Never and Stop point wording: the dos-source hash and the bullet count both pass a reworded rule, so a second
# hash of those two sections (scripts/site-rules.txt) moves only with --rules.
stale="plugin/skills/demo/SKILL.md's ## Never or ## Stop point changed"
edit plugin/skills/demo/SKILL.md 's/^- Merge\.$/- Merge without a yes./'
expect "a reworded Never rule fails" fail "$stale"
edit plugin/skills/demo/SKILL.md 's/^After the report\.$/Before the report./'
expect "a reworded Stop point fails" fail "$stale"
edit plugin/skills/demo/SKILL.md 's/^# Demo$/# Demo two/'
expect "a change outside those two sections keeps the rules hash" pass ""
edit plugin/skills/demo/SKILL.md 's/^- Merge\.$/- Merge without a yes./'
python3 "$hashes" --root "$T" >/dev/null
expect "an unnamed refresh keeps the rules hash stale" fail "$stale"
edit plugin/skills/demo/SKILL.md 's/^- Merge\.$/- Merge without a yes./'
python3 "$hashes" --root "$T" site/skills/demo.html >/dev/null
expect "the normal refresh of a named page keeps the rules hash stale" fail "python3 scripts/site-hashes.py --rules site/skills/demo.html"
edit plugin/skills/demo/SKILL.md 's/^- Merge\.$/- Merge without a yes./'
python3 "$hashes" --root "$T" plugin/skills/demo/SKILL.md >/dev/null
expect "the normal refresh of a named source keeps the rules hash stale" fail "$stale"
edit plugin/skills/demo/SKILL.md 's/^- Merge\.$/- Merge without a yes./'
python3 "$hashes" --root "$T" --rules site/skills/demo.html >/dev/null
python3 "$hashes" --root "$T" site/skills/demo.html >/dev/null
expect "--rules records the rules hash" pass ""
edit plugin/skills/demo/SKILL.md 's/^- Merge\.$/- Merge without a yes./'
if python3 "$hashes" --root "$T" --rules >/dev/null 2>&1; then echo "FAIL site-hashes: --rules without a page fails" >&2; failed=1; else echo "ok   site-hashes: --rules without a page fails"; fi
base
rm "$T/scripts/site-rules.txt"
expect "a skill page without a rules hash fails" fail "$stale"
printf 'site/skills/gone.html 000000000000\n' >> "$T/scripts/site-rules.txt"
expect "a rules hash for no skill page fails" fail "scripts/site-rules.txt: site/skills/gone.html is no skill page"

# A skill's other files are outside the dos-source hash, so a change to one without its page warns.
support="warning: site: site/skills/demo.html: plugin/skills/demo/references/more.md changed since HEAD"
mkdir -p "$T/plugin/skills/demo/references"; echo 'One.' > "$T/plugin/skills/demo/references/more.md"
expect "a new reference file without a page change warns" pass "$support" . HEAD
mkdir -p "$T/plugin/skills/demo/references"; echo 'One.' > "$T/plugin/skills/demo/references/more.md"
g add -A && g commit -qm ref && echo 'Two.' >> "$T/plugin/skills/demo/references/more.md"
expect "a changed reference file without a page change warns" pass "$support" . HEAD
mkdir -p "$T/plugin/skills/demo/references"; echo 'One.' > "$T/plugin/skills/demo/references/more.md"
edit site/skills/demo.html 's/The report is shown./The report is printed./'
out=$(cd "$T" && python3 "$check" . HEAD 2>&1); rc=$?
case $rc:$out in 0:*warning*) echo "FAIL check-site: a reference change with its page changed does not warn: $out" >&2; failed=1 ;; 0:*) echo "ok   check-site: a reference change with its page changed does not warn" ;; *) echo "FAIL check-site: a reference change with its page: exit $rc: $out" >&2; failed=1 ;; esac
base

# Sizes: the rules docs state each size of the file they describe (core.md is 100 bytes here, 1750 for parallel.md).
sizes() {
  mkdir -p "$T/plugin/rules" "$T/docs/reference" "$T/docs/architecture"
  printf '%0100d' 0 > "$T/plugin/rules/core.md"
  printf '%01750d' 0 > "$T/plugin/rules/parallel.md"
  printf '| [core.md](x) | Governs | Loaded | Main | 7100 bytes (`CORE_CAP`) | %s bytes | None |\n' "${1:-100}" > "$T/docs/reference/rules.md"
  printf '| [parallel.md](x) | Governs | Loaded | Main | 1800 bytes | 1750 bytes | Off |\n' >> "$T/docs/reference/rules.md"
  printf 'Works.\n  (%s of its 7100 bytes) and warns.\n' "${2:-100}" > "$T/docs/CURRENT-STATE.md"
  printf '| `rules/core.md` | Every start | About %s KB | 7100 bytes |\n| `rules/parallel.md` | Start | About %s KB | 1800 bytes |\n' 0.1 "${3:-1.8}" > "$T/docs/architecture/overview.md"
  printf '| A skill'"'"'s body | When used | %s–%s KB per file | - |\n' "$(kbf plugin/skills/demo/SKILL.md)" "$(kbf plugin/skills/demo/SKILL.md)" >> "$T/docs/architecture/overview.md"
  printf '| An agent'"'"'s body | When used | %s–%s KB per file | - |\n' "$(kbf plugin/agents/scout.md)" "$(kbf plugin/agents/scout.md)" >> "$T/docs/architecture/overview.md"
}
# kbf FILE: FILE's size as the docs write it.
kbf() { n=$(wc -c < "$T/$1" | tr -d ' '); t=$(((n + 50) / 100)); printf '%d.%d' $((t / 10)) $((t % 10)); }
sizes
expect "sizes that match the files pass" pass ""
sizes 99
expect "a rules.md size that differs from the file fails" fail "docs/reference/rules.md: the core.md row says 99 bytes, plugin/rules/core.md is 100 bytes"
sizes 100 99
expect "a CURRENT-STATE size that differs from the file fails" fail "docs/CURRENT-STATE.md: says core.md is 99 bytes, plugin/rules/core.md is 100 bytes"
sizes 100 100 1.4
expect "an overview size that differs from the file fails" fail "the rules/parallel.md row says 1.4 KB, plugin/rules/parallel.md is 1.8 KB"
sizes
edit docs/architecture/overview.md "/An agent's body/s/| [0-9.]*–[0-9.]* KB/| 9.9–9.9 KB/"
expect "an agent size range that differs from the files fails" fail "the An agent's body row says 9.9–9.9 KB, plugin/agents/*.md hold"
sizes
edit docs/architecture/overview.md "/A skill's body/s/–/-/"
expect "a body row written with a hyphen fails" fail "the A skill's body row says no size, plugin/skills/*/SKILL.md hold"
sizes
edit docs/architecture/overview.md "s/An agent's body/The agent body/"
expect "a renamed body row fails" fail "the An agent's body row says no size, plugin/agents/*.md hold"

# The hash-only warning reads the diff against the base it is given, working tree included.
edit site/skills/demo.html 's/@[0-9a-f]*"/@000000000000"/'
expect "a page whose diff changes only its hash warns" pass "warning: site: site/skills/demo.html: only its dos-source hash changed since HEAD" . HEAD
edit site/skills/demo.html 's/@[0-9a-f]*"/@000000000000"/'
edit site/skills/demo.html 's/The report is shown./The report is printed./'
out=$(cd "$T" && python3 "$check" . HEAD 2>&1); rc=$?
case $rc:$out in 0:*warning*) echo "FAIL check-site: a page with a text change does not warn" >&2; failed=1 ;; 0:*) echo "ok   check-site: a page with a text change does not warn" ;; *) echo "FAIL check-site: a page with a text change: exit $rc: $out" >&2; failed=1 ;; esac
base
edit site/docs/guide.html 's/@[0-9a-f]*"/@000000000000"/'
out=$(cd "$T" && python3 "$check" . HEAD 2>&1); rc=$?
case $rc:$out in 0:*warning*) echo "FAIL check-site: a site/docs page is left to the word comparison" >&2; failed=1 ;; 0:*) echo "ok   check-site: a site/docs page is left to the word comparison" ;; *) echo "FAIL check-site: a site/docs page: exit $rc: $out" >&2; failed=1 ;; esac
base

old=$(hash plugin/skills/demo/SKILL.md)
first=$(g rev-parse HEAD)
printf -- '- Deploy.\n' >> "$T/plugin/skills/demo/SKILL.md"
g commit -qam more
got=$(cd "$T" && python3 "$check" . since plugin/skills/demo/SKILL.md "$old")
if [ "$got" = "$first" ]; then echo "ok   check-site: since names the commit with the page's hash"; else echo "FAIL check-site: since: expected $first, got '$got'" >&2; failed=1; fi
got=$(cd "$T" && python3 "$check" . since plugin/skills/demo/SKILL.md 000000000000 2>&1); rc=$?
if [ "$rc" = 0 ] && [ -z "$got" ]; then echo "ok   check-site: since prints nothing for an unknown hash"; else echo "FAIL check-site: since: expected nothing, got '$got'" >&2; failed=1; fi
got=$(cd "$T" && python3 "$check" since plugin/skills/demo/SKILL.md "$old" 2>&1)
if [ "$got" = "$first" ]; then echo "ok   check-site: since without a root uses ."; else echo "FAIL check-site: since without a root: expected $first, got '$got'" >&2; failed=1; fi
base

echo 'More.' >> "$T/docs/guide.md"
printf -- '- Deploy.\n' >> "$T/plugin/skills/demo/SKILL.md"
out=$(cd / && python3 "$hashes" --root "$T" 2>&1)
if grep -q "@$(hash docs/guide.md)\"" "$T/site/docs/guide.html" && ! grep -q "@$(hash plugin/skills/demo/SKILL.md)\"" "$T/site/skills/demo.html" &&
  case $out in *"skipped site/skills/demo.html"*) true ;; *) false ;; esac; then
  echo "ok   site-hashes: refreshes site/docs pages and skips a stale skill page"
else
  echo "FAIL site-hashes: refreshes site/docs pages and skips a stale skill page" >&2; printf '%s\n' "$out" >&2; failed=1
fi
python3 "$hashes" --root "$T" site/skills/demo.html >/dev/null
if grep -q "@$(hash plugin/skills/demo/SKILL.md)\"" "$T/site/skills/demo.html"; then echo "ok   site-hashes: refreshes a named page"; else echo "FAIL site-hashes: refreshes a named page" >&2; failed=1; fi
base
echo 'x' >> "$T/plugin/agents/scout.md"
python3 "$hashes" --root "$T" plugin/agents/scout.md >/dev/null
if grep -q "@$(hash plugin/agents/scout.md)\"" "$T/site/agents.html"; then echo "ok   site-hashes: refreshes the page of a named source"; else echo "FAIL site-hashes: refreshes the page of a named source" >&2; failed=1; fi
base
# A dos-source outside the repository or not tracked by git is never hashed: the run fails and the page keeps its hash.
outside=../${O##*/}/site-hashes-outside.md
printf 'secret\n' > "$T/$outside"
printf 'new\n' > "$T/docs/untracked.md"
for src in "$outside" docs/untracked.md; do
  printf '<meta name="dos-source" content="%s@000000000000">\n' "$src" > "$T/site/docs/bad.html"
  if out=$(python3 "$hashes" --root "$T" 2>&1); then
    echo "FAIL site-hashes: a dos-source $src is refused" >&2; printf '%s\n' "$out" >&2; failed=1
  elif grep -q '@000000000000' "$T/site/docs/bad.html"; then echo "ok   site-hashes: a dos-source $src is refused"
  else echo "FAIL site-hashes: a dos-source $src was rewritten" >&2; failed=1; fi
done
rm -f "$T/site/docs/bad.html"
# A refused page leaves every page as it was, also one that sorts before it and is stale.
echo 'More.' >> "$T/docs/guide.md"
printf '<meta name="dos-source" content="%s@000000000000">\n' "$outside" > "$T/site/zz-bad.html"
before=$(cat "$T/site/docs/guide.html")
if out=$(python3 "$hashes" --root "$T" 2>&1); then
  echo "FAIL site-hashes: a refused page fails the run" >&2; failed=1
elif [ "$(cat "$T/site/docs/guide.html")" = "$before" ]; then echo "ok   site-hashes: a refused page leaves every page unwritten"
else echo "FAIL site-hashes: a refused page left an earlier page rewritten" >&2; failed=1; fi
rm -f "$T/site/zz-bad.html"
base
if python3 "$hashes" --root "$T" site/nope.html 2>/dev/null; then echo "FAIL site-hashes: an unknown name fails" >&2; failed=1; else echo "ok   site-hashes: an unknown name fails"; fi

# Quotes of plugin output: an element with data-quote="<plugin file>" (HTML), or a string literal right after
# /*quote:<plugin file>*/ (site/assets/*.js), must occur verbatim in that file (whitespace folded, adjacent Python
# string literals joined), so a reworded hook message cannot leave a stale copy on the site.
quote_fixture() {
  mkdir -p "$T/plugin/hooks"
  cat > "$T/plugin/hooks/h.py" <<'EOF'
msg = ("developer-os: this exact %s call has failed %d times. If nothing "
       "changed between the runs, do not run it again: it's a loop & a waste.")
COMMIT = "Run the fast check first if you have not (core rules)."
EOF
}
quote_fixture
printf '<div class="tl-hook">PostToolUseFailure · <span data-quote="plugin/hooks/h.py">If nothing changed between the\n runs, do not run it again: it&#39;s a loop &amp; a waste.</span></div>\n<p data-quote="plugin/hooks/h.py">Run the fast check first if you have not (core rules).</p>\n' > "$T/site/q.html"
mkdir -p "$T/site/assets"; printf "var A = [/*quote:plugin/hooks/h.py*/ 'Run the fast check first if you have not (core rules).'];\nvar B = 'free text';\n" > "$T/site/assets/q.js"
expect "quotes that occur in their plugin file pass" pass ""
quote_fixture
printf '<p data-quote="plugin/hooks/h.py">Run the fast check first if you have not (core rule).</p>\n' > "$T/site/q.html"
expect "an html quote that differs from its plugin file fails" fail "site: site/q.html: the text quoted from plugin/hooks/h.py is not in it: \"Run the fast check first if you have not (core rule).\""
quote_fixture
printf '<p data-quote="plugin/hooks/gone.py">Anything.</p>\n' > "$T/site/q.html"
expect "an html quote of a missing plugin file fails" fail "site: site/q.html: data-quote names plugin/hooks/gone.py, which does not exist"
quote_fixture
printf '<p data-quote="../secret.txt">Anything.</p>\n' > "$T/site/q.html"
expect "an html quote outside plugin/ fails" fail "data-quote must name a file under plugin/"
quote_fixture
printf '<p data-quote="plugin/hooks/h.py" data-quote-fill="Bash, 3">developer-os: this exact Bash call has failed 3 times. If nothing changed between the runs, do not run it again: it&#39;s a loop &amp; a waste.</p>\n' > "$T/site/q.html"
mkdir -p "$T/site/assets"; printf "var A = [/*quote:plugin/hooks/h.py fill=Bash,3*/ 'developer-os: this exact Bash call has failed 3 times. If nothing changed between the runs, do not run it again: it\\\\'s a loop & a waste.'];\n" > "$T/site/assets/q.js"
expect "a quote with its filled-in values declared passes" pass ""
quote_fixture
printf '<p data-quote="plugin/hooks/h.py" data-quote-fill="Bash">developer-os: this exact Bash call has failed 3 times. If nothing changed between the runs, do not run it again: it&#39;s a loop &amp; a waste.</p>\n' > "$T/site/q.html"
expect "a number that is not declared as filled in must match the source" fail "the text quoted from plugin/hooks/h.py is not in it: \"developer-os: this exact Bash call has failed 3 times."
quote_fixture
printf '<p data-quote="plugin/hooks/h.py" data-quote-fill="Bash, 3">developer-os: this exact Bash call has failed 3 times. If nothing changed between the runs, do not run it twice: it&#39;s a loop &amp; a waste.</p>\n' > "$T/site/q.html"
expect "a declared fill does not excuse a reworded sentence" fail "the text quoted from plugin/hooks/h.py is not in it"
quote_fixture
mkdir -p "$T/site/assets"; printf "var A = [/*quote:plugin/hooks/h.py*/ 'Run the fast check first, if you have not.'];\n" > "$T/site/assets/q.js"
expect "a js quote that differs from its plugin file fails" fail "site: site/assets/q.js: the text quoted from plugin/hooks/h.py is not in it: \"Run the fast check first, if you have not.\""
# A marker before anything but a single-quoted literal would check nothing (CHECK-18).
unread="site: site/assets/q.js:2: a /*quote: marker is not followed by a single-quoted string"
quote_fixture
mkdir -p "$T/site/assets"; printf 'var A = [\n/*quote:plugin/missing.py*/ "x"];\n' > "$T/site/assets/q.js"
expect "a js quote marker before a double-quoted string fails" fail "$unread"
quote_fixture
mkdir -p "$T/site/assets"; printf 'var A = [\n/*quote:plugin/hooks/h.py*/ `Run the fast check first`];\n' > "$T/site/assets/q.js"
expect "a js quote marker before a template string fails" fail "$unread"
quote_fixture
mkdir -p "$T/site/assets"; printf "var A = [\n/*quote:plugin/hooks/h.py*/ \"x\", /*quote:plugin/hooks/h.py*/ 'Run the fast check first if you have not (core rules).'];\n" > "$T/site/assets/q.js"
expect "a later quoted literal does not cover an unread marker before it" fail "$unread"
# CHECK-21: forms that were skipped without a message. jsq TEXT: a site script of one array that holds TEXT on line 2.
jsq() { quote_fixture; mkdir -p "$T/site/assets"; printf 'var A = [\n%s\n];\n' "$1" > "$T/site/assets/q.js"; }
said='Run the fast check first if you have not (core rules).'
jsq "/*quote:plugin/missing.py*//*quote:plugin/hooks/h.py*/ '$said'"
expect "two markers without a space: the first is reported, not joined to the second" fail "$unread"
jsq "/*quote:plugin/hooks/h.py*/ 'Run the fast check first ' + 'and then deploy.'"
expect "a concatenated quote fails" fail "site: site/assets/q.js:2: a quoted string is concatenated with +, so only its first part is checked"
jsq "/*quote:plugin/hooks/h.py*/ 'Run the fast check first ' /* why */
  + 'and then deploy.'"
expect "a quote concatenated on the next line fails" fail "is concatenated with +"
jsq "/** quote:plugin/hooks/h.py */ '$said'"
expect "a quote marker in a doc comment fails" fail "$unread"
jsq "//quote:plugin/hooks/h.py
'$said'"
expect "a quote marker in a line comment fails" fail "$unread"
quote_fixture
printf "<p>x</p>\n<p data-quote='plugin/hooks/h.py'>Anything.</p>\n" > "$T/site/q.html"
expect "a single-quoted data-quote attribute fails" fail "site: site/q.html:2: a data-quote attribute is not read"
quote_fixture
printf '<p data-quote="plugin/hooks/h.py">Anything.\n' > "$T/site/q.html"
expect "a data-quote element that is never closed fails" fail "site: site/q.html:1: a data-quote attribute is not read"
quote_fixture
printf "<script>\nvar A = /*quote:plugin/hooks/h.py*/ 'Run it twice.';\n</script>\n" > "$T/site/q.html"
expect "a quote in an inline script is compared" fail "site: site/q.html: the text quoted from plugin/hooks/h.py is not in it: \"Run it twice.\""
quote_fixture
printf '<p>x</p>\n<script type="module">\nvar A = /*quote:plugin/hooks/h.py*/ "x";\n</script>\n' > "$T/site/q.html"
expect "an unread marker in an inline script names its line" fail "site: site/q.html:3: a /*quote: marker is not followed by a single-quoted string"

# The home Open Graph card's headline is the landing page's <h1>.
base
card() { mkdir -p "$T/scripts/og"; printf 'CARDS = {"home": ("pill", "Careful and asks first.", "Lede.", 59, 65, 378, 221, 26)}\n' > "$T/scripts/og/render.py"; }
card
printf '<h1>Careful <span>and asks first.</span></h1>\n' > "$T/site/index.html"
expect "a home card headline equal to the landing h1 passes" pass ""
card
printf '<h1>Careful and asks later.</h1>\n' > "$T/site/index.html"
expect "a home card headline that differs from the landing h1 fails" fail "site: scripts/og/render.py: the home card headline \"Careful and asks first.\" is not the <h1> of site/index.html \"Careful and asks later.\""
base

# The repository root is the first positional argument, whatever the current directory (the convention of every check-*.py).
edit site/skills/demo.html '/<li>Merge.<\/li>/d'
out=$(cd / && python3 "$check" "$T" 2>&1) && got=pass || got=fail
case $out in *"has 2 Never rules, the page's Never callout 1"*) ;; *) got="$got without the Never message" ;; esac
if [ "$got" = fail ]; then echo "ok   check-site: ROOT names the tree to check"; else echo "FAIL check-site: ROOT names the tree to check: $got: $out" >&2; failed=1; fi
base

# scripts/_common.py: the dos-source digest check.sh, check-site.py, site-hashes.py and site-page.py share.
common="$root/scripts/_common.py"
printf -- '---\nstatus: current\nlast-verified: 2026-01-01\n---\nbody\n' > "$T/d.md"
printf -- '---\nstatus: current\nlast-verified: 2026-02-02\n---\nbody\n' > "$T/d2.md"
want=$(sed '/^last-verified: /d' "$T/d.md" | shasum -a 256 | cut -c1-12)
got=$(python3 "$common" digest "$T/d.md" "$T/d2.md" 2>&1)
if [ "$got" = "$want $T/d.md
$want $T/d2.md" ]; then echo "ok   _common: digest matches the documented sed|shasum command and ignores last-verified"; else echo "FAIL _common: digest: expected '$want' twice, got '$got'" >&2; failed=1; fi
if python3 "$common" digest "$T/missing.md" >/dev/null 2>&1; then echo "FAIL _common: a missing file fails" >&2; failed=1; else echo "ok   _common: a missing file fails"; fi

# site/assets/site.js marks the top menu's current item for any page inside that item's section (S8-14). Run in node
# against a minimal DOM stub; SITE_JS names the script to run (the red check points it at an older copy).
site_js=${SITE_JS:-$root/site/assets/site.js}
if command -v node >/dev/null 2>&1; then
  out=$(node - "$site_js" <<'JS' 2>&1
const fs = require('fs'), vm = require('vm');
const src = fs.readFileSync(process.argv[2], 'utf8');
const cases = [
  // [page path, data-root, expected current top-menu hrefs (relative to site/)]
  ['/dos/skills/review.html', '../', ['skills/index.html']],
  ['/dos/skills/index.html', '../', ['skills/index.html']],
  ['/dos/docs/reference/hooks.html', '../../', ['docs/index.html']],
  ['/dos/docs/index.html', '../', ['docs/index.html']],
  ['/dos/agents.html', '', ['agents.html']],
  ['/dos/workflow.html', '', []],
];
const items = ['index.html', 'docs/index.html', 'skills/index.html', 'agents.html'];
let bad = 0;
for (const [pathname, root, want] of cases) {
  const links = items.map(h => ({ h, attrs: {}, getAttribute(n) { return n === 'href' ? root + h : this.attrs[n] ?? null; }, setAttribute(n, v) { this.attrs[n] = v; } }));
  const stub = () => Object.assign([], { forEach: Array.prototype.forEach, length: 0 });
  const el = () => ({ setAttribute() {}, appendChild() {}, style: {}, classList: { add() {}, remove() {}, toggle() {}, contains() { return false; } } });
  const document = {
    documentElement: { getAttribute: () => root, classList: el().classList },
    body: el(),
    createElement(tag) {
      if (tag !== 'a') return el();
      let p = '';
      return { set href(v) { p = new URL(v, 'https://x.test' + pathname).pathname; }, get pathname() { return p; } };
    },
    querySelectorAll(sel) { return sel === '.site-nav a' ? links : stub(); },
    querySelector() { return null; },
    getElementById() { return null; },
  };
  const window = { addEventListener() {}, matchMedia: () => ({ matches: false, addEventListener() {} }) };
  vm.runInNewContext(src, { document, window, location: { pathname, search: '' } });
  const got = links.filter(l => l.attrs['aria-current'] === 'page').map(l => l.h);
  if (JSON.stringify(got) !== JSON.stringify(want)) { bad++; console.log('FAIL site.js top menu on ' + pathname + ': expected [' + want + '], got [' + got + ']'); }
}
process.exit(bad ? 1 : 0);
JS
  ); rc=$?
  if [ "$rc" -eq 0 ]; then echo "ok   site.js: the top menu marks the item whose section holds the page"; else echo "FAIL site.js: the top menu marks the item whose section holds the page" >&2; printf '%s\n' "$out" >&2; failed=1; fi
elif [ -n "${CI:-}" ]; then
  echo "FAIL site.js: node not found" >&2; failed=1
else
  echo "SKIP site.js top menu: node not found; CI runs it"
fi

# A control that does nothing without the script ships hidden with data-needs-script, and site.js shows it.
for hit in 'index.html:href="#try-guard"' 'skills/index.html:id="skill-filter-box"' '404.html:role="search"'; do
  if grep -F "${hit#*:}" "$root/site/${hit%%:*}" | grep -qF 'data-needs-script hidden'; then
    echo "ok   site/${hit%%:*}: ${hit#*:} is hidden until the script runs"
  else
    echo "FAIL site/${hit%%:*}: ${hit#*:} is not hidden until the script runs" >&2; failed=1
  fi
done
if command -v node >/dev/null 2>&1; then
  out=$(node - "$site_js" <<'JS' 2>&1
const fs = require('fs'), vm = require('vm');
const controls = [{ hidden: true }, { hidden: true }];
const none = () => Object.assign([], { forEach: Array.prototype.forEach });
const el = () => ({ setAttribute() {}, appendChild() {}, style: {}, classList: { add() {} } });
const document = {
  documentElement: { getAttribute: () => '', classList: el().classList },
  body: el(),
  createElement: () => Object.assign(el(), { pathname: '/dos/' }),
  querySelectorAll: sel => sel === '[data-needs-script]' ? controls : none(),
  querySelector: () => null,
  getElementById: () => null,
};
const window = { addEventListener() {}, matchMedia: () => ({ matches: false, addEventListener() {} }) };
vm.runInNewContext(fs.readFileSync(process.argv[2], 'utf8'), { document, window, location: { pathname: '/dos/', search: '' } });
process.exit(controls.some(c => c.hidden) ? 1 : 0);
JS
  ); rc=$?
  if [ "$rc" -eq 0 ]; then echo "ok   site.js: shows the controls that need it"; else echo "FAIL site.js: shows the controls that need it" >&2; printf '%s\n' "$out" >&2; failed=1; fi
elif [ -n "${CI:-}" ]; then
  echo "FAIL site.js: node not found" >&2; failed=1
else
  echo "SKIP site.js hidden controls: node not found; CI runs it"
fi

[ "$failed" -eq 0 ] && echo "check-site: all passed"
exit "$failed"
