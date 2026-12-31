#!/usr/bin/env python3
"""Site structure: skill and agent pages carry what their source states as a list, so a fresh dos-source hash on a
page that lacks the change still fails. Pages under site/docs/ are compared word for word by the Site stage instead.

The repository root is the first argument, default `.` (every check-*.py that takes a root does the same).

check-site.py [ROOT [BASE]] fails on the rules docs/development.md lists under the Site stage, exit 1; it also fails when a
size in docs/reference/rules.md, docs/CURRENT-STATE.md or docs/architecture/overview.md differs from the file, or when a
skill's ## Never or ## Stop point has another hash than scripts/site-rules.txt keeps for its page. With BASE it also
warns, without changing the exit status, for each skill, agent or output-style page whose diff against BASE changes
only dos-source lines (a refreshed hash with no text change is the likely mistake), and for each skill page left as it
was while another file of the skill (references/, scripts) changed.

It also fails when text the site quotes from the plugin is not in the file it names: an element with
data-quote="plugin/<file>" in site/**/*.html, or a string literal right after /*quote:plugin/<file>*/ in site/**/*.js
and in the inline scripts of a page; data-quote-fill="Bash, 3" (or `fill=Bash,3` in the comment) lists values the page
shows where the message has a %d or %s. A marker in another form, or a literal continued with +, is an error.

check-site.py [ROOT] since SOURCE HASH (ROOT may be left out before `since`) prints the last of SOURCE's 200 latest commits whose content has that dos-source
hash, nothing when none has, so the Site stage can show the source diff since the page was written.
"""
import glob
import html
import os
import re
import subprocess
import sys

from _common import RULES_FILE, digest, frontmatter, frontmatter_header, read_rules, rules_digest, tool_names, tools_field

SECTION = r"^## %s[ \t]*$(.*?)(?=^## |\Z)"
SUMMARY_PAGES = ["site/skills", "site/agents.html", "site/output-styles.html"]


def text_of(fragment):
    return " ".join(html.unescape(re.sub(r"<[^>]+>", " ", fragment)).split())


def skill_errors(src, page):
    fields, body = frontmatter(open(src, encoding="utf-8").read())
    page_html = open(page, encoding="utf-8").read()
    errs = []
    never = re.search(SECTION % "Never", body, re.M | re.S)
    if never:
        want = len(re.findall(r"^- \S", never.group(1), re.M))
        box = re.search(r'<div class="callout never">(.*?)</div>', page_html, re.S)
        got = len(re.findall(r"<li\b", box.group(1))) if box else 0
        if want != got:
            errs.append("site: %s: %s has %d Never rules, the page's Never callout %d; carry the rules into the page"
                        % (page, src, want, got))
    if re.search(SECTION % "Stop point", body, re.M | re.S) and 'id="stops-when"' not in page_html:
        errs.append("site: %s: %s has a ## Stop point, the page no \"Stops when\" callout (id=\"stops-when\")"
                    % (page, src))
    desc = fields.get("description", "")
    use = re.search(r"(?:^|[.;]\s+)Use\b", desc)
    chips = {text_of(c) for c in re.findall(r'<li class="chip">(.*?)</li>', page_html, re.S)}
    for phrase in re.findall(r'"([^"]+)"', desc[use.start():] if use else ""):
        if " ".join(phrase.split()) not in chips:
            errs.append("site: %s: the trigger \"%s\" in %s's description is not a chip on the page" % (page, phrase, src))
    return errs


def rules_errors():
    """Each skill page was last checked against the current wording of its skill's ## Never and ## Stop point: the
    bullet count and the dos-source hash both pass a page that keeps a reworded limit."""
    errs, stored, pages = [], read_rules(), set()
    for src in sorted(glob.glob("plugin/skills/*/SKILL.md")):
        page = "site/skills/%s.html" % os.path.basename(os.path.dirname(src))
        want = rules_digest(src)
        if want is None or not os.path.isfile(page):
            continue
        pages.add(page)
        if stored.get(page) != want:
            errs.append("site: %s: %s's ## Never or ## Stop point changed since the page was checked against them; carry "
                        "the change into the page, then run python3 scripts/site-hashes.py --rules %s" % (page, src, page))
    for page in sorted(set(stored) - pages):
        errs.append("site: %s: %s is no skill page with a ## Never or ## Stop point; remove its line" % (RULES_FILE, page))
    return errs


