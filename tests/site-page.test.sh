#!/bin/sh
# Tests scripts/site-page.py, which renders a doc under docs/ into its page under site/docs/ in the site's chrome.
# Run from the repository root: sh tests/site-page.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
root=$(cd "$(dirname "$0")/.." && pwd)
page="$root/scripts/site-page.py"
# has LABEL FILE TEXT: the case passes when FILE contains TEXT as a fixed string.
has() {
  if grep -qF -- "$3" "$2"; then echo "ok   $1"; else echo "FAIL $1: no $3 in $2" >&2; failed=1; fi
}
hash() { sed '/^last-verified: /d' "$T/$1" | shasum -a 256 | cut -c1-12; }

mkdir -p "$T/docs/reference" "$T/site/docs/reference" "$T/site/assets" "$T/site/skills" "$T/plugin/skills/demo" "$T/scripts"
printf -- '---\nname: demo\n---\n' > "$T/plugin/skills/demo/SKILL.md"
: > "$T/scripts/tool.py"
cat > "$T/site/assets/site.js" <<'EOF'
  var NAV = [
    ['Reference', [
      ['docs/reference/old.html', 'Old reference'],
      ['docs/reference/new.html', 'New reference'],
      ['docs/glossary.html', 'Glossary'],
    ]],
  ];
EOF
cat > "$T/site/docs/reference/old.html" <<'EOF'
<!doctype html>
<html lang="en" data-root="../../">
<head>
<title>Old · developer-os</title>
<meta name="description" content="The old page &amp; its words.">
<link rel="canonical" href="https://msolecki.github.io/developer-os/docs/reference/old.html">
<meta property="og:title" content="Old · developer-os">
<meta property="og:description" content="The old page &amp; its words.">
<meta property="og:url" content="https://msolecki.github.io/developer-os/docs/reference/old.html">
<meta name="dos-source" content="docs/reference/old.md@000000000000">
</head>
<body>
  <main id="main" class="prose">
    <h1 id="old">Old</h1>
    <nav class="doc-foot" aria-label="Pagination">
      <a href="kept.html">Kept link</a>
    </nav>
  </main>
</body>
</html>
EOF
cat > "$T/docs/reference/old.md" <<'EOF'
---
status: current
owner: t
last-verified: 2026-01-02
---

# Old

Kept words.
EOF
cat > "$T/docs/reference/new.md" <<'EOF'
---
status: current
owner: t
last-verified: 2026-01-02
---

# New reference

