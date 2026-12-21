#!/usr/bin/env python3
"""Site structure: skill and agent pages carry what their source states as a list, so a fresh dos-source hash on a
page that lacks the change still fails. Pages under site/docs/ are compared word for word by the Site stage instead.

Run from the repository root.

check-site.py [BASE] fails on the rules docs/development.md lists under the Site stage, exit 1; it also fails when a
size in docs/reference/rules.md, docs/CURRENT-STATE.md or docs/architecture/overview.md differs from the file. With BASE it also
warns, without changing the exit status, for each skill, agent or output-style page whose diff against BASE changes
only dos-source lines: a refreshed hash with no text change is the likely mistake.

check-site.py since SOURCE HASH prints the last of SOURCE's 200 latest commits whose content has that dos-source
hash, nothing when none has, so the Site stage can show the source diff since the page was written.
"""
import glob
import hashlib
import html
import os
import re
import subprocess
import sys

SECTION = r"^## %s[ \t]*$(.*?)(?=^## |\Z)"
SUMMARY_PAGES = ["site/skills", "site/agents.html", "site/output-styles.html"]


def digest(data):
    """The dos-source hash: the first 12 hex digits of SHA-256 with any "last-verified:" line removed."""
    return hashlib.sha256(re.sub(rb"(?m)^last-verified: .*\n", b"", data)).hexdigest()[:12]


def frontmatter(text):
    """(fields, body): top-level `key: value` lines of the leading frontmatter, plus block lists and folded text."""
    lines = text.split("\n")
    if lines[0] != "---" or "---" not in lines[1:]:
        return {}, text
    end = lines.index("---", 1)
    fields, key = {}, None
    for line in lines[1:end]:
        m = re.match(r"([A-Za-z][\w-]*):\s*(.*)$", line)
        if m:
            key, value = m.group(1), m.group(2).strip()
            if value in (">", "|", ">-", "|-"):
                value = ""
            elif len(value) > 1 and value[0] == value[-1] and value[0] in "'\"":
                value = value[1:-1].replace("''", "'") if value[0] == "'" else value[1:-1]
            fields[key] = value
        elif key and line.startswith((" ", "\t")):
            fields[key] = (fields[key] + " " + line.strip()).strip()
    return fields, "\n".join(lines[end + 1:])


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


def tool_names(value):
    items = value.strip().strip("[]").split(",")
    return {t.strip().strip("'\"").split("(")[0].strip() for t in items} - {""}


def agent_tools(src):
    """The `tools:` names (comma, [flow] or block list), or None when the agent has no tools: line."""
    lines = open(src, encoding="utf-8").read().split("\n")
    end = lines.index("---", 1) if lines and lines[0] == "---" and "---" in lines[1:] else 0
    for i, line in enumerate(lines[1:end], 1):
        if line.startswith("tools:"):
            value = line[len("tools:"):]
            for more in lines[i + 1:end]:
                if not more.lstrip().startswith("- "):
                    break
                value += "," + more.lstrip()[2:]
            return tool_names(value)
    return None


def agent_errors(page="site/agents.html"):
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
        if not found or not m:
            continue
        want = (kb(min(found)), kb(max(found)))
        if m.groups() != want:
            errs.append("docs: docs/architecture/overview.md: the %s row says %s–%s KB, %s hold %s–%s KB"
                        % (label, m.group(1), m.group(2), pattern, want[0], want[1]))
    return errs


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
    if argv[:1] == ["since"]:
        if len(argv) != 3:
            print("usage: check-site.py since SOURCE HASH", file=sys.stderr)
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
    errs += agent_errors()
    errs += size_errors()
    if argv:
        for page in hash_only_pages(argv[0]):
            print("warning: site: %s: only its dos-source hash changed since %s; carry the source change into its "
                  "text, or confirm the change does not touch what the page says" % (page, argv[0][:12]),
                  file=sys.stderr)
    for e in errs:
        print(e, file=sys.stderr)
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