def support_pages(base):
    """(page, files): skills whose files beside SKILL.md changed against BASE (untracked included) while their page did
    not. The page summarizes references/ and scripts too, and no hash covers them."""
    changed = git("diff", "--name-only", "-z", base, "--", "plugin/skills", "site/skills")
    changed += git("ls-files", "-z", "--others", "--exclude-standard", "--", "plugin/skills")
    paths = set(changed.decode("utf-8", "replace").split("\0"))
    skills = {}
    for p in sorted(paths):
        parts = p.split("/")
        if parts[:2] == ["plugin", "skills"] and len(parts) > 3 and "__pycache__" not in parts:
            skills.setdefault("site/skills/%s.html" % parts[2], []).append(p)
    return [(page, files) for page, files in sorted(skills.items()) if os.path.isfile(page) and page not in paths]


def agent_tools(src):
    """The `tools:` names (comma, [flow] or block list), or None when the agent has no tools: line."""
    return tools_field(frontmatter_header(open(src, encoding="utf-8").read()))


def agent_errors():
    page = "site/agents.html"
    if not os.path.isfile(page):
        return []
    page_html = open(page, encoding="utf-8").read()
    sections = dict(re.findall(r'<h2 id="([^"]+)">.*?</h2>(.*?)(?=<h2 |\Z)', page_html, re.S))
    errs = []
    agents = sorted(glob.glob("plugin/agents/*.md"))
    names = {os.path.basename(a)[:-3] for a in agents}
    for src in agents:
        name = os.path.basename(src)[:-3]
        if name not in sections:
            errs.append("site: %s: no <h2 id=\"%s\"> section for %s" % (page, name, src))
            continue
        facts = {text_of(k): text_of(v) for k, v in re.findall(r"<dt>(.*?)</dt>\s*<dd>(.*?)</dd>", sections[name], re.S)}
        fields, _ = frontmatter(open(src, encoding="utf-8").read())
        tools = agent_tools(src)
        if tools is not None and tool_names(facts.get("Tools", "")) != tools:
            errs.append("site: %s: %s lists tools \"%s\", %s has %s" % (page, name, facts.get("Tools", ""), src,
                                                                         ", ".join(sorted(tools))))
        for key, label in (("model", "Model"), ("maxTurns", "Turn cap")):
            if key in fields and facts.get(label) != fields[key]:
                errs.append("site: %s: %s says %s \"%s\", %s has %s: %s"
                            % (page, name, label, facts.get(label, ""), src, key, fields[key]))
    for name, body in sections.items():
        if re.search(r"<dt>Tools</dt>", body) and name not in names:
            errs.append("site: %s: section %s has a Tools fact but no plugin/agents/%s.md" % (page, name, name))
    return errs


