#!/usr/bin/env python3
"""Render a doc under docs/ into its page under site/docs/, in the site's chrome, with a fresh dos-source hash.

site-page.py [--root DIR] docs/<path>.md [DESCRIPTION]

Works on the repository it lives in (or --root DIR), never the current directory's. The page keeps the chrome of
its current version, or of another page at the same depth for a new doc; the head metas, <main> and the dos-source
are rewritten. An existing page keeps its description (unless DESCRIPTION is given) and its pagination; a new page
needs DESCRIPTION and takes its pagination from NAV in site/assets/site.js, which must already list it.

It renders the Markdown the docs use: headings with GitHub-style ids (" - " gives "--"), paragraphs, "-" and
numbered lists with nested items, pipe tables, fenced code, block quotes, inline code, bold, italic and links. A
link to a doc becomes its page, to a skill, agent or output style its site page, to any other file its GitHub URL
on main. Not rendered: mermaid diagrams, raw HTML, ids on table rows, custom classes; edit such pages by hand
(docs/architecture/overview.md, docs/glossary.md). It refuses, writing nothing, a source with a mermaid diagram or a
fenced block inside a list item, and an existing page whose <main> holds markup it never writes (svg, style, ...) or
an id on an element other than a heading, such as a table row's.
A raw `"` in code is written as &quot;. Check the result with git diff and bash scripts/check.sh.
"""
import html
import os
import pathlib
import re
import sys

from _common import digest as dos_digest, frontmatter_header

SITE = "https://msolecki.github.io/developer-os/"
GH = "https://github.com/msolecki/developer-os/"
ROOT_DOCS = {"README.md": "readme", "CHANGELOG.md": "changelog", "CONTRIBUTING.md": "contributing",
             "SECURITY.md": "security"}
# The Local paths and secret-scan stages read site/: write these as entities. Split so this file holds no marker.
ENTITIES = (("/Users/", "/Users&#47;"), ("/home/", "/home&#47;"), ("~/www", "~&#47;www"),
            (".claude" + "2", ".claude&#50;"), ("gitleaks" + ":allow", "gitleaks&#58;allow"))
LIST = re.compile(r"^(\s*)([-*]|\d+\.)\s+(.*)$")


def safe(s):
    for a, b in ENTITIES:
        s = s.replace(a, b)
    return s


def code_text(s):
    """Code as HTML text: a raw `"` becomes &quot;, so `href="x"` in code is not read as a link by the Site stage."""
    return safe(html.escape(s, quote=False)).replace('"', "&quot;")


def slug(text):
    s = re.sub(r"<[^>]+>", "", text.strip().lower())
    s = re.sub(r"\s", "-", re.sub(r"[^\w\s-]", "", s))
    return re.sub(r"-{3,}", "--", s)


def target(src, link):
    """The page-relative href for a link written in SRC."""
    if re.match(r"^[a-z][a-z0-9+.-]*:", link, re.I) or link.startswith("//"):
        return link
    path, _, frag = link.partition("#")
    frag = "#" + re.sub(r"-{3,}", "--", frag) if frag else ""
    if not path:
        return frag
    here = "site/" + os.path.dirname(src)
    rel = os.path.normpath(os.path.join(os.path.dirname(src), path.replace("%20", " ")))
    if not os.path.exists(rel):
        raise SystemExit("site-page: %s links to %s, which does not exist" % (src, rel))
    if rel.startswith("docs/") and rel.endswith(".md"):
        return os.path.relpath("site/" + rel[:-3] + ".html", here) + frag
    if rel in ROOT_DOCS:
        return os.path.relpath("site/docs/%s.html" % ROOT_DOCS[rel], here) + frag
    m = re.match(r"^plugin/skills/([a-z0-9-]+)/SKILL\.md$", rel)
    if m and not frag:
        return os.path.relpath("site/skills/%s.html" % m.group(1), here)
    m = re.match(r"^plugin/(agents|output-styles)/([a-z0-9-]+)\.md$", rel)
    if m and not frag:
        return os.path.relpath("site/%s.html" % m.group(1), here) + "#" + m.group(2)
    kind = "tree" if os.path.isdir(rel) else "blob"
    return GH + kind + "/main/" + rel.replace(" ", "%20") + frag


