#!/bin/sh
# Tests scripts/site-page.py, which renders a doc under docs/ into its page under site/docs/ in the site's chrome.
# Run from the repository root: sh tests/site-page.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
failed=0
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

cp "$T/docs/reference/old.md" "$T/docs/reference/missing.md"
python3 "$page" --root "$T" docs/reference/missing.md "Missing." >/dev/null 2>&1 &&
  { echo "FAIL a page missing from NAV fails" >&2; failed=1; } || echo "ok   a page missing from NAV fails"
printf '[gone](nope.md)\n' >> "$T/docs/reference/old.md"
python3 "$page" --root "$T" docs/reference/old.md >/dev/null 2>&1 &&
  { echo "FAIL a link to a missing file fails" >&2; failed=1; } || echo "ok   a link to a missing file fails"

[ "$failed" = 0 ] && echo "site-page: all passed"
exit $failed