def kb(n):
    """Bytes as the docs write them: kilobytes of 1000 bytes, one decimal, rounded half up."""
    tenths = (n + 50) // 100
    return "%d.%d" % (tenths // 10, tenths % 10)


def size_errors():
    """The sizes docs/reference/rules.md, docs/CURRENT-STATE.md and docs/architecture/overview.md state against the
    files they describe. A doc that does not exist is skipped; a doc that exists must state each size."""
    errs = []

    def doc(path):
        return open(path, encoding="utf-8").read() if os.path.isfile(path) else None

    def sizes(pattern):
        return [os.path.getsize(p) for p in sorted(glob.glob(pattern))]

    rules = {n: "plugin/rules/%s.md" % n for n in ("core", "parallel", "delegate")}
    text = doc("docs/reference/rules.md")
    for name, src in rules.items():
        if text is None or not os.path.isfile(src):
            continue
        row = re.search(r"^\| \[%s\.md\].*$" % name, text, re.M)
        got = re.findall(r"\| (\d+) bytes(?= \|)", row.group(0)) if row else []  # the Size column follows the Budget one
        want = os.path.getsize(src)
        if not got or int(got[-1]) != want:
            errs.append("docs: docs/reference/rules.md: the %s.md row says %s bytes, %s is %d bytes"
                        % (name, got[-1] if got else "no size", src, want))
    text = doc("docs/CURRENT-STATE.md")
    if text is not None and os.path.isfile(rules["core"]):
        m = re.search(r"\((\d+) of its \d+ bytes\)", text)
        want = os.path.getsize(rules["core"])
        if not m or int(m.group(1)) != want:
            errs.append("docs: docs/CURRENT-STATE.md: says core.md is %s bytes, %s is %d bytes"
                        % (m.group(1) if m else "of no size", rules["core"], want))
    text = doc("docs/architecture/overview.md")
    if text is None:
        return errs
    for name, src in rules.items():
        if os.path.isfile(src):
            row = re.search(r"^\| `rules/%s\.md`.*$" % name, text, re.M)
            m = re.search(r"\| About ([\d.]+) KB \|", row.group(0)) if row else None
            if not m or m.group(1) != kb(os.path.getsize(src)):
                errs.append("docs: docs/architecture/overview.md: the rules/%s.md row says %s KB, %s is %s KB"
                            % (name, m.group(1) if m else "no size", src, kb(os.path.getsize(src))))
    for label, pattern in (("A skill's body", "plugin/skills/*/SKILL.md"), ("An agent's body", "plugin/agents/*.md"),
                           ("An output style", "plugin/output-styles/*.md")):
        found = sizes(pattern)
        row = re.search(r"^\| %s \|.*$" % re.escape(label), text, re.M)
        m = re.search(r"\| ([\d.]+)–([\d.]+) KB", row.group(0)) if row else None
        if not found:
            continue
        want = (kb(min(found)), kb(max(found)))
        if not m or m.groups() != want:
            errs.append("docs: docs/architecture/overview.md: the %s row says %s, %s hold %s–%s KB"
                        % (label, "%s–%s KB" % m.groups() if m else "no size", pattern, want[0], want[1]))
    return errs


HTML_QUOTE = re.compile(r'<(\w+)\b([^>]*\bdata-quote="[^"]*"[^>]*)>(.*?)</\1>', re.S)
SCRIPT = re.compile(r"<script\b[^>]*>(.*?)</script>", re.S | re.I)
# Markers are found loosely and read strictly, so a form that is not read is reported instead of skipped.
HTML_MARKER = re.compile(r"<[A-Za-z][\w-]*\s[^<>]*?(?<![\w-])data-quote\s*=[^<>]*>")
JS_MARKER = re.compile(r"(?:/\*+|//+)\s*quote:")
# A "+" after the literal, with any blanks and comments before it.
JS_CONCAT = re.compile(r"(?:\s|/\*(?:[^*]|\*(?!/))*\*/|//[^\n]*)*\+")
# The path never runs past the marker's own "*/", so an unread marker cannot borrow a later marker's literal.
JS_QUOTE = re.compile(r"/\*\s*quote:((?:(?!\*/)\S)+?)(?:\s+fill=([^*]*?))?\s*\*/\s*'((?:[^'\\]|\\.)*)'")
# What a plugin message fills in at run time: a `%d`, `%s` or `%(name)s` the page shows as a value.
PLACEHOLDER = r"(?:%[ds]|%\([A-Za-z_]\w*\)[ds])"


def quote_source(path, cache):
    """A plugin file as text to search: runs of whitespace folded to one space, adjacent string literals ("a" "b" over
    two lines, as Python writes a long message) joined. None when it is no file under plugin/."""
    if path not in cache:
        ok = path.startswith("plugin/") and ".." not in path.split("/") and os.path.isfile(path)
        text = open(path, encoding="utf-8").read() if ok else None
        cache[path] = None if text is None else " ".join(re.sub(r"([\"'])\s*\n\s*\1", "", text).split())
    return cache[path]


def quote_errors():
    """Text the site quotes from the plugin carries its source: an element with data-quote="plugin/<file>" in site/**/*.html,
    or a string literal right after /*quote:plugin/<file>*/ in site/**/*.js, must occur in that file."""
    errs, cache = [], {}

    def check(page, path, text, fill):
        text = " ".join(text.split())
        fills = sorted({f.strip() for f in fill.split(",") if f.strip()}, key=len, reverse=True)
        if not path.startswith("plugin/") or ".." in path.split("/"):
            errs.append("site: %s: data-quote must name a file under plugin/, not %s" % (page, path))
        elif quote_source(path, cache) is None:
            errs.append("site: %s: data-quote names %s, which does not exist" % (page, path))
        elif not text:
            errs.append("site: %s: an element quoting %s is empty" % (page, path))
        else:
            # A declared fill value in the quote may stand for a placeholder of the plugin's message.
            parts = re.split("|".join(re.escape(f) for f in fills), text) if fills else [text]
            if not re.search(PLACEHOLDER.join(re.escape(p) for p in parts), quote_source(path, cache)):
                errs.append("site: %s: the text quoted from %s is not in it: \"%s\"; copy the plugin's current wording"
                            % (page, path, text))

    def check_js(page, text, first_line):
        for marker in JS_MARKER.finditer(text):
            at = first_line + text.count("\n", 0, marker.start())
            quote = JS_QUOTE.match(text, marker.start())
            if not quote:
                errs.append("site: %s:%d: a /*quote: marker is not followed by a single-quoted string, so nothing is "
                            "checked" % (page, at))
                continue
            path, fill, literal = quote.groups(default="")
            check(page, path, re.sub(r"\\(.)", r"\1", literal), fill)
            if JS_CONCAT.match(text, quote.end()):
                errs.append("site: %s:%d: a quoted string is concatenated with +, so only its first part is checked; "
                            "write it as one literal" % (page, at))

    for page in sorted(glob.glob("site/**/*.html", recursive=True)):
        text = open(page, encoding="utf-8").read()
        read = set()
        for element in HTML_QUOTE.finditer(text):
            read.add(element.start())
            _, attrs, inner = element.groups()
            fill = re.search(r'\bdata-quote-fill="([^"]*)"', attrs)
            check(page, re.search(r'\bdata-quote="([^"]*)"', attrs).group(1), text_of(inner),
                  html.unescape(fill.group(1)) if fill else "")
        for tag in HTML_MARKER.finditer(text):
            if tag.start() not in read:
                errs.append("site: %s:%d: a data-quote attribute is not read, so nothing is checked; write "
                            "data-quote=\"plugin/<file>\" on an element with a closing tag"
                            % (page, text.count("\n", 0, tag.start()) + 1))
        for script in SCRIPT.finditer(text):
            check_js(page, script.group(1), text.count("\n", 0, script.start(1)) + 1)
    for page in sorted(glob.glob("site/**/*.js", recursive=True)):
        check_js(page, open(page, encoding="utf-8").read(), 1)
    return errs


def og_errors():
    """The home Open Graph card's headline (scripts/og/render.py CARDS) is the <h1> text of site/index.html."""
    card_src, page = "scripts/og/render.py", "site/index.html"
    if not (os.path.isfile(card_src) and os.path.isfile(page)):
        return []
    m = re.search(r"<h1>(.*?)</h1>", open(page, encoding="utf-8").read(), re.S)
    cards = re.search(r'"home":\s*\(\s*"[^"]*",\s*"((?:[^"\\]|\\.)*)"', open(card_src, encoding="utf-8").read())
    if not m or not cards:
        return ["site: %s: cannot read the home card headline or the <h1> of %s" % (card_src, page)]
    h1, title = text_of(m.group(1)), cards.group(1).replace('\\"', '"')
    if h1 != title:
        return ['site: %s: the home card headline "%s" is not the <h1> of %s "%s"' % (card_src, title, page, h1)]
    return []


def git(*args):
    return subprocess.run(["git", *args], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=False).stdout


def hash_only_pages(base):
    """Summary pages whose diff against BASE (working tree included) changes only dos-source lines."""
    changed, page, header = {}, None, True
    for line in git("diff", "-U0", base, "--", *SUMMARY_PAGES).decode("utf-8", "replace").split("\n"):
        if line.startswith("diff --git "):
            page, header = line.split(" b/", 1)[-1], True
            changed[page] = False
        elif line.startswith("@@"):
            header = False
        elif page and not header and line[:1] in "+-" and line and 'name="dos-source"' not in line:
            changed[page] = True
    return sorted(p for p, other in changed.items() if not other)


def since(src, want):
    for commit in git("log", "--format=%H", "-n", "200", "--", src).decode().split():
        show = subprocess.run(["git", "show", "%s:%s" % (commit, src)], stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, check=False)
        if show.returncode == 0 and digest(show.stdout) == want:
            return commit
    return None


def main(argv):
    root, argv = (argv[0], argv[1:]) if argv and argv[0] != "since" else (".", argv)
    try:
        os.chdir(root)
    except OSError as e:
        print("check-site: %s" % e, file=sys.stderr)
        return 2
    if argv[:1] == ["since"]:
        if len(argv) != 3:
            print("usage: check-site.py [ROOT] since SOURCE HASH", file=sys.stderr)
            return 2
        commit = since(argv[1], argv[2])
        if commit:
            print(commit)
        return 0
    errs = []
    for src in sorted(glob.glob("plugin/skills/*/SKILL.md")):
        page = "site/skills/%s.html" % os.path.basename(os.path.dirname(src))
        if os.path.isfile(page):
            errs += skill_errors(src, page)
    errs += rules_errors()
    errs += agent_errors()
    errs += size_errors()
    errs += quote_errors()
    errs += og_errors()
    if argv:
        for page in hash_only_pages(argv[0]):
            print("warning: site: %s: only its dos-source hash changed since %s; carry the source change into its "
                  "text, or confirm the change does not touch what the page says" % (page, argv[0][:12]),
                  file=sys.stderr)
        for page, files in support_pages(argv[0]):
            print("warning: site: %s: %s changed since %s, the page did not; carry the change into its text, or "
                  "confirm the change does not touch what the page says" % (page, ", ".join(files), argv[0][:12]),
                  file=sys.stderr)
    for e in errs:
        print(e, file=sys.stderr)
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