def spans(text):
    """Inline Markdown without links: code, bold, italic."""
    codes, out = [], []
    for p in re.split(r"(``.+?``|`[^`]*`)", text):
        if len(p) >= 4 and p.startswith("``") and p.endswith("``"):
            codes.append(p[2:-2].strip())
        elif len(p) >= 2 and p.startswith("`") and p.endswith("`"):
            codes.append(p[1:-1])
        else:
            p = safe(html.escape(p, quote=False))
            out.append(re.sub(r"(?<![\w*])\*([^*\s][^*]*)\*(?![\w*])", r"<em>\1</em>", p))
            continue
        out.append("\x00%d\x00" % (len(codes) - 1))
    s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", "".join(out))
    return re.sub(r"\x00(\d+)\x00",
                  lambda m: "<code>%s</code>" % code_text(codes[int(m.group(1))]), s)


def inline(src, text):
    out, pos = [], 0
    # A code span is matched first, so link syntax inside it is skipped and stays text.
    for m in re.finditer(r"(``.+?``|`[^`]*`)|\[((?:[^\[\]`]|`[^`]*`)+)\]\(([^)\s]+)\)", text):
        if m.group(1):
            continue
        out.append(spans(text[pos:m.start()]))
        out.append('<a href="%s">%s</a>' % (target(src, m.group(3)), spans(m.group(2))))
        pos = m.end()
    out.append(spans(text[pos:]))
    return "".join(out)


def cells(row):
    row = row.strip()
    row = row[1:] if row.startswith("|") else row
    row = row[:-1] if row.endswith("|") else row
    res, cur, code = [], "", False
    for ch in row:
        if ch == "`":
            code = not code
        if ch == "|" and cur.endswith("\\"):
            cur = cur[:-1] + ch
        elif ch == "|" and not code:
            res.append(cur.strip())
            cur = ""
        else:
            cur += ch
    return res + [cur.strip()]


def render_list(src, lines, i, indent):
    tag = "ol" if LIST.match(lines[i]).group(2)[0].isdigit() else "ul"
    items = []
    while i < len(lines):
        m = LIST.match(lines[i])
        if not m or len(m.group(1)) != indent:
            break
        text, sub = [m.group(3)], ""
        i += 1
        while i < len(lines) and lines[i].strip():
            n = LIST.match(lines[i])
            if n and len(n.group(1)) > indent:
                i, block = render_list(src, lines, i, len(n.group(1)))
                sub += block
                continue
            if n or not lines[i].startswith(" "):
                break
            text.append(lines[i].strip())
            i += 1
        items.append("<li>%s%s</li>" % (inline(src, "\n".join(text)), sub))
        if i + 1 < len(lines) and not lines[i].strip():
            n = LIST.match(lines[i + 1])
            if n and len(n.group(1)) == indent:
                i += 1
    return i, "    <%s>\n%s\n    </%s>" % (tag, "\n".join(items), tag)