A [sibling](old.md#old) and the [demo skill](../../plugin/skills/demo/SKILL.md), a [script](../../scripts/tool.py),
`code with **stars**` and **bold `code`** in /Users/someone/x.

## Hooks - `guard.py`

| Name | Value |
|---|---|
| `a\|b` | one |

- First item
  - Nested item
- Second item

```
/home/someone/raw <tag>
```
EOF

python3 "$page" --root "$T" docs/reference/new.md >/dev/null 2>&1 &&
  { echo "FAIL a new page without a description fails" >&2; failed=1; } || echo "ok   a new page without a description fails"
(cd / && python3 "$page" --root "$T" docs/reference/new.md "A new page." >/dev/null) ||
  { echo "FAIL renders a new page from another directory" >&2; failed=1; }
new="$T/site/docs/reference/new.html"
has "new page: dos-source hash" "$new" "docs/reference/new.md@$(hash docs/reference/new.md)\""
has "new page: title" "$new" "<title>New reference · developer-os</title>"
has "new page: canonical" "$new" '<link rel="canonical" href="https://msolecki.github.io/developer-os/docs/reference/new.html">'
has "new page: description" "$new" '<meta name="description" content="A new page.">'
has "new page: pagination from NAV" "$new" '<a href="old.html">Old reference</a>'
has "heading id: \" - \" gives --" "$new" '<h2 id="hooks--guardpy">'
has "doc link becomes a page with its fragment" "$new" '<a href="old.html#old">sibling</a>'
has "skill link becomes its site page" "$new" '<a href="../../skills/demo.html">demo skill</a>'
has "other file links to GitHub on main" "$new" 'https://github.com/msolecki/developer-os/blob/main/scripts/tool.py'
has "code keeps its stars" "$new" '<code>code with **stars**</code>'
has "bold holds code" "$new" '<strong>bold <code>code</code></strong>'
has "local path written as an entity" "$new" '/Users&#47;someone'
has "local path in a code block as an entity" "$new" '/home&#47;someone/raw &lt;tag&gt;'
has "escaped pipe stays in its cell" "$new" '<td><code>a|b</code></td>'
has "nested list" "$new" '<li>First item    <ul>'
has "verified date" "$new" '<span>Verified 2026-01-02</span>'

python3 "$page" --root "$T" docs/reference/old.md >/dev/null
old="$T/site/docs/reference/old.html"
has "existing page keeps its description" "$old" '<meta name="description" content="The old page &amp; its words.">'
has "existing page keeps its pagination" "$old" '<a href="kept.html">Kept link</a>'
has "existing page gets its text" "$old" '<p>Kept words.</p>'
has "existing page gets a fresh hash" "$old" "docs/reference/old.md@$(hash docs/reference/old.md)\""

# A raw quote in code is written as &quot;, so the Site stage does not read href="..." in code as a link.
printf -- '---\nstatus: current\nowner: t\nlast-verified: 2026-01-02\n---\n\n# Quotes\n\nA chip `<a href="skills/x.html">` here.\n\n```\n<a href="y.html">\n```\n' > "$T/docs/reference/quotes.md"
cp "$T/site/docs/reference/old.html" "$T/site/docs/reference/quotes.html"
python3 "$page" --root "$T" docs/reference/quotes.md >/dev/null
q="$T/site/docs/reference/quotes.html"
has "inline code writes a quote as &quot;" "$q" '<code>&lt;a href=&quot;skills/x.html&quot;&gt;</code>'
has "a code block writes a quote as &quot;" "$q" '&lt;a href=&quot;y.html&quot;&gt;'
grep -qF '<code><a href="' "$q" || grep -qF '&lt;a href="' "$q" &&
  { echo "FAIL a raw quote survives in code" >&2; failed=1; } || echo "ok   no raw href quote survives in code"

# A page with content the renderer cannot write, or a source it cannot render, is refused, not overwritten.
for kind in svg mermaid fence; do
  printf -- '---\nstatus: current\nowner: t\nlast-verified: 2026-01-02\n---\n\n# Hand %s\n\nWords.\n' "$kind" > "$T/docs/reference/hand-$kind.md"
  cp "$T/site/docs/reference/old.html" "$T/site/docs/reference/hand-$kind.html"
done
sed 's|<h1 id="old">Old</h1>|<h1 id="old">Old</h1><svg viewBox="0 0 1 1"><path d="M0 0"/></svg>|' "$T/site/docs/reference/hand-svg.html" > "$T/x" && mv "$T/x" "$T/site/docs/reference/hand-svg.html"
printf '\n```mermaid\ngraph TD\n```\n' >> "$T/docs/reference/hand-mermaid.md"
printf '\n1. Step\n\n   ```\n   code\n   ```\n' >> "$T/docs/reference/hand-fence.md"
for kind in svg mermaid fence; do
  before=$(cat "$T/site/docs/reference/hand-$kind.html")
  out=$(python3 "$page" --root "$T" "docs/reference/hand-$kind.md" 2>&1) &&
    { echo "FAIL a $kind page is refused" >&2; failed=1; } || echo "ok   a $kind page is refused"
  case $out in *"edit"*"by hand"*) echo "ok   the $kind refusal says to edit by hand" ;; *) echo "FAIL the $kind refusal: $out" >&2; failed=1 ;; esac
  [ "$before" = "$(cat "$T/site/docs/reference/hand-$kind.html")" ] &&
    echo "ok   the refused $kind page is untouched" || { echo "FAIL the refused $kind page changed" >&2; failed=1; }
done

# An id the renderer does not write, such as a glossary row's, is a link target that regenerating would drop. An id
# it does write (a heading, the chrome's <main>) is not.
printf -- '---\nstatus: current\nowner: t\nlast-verified: 2026-01-02\n---\n\n# Terms\n\n| Term | Meaning |\n|---|---|\n| Skill | A thing |\n' > "$T/docs/reference/terms.md"
terms="$T/site/docs/reference/terms.html"
cp "$T/site/docs/reference/old.html" "$terms"
python3 "$page" --root "$T" docs/reference/terms.md >/dev/null 2>&1 && python3 "$page" --root "$T" docs/reference/terms.md >/dev/null 2>&1 &&
  echo "ok   a page holding only rendered ids is regenerated" || { echo "FAIL a page holding only rendered ids is regenerated" >&2; failed=1; }
sed 's|<tr><td>Skill</td>|<tr id="skill"><td>Skill</td>|' "$terms" > "$T/x" && mv "$T/x" "$terms"
has "setup: the row has its id" "$terms" '<tr id="skill">'
before=$(cat "$terms")
out=$(python3 "$page" --root "$T" docs/reference/terms.md 2>&1) &&
  { echo "FAIL a row id is refused" >&2; failed=1; } || echo "ok   a row id is refused"