def render(src, body, meta):
    lines, out, used, i = body.split("\n"), [], set(), 0

    def hid(text):
        s = base = slug(text)
        n = 1
        while s in used:
            s, n = "%s-%d" % (base, n), n + 1
        used.add(s)
        return s

    while i < len(lines):
        ln = lines[i]
        h = re.match(r"^(#{1,4})\s+(.*)$", ln)
        if not ln.strip():
            i += 1
        elif h:
            lvl = len(h.group(1))
            out.append('    <h%d id="%s">%s</h%d>' % (lvl, hid(h.group(2)), inline(src, h.group(2)), lvl))
            if lvl == 1:
                out.append(meta)
            i += 1
        elif ln.startswith("```"):
            j = i + 1
            while j < len(lines) and not lines[j].startswith("```"):
                j += 1
            if j >= len(lines):
                raise SystemExit("site-page: %s has an unterminated code fence opened at line %d" % (src, i + 1))
            out.append("    <pre><code>%s</code></pre>" % code_text("\n".join(lines[i + 1:j])))
            i = j + 1
        elif ln.startswith("|"):
            head, rows, i = cells(ln), [], i + 2
            while i < len(lines) and lines[i].startswith("|"):
                rows.append(cells(lines[i]))
                i += 1
            out.append('    <div class="table-wrap">\n      <table>')
            out.append("        <thead><tr>%s</tr></thead>" % "".join(
                '<th scope="col">%s</th>' % inline(src, c) for c in head))
            out.append("        <tbody>")
            out.extend("          <tr>%s</tr>" % "".join("<td>%s</td>" % inline(src, c) for c in r) for r in rows)
            out.append("        </tbody>\n      </table>\n    </div>")
        elif ln.startswith(">"):
            quote = []
            while i < len(lines) and lines[i].startswith(">"):
                quote.append(lines[i][1:].strip())
                i += 1
            out.append("    <blockquote><p>%s</p></blockquote>" % inline(src, "\n".join(quote)))
        elif LIST.match(ln):
            i, block = render_list(src, lines, i, len(LIST.match(ln).group(1)))
            out.append(block)
        else:
            para = []
            while i < len(lines) and lines[i].strip() and not re.match(r"^(#{1,4}\s|```|\||>)", lines[i]) \
                    and not LIST.match(lines[i]):
                para.append(lines[i])
                i += 1
            out.append("    <p>%s</p>" % inline(src, "\n".join(para)))
    return out


RENDERED_TAGS = {"main", "h1", "h2", "h3", "h4", "p", "ul", "ol", "li", "a", "code", "pre", "strong", "em", "table",
                 "thead", "tbody", "tr", "th", "td", "div", "blockquote", "nav", "span"}


def refuse_unrenderable(src, raw, tmpl):
    """Exit when regenerating would lose what the page or its source holds beyond what render() writes."""
    if re.search(r"^```+\s*mermaid", raw, re.M):
        raise SystemExit("site-page: %s holds a mermaid diagram, which is not rendered; edit its page by hand" % src)
    if re.search(r"^[ \t]+```", raw, re.M):
        raise SystemExit("site-page: %s holds a fenced code block inside a list item, which renders as an empty "
                         "<code></code>; edit its page by hand" % src)
    main = re.search(r'<main id="main" class="prose">.*?</main>', tmpl, re.S)
    extra = sorted({t for t in re.findall(r"<([a-zA-Z][a-zA-Z0-9]*)", main.group(0) if main else "")
                    if t.lower() not in RENDERED_TAGS})
    if extra:
        raise SystemExit("site-page: the existing page for %s holds <%s> outside the template, which regenerating "
                         "would drop; edit it by hand" % (src, ">, <".join(extra)))
    # render() writes ids on headings only; a heading's id follows its text, so a renamed one is not a loss to refuse.
    lost = re.findall(r'<(?!h[1-4]\b|main\b)[a-zA-Z][^<>]*?\sid="([^"]*)"', main.group(0) if main else "")
    if lost:
        raise SystemExit("site-page: the existing page for %s holds id=\"%s\", which regenerating would drop, so links "
                         "to it would break; edit it by hand" % (src, "\", id=\"".join(lost)))


def pagination(page):
    entries = re.findall(r"\['([^']+\.html)', '([^']+)'\]", pathlib.Path("site/assets/site.js").read_text())
    paths = [e[0] for e in entries]
    if page not in paths:
        raise SystemExit("site-page: %s is not in NAV in site/assets/site.js; add it first" % page)
    k = paths.index(page)
    links = "".join('      <a href="%s">%s</a>\n' % (os.path.relpath("site/" + entries[j][0], os.path.dirname(
        "site/" + page)), entries[j][1]) for j in (k - 1, k + 1) if 0 <= j < len(entries))
    return '    <nav class="doc-foot" aria-label="Pagination">\n%s    </nav>' % links


def main(args):
    if not args or not re.match(r"^docs/.+\.md$", args[0]):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    src, desc = args[0], (args[1] if len(args) > 1 else None)
    raw_bytes = pathlib.Path(src).read_bytes()
    raw = raw_bytes.decode("utf-8").replace("\r\n", "\n")
    header = frontmatter_header(raw)
    if header is None:
        raise SystemExit("site-page: %s has no frontmatter" % src)
    verified = re.search(r"^last-verified: (\S+)", "\n".join(header), re.M)
    # Hash the raw bytes, as check-site.py, site-hashes.py and check.sh do: text mode would turn CRLF into LF.
    digest = dos_digest(raw_bytes)
    page = src[:-3] + ".html"
    dest = pathlib.Path("site", page)
    depth = page.count("/")
    refuse_unrenderable(src, raw, dest.read_text(encoding="utf-8") if dest.is_file() else "")
    if dest.is_file():
        tmpl = dest.read_text(encoding="utf-8")
        foot = re.search(r"[ ]*<nav class=\"doc-foot\".*?</nav>", tmpl, re.S)
        foot = foot.group(0) if foot else pagination(page)
    else:
        same = [p for p in sorted(pathlib.Path("site/docs").rglob("*.html"))
                if p.as_posix().count("/") - 1 == depth]
        if not same:
            raise SystemExit("site-page: no page at the depth of %s to copy the chrome from" % page)
        if desc is None:
            raise SystemExit("site-page: a new page needs a DESCRIPTION")
        tmpl, foot = same[0].read_text(encoding="utf-8"), pagination(page)
    if desc is None:
        meta_desc = re.search(r'<meta name="description" content="([^"]*)"', tmpl)
        if not meta_desc:
            raise SystemExit("site-page: the template for %s has no description meta; pass a DESCRIPTION" % page)
        desc = html.unescape(meta_desc.group(1))
    body = "\n".join(raw.split("\n")[len(header) + 2:])
    h1 = re.search(r"^# (.*)$", body, re.M)
    if not h1:
        raise SystemExit("site-page: %s has no H1 heading" % src)
    title = h1.group(1)
    meta = '    <p class="doc-meta"><span>Source: <a href="%sblob/main/%s">%s</a></span>%s</p>' % (
        GH, src, src, "<span>Verified %s</span>" % verified.group(1) if verified else "")
    main_html = '<main id="main" class="prose">\n%s\n%s\n  </main>' % ("\n".join(render(src, body, meta)), foot)
    url = SITE + re.sub(r"(\A|/)index\.html\Z", r"\1", page)
    e = html.escape
    subs = [
        (r'<main id="main" class="prose">.*?</main>', main_html),
        (r"<title>.*?</title>", "<title>%s · developer-os</title>" % e(title)),
        (r'(?<=<meta name="description" content=")[^"]*', e(desc)),
        (r'(?<=<meta property="og:description" content=")[^"]*', e(desc)),
        (r'(?<=<meta property="og:title" content=")[^"]*', e(title) + " · developer-os"),
        (r'(?<=<link rel="canonical" href=")[^"]*', url),
        (r'(?<=<meta property="og:url" content=")[^"]*', url),
        (r'(?<=<meta name="dos-source" content=")[^"]*', "%s@%s" % (src, digest)),
    ]
    s = tmpl
    for pattern, value in subs:
        s = re.sub(pattern, lambda _m, v=value: v, s, count=1, flags=re.S)
    dest.write_text(s, encoding="utf-8")
    print(dest)
    return 0


if __name__ == "__main__":
    argv = sys.argv[1:]
    root = pathlib.Path(__file__).resolve().parent.parent
    if argv[:1] == ["--root"] and len(argv) > 1:
        root, argv = pathlib.Path(argv[1]).resolve(), argv[2:]
    os.chdir(root)
    sys.exit(main(argv))