case $out in *'id="skill"'*"by hand"*) echo "ok   the id refusal names it and says to edit by hand" ;; *) echo "FAIL the id refusal: $out" >&2; failed=1 ;; esac
[ "$before" = "$(cat "$terms")" ] && echo "ok   the page with a row id is untouched" || { echo "FAIL the page with a row id changed" >&2; failed=1; }

cp "$T/docs/reference/old.md" "$T/docs/reference/missing.md"
python3 "$page" --root "$T" docs/reference/missing.md "Missing." >/dev/null 2>&1 &&
  { echo "FAIL a page missing from NAV fails" >&2; failed=1; } || echo "ok   a page missing from NAV fails"
printf '[gone](nope.md)\n' >> "$T/docs/reference/old.md"
python3 "$page" --root "$T" docs/reference/old.md >/dev/null 2>&1 &&
  { echo "FAIL a link to a missing file fails" >&2; failed=1; } || echo "ok   a link to a missing file fails"

# Link syntax inside a code span stays text: no link, no missing-path refusal.
printf -- '---\nstatus: current\nowner: t\nlast-verified: 2026-01-02\n---\n\n# Spans\n\nWrite `[text](no/such.md)` for a link.\n' > "$T/docs/reference/spans.md"
cp "$T/site/docs/reference/old.html" "$T/site/docs/reference/spans.html"
python3 "$page" --root "$T" docs/reference/spans.md >/dev/null 2>&1 || { echo "FAIL a link in a code span is rendered" >&2; failed=1; }
has "link syntax in a code span stays text" "$T/site/docs/reference/spans.html" '<code>[text](no/such.md)</code>'

# The dos-source hash is of the raw bytes, so a CRLF source gets the hash the other digest copies compute.
printf -- '---\r\nstatus: current\r\nowner: t\r\nlast-verified: 2026-01-02\r\n---\r\n\r\n# Crlf\r\n\r\nWords.\r\n' > "$T/docs/reference/crlf.md"
cp "$T/site/docs/reference/old.html" "$T/site/docs/reference/crlf.html"
python3 "$page" --root "$T" docs/reference/crlf.md >/dev/null 2>&1 || { echo "FAIL a CRLF source is rendered" >&2; failed=1; }
has "CRLF source: dos-source hash is of the raw bytes" "$T/site/docs/reference/crlf.html" "docs/reference/crlf.md@$(hash docs/reference/crlf.md)\""

# The shared frontmatter reader reads CRLF as LF, so no caller re-implements the split to strip `\r`.
got=$(python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import _common as c
t = "---\r\nname: x\r\n---\r\nBody\r\n"
print(c.frontmatter_header(t), c.frontmatter(t)[0], c.body_lines(t)[:3])' "${COMMON_DIR:-$root/scripts}" 2>&1)
want="['name: x'] {'name': 'x'} ['', '', '']"
[ "$got" = "$want" ] && echo "ok   _common reads a CRLF frontmatter as LF" ||
  { echo "FAIL _common reads a CRLF frontmatter as LF: $got" >&2; failed=1; }

# An existing page without a description meta and no DESCRIPTION is refused with a message, not a traceback.
printf -- '---\nstatus: current\nowner: t\nlast-verified: 2026-01-02\n---\n\n# Nometa\n\nWords.\n' > "$T/docs/reference/nometa.md"
grep -v 'name="description"' "$T/site/docs/reference/old.html" > "$T/site/docs/reference/nometa.html"
out=$(python3 "$page" --root "$T" docs/reference/nometa.md 2>&1) &&
  { echo "FAIL a template without a description is refused" >&2; failed=1; }
case $out in "site-page: "*"description"*) echo "ok   a template without a description is refused with a site-page: message" ;; *) echo "FAIL no-description refusal: $out" >&2; failed=1 ;; esac

# An open fence or a page without an H1 is refused with a site-page: message, not a traceback.
printf -- '---\nstatus: current\nowner: t\nlast-verified: 2026-01-02\n---\n\n# Open\n\n```\nnever closed\n' > "$T/docs/reference/openfence.md"
printf -- '---\nstatus: current\nowner: t\nlast-verified: 2026-01-02\n---\n\nNo heading here.\n' > "$T/docs/reference/noh1.md"
for kind in openfence noh1; do
  cp "$T/site/docs/reference/old.html" "$T/site/docs/reference/$kind.html"
  out=$(python3 "$page" --root "$T" "docs/reference/$kind.md" 2>&1) &&
    { echo "FAIL $kind is refused" >&2; failed=1; }
  case $out in "site-page: "*"docs/reference/$kind.md"*) echo "ok   $kind is refused with a site-page: message" ;; *) echo "FAIL $kind refusal: $out" >&2; failed=1 ;; esac
done

[ "$failed" = 0 ] && echo "site-page: all passed"
exit $failed
