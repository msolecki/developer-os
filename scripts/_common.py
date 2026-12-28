#!/usr/bin/env python3
"""Helpers the scripts in this directory share (standard library only, D2's rule kept here too).

- frontmatter(text): the top-level `key: value` pairs of a Markdown file's leading frontmatter, and the body.
- frontmatter_header(text): the raw lines of that frontmatter (CRLF read as LF), or None.
- body_lines(text): the lines after the frontmatter, the frontmatter lines blanked so line numbers stay the file's.
- tool_names(value), tools_field(header): the `tools:` names of an agent, comma, [flow] or block list.
- digest(data), source_digest(path): the `dos-source` hash docs/development.md "The site" defines, the first 12 hex
  digits of SHA-256 with every "last-verified:" line removed, so re-verifying a doc changes nothing.

- rules_digest(path), read_rules(): the second hash of a skill's `## Never` and `## Stop point` sections, and the file
  that keeps the hash each skill page was last checked against (check-site.py compares, site-hashes.py writes).

`python3 scripts/_common.py digest FILE...` prints `<hash> <file>` per file, one line each (scripts/check.sh reads it).
"""
import hashlib
import re
import sys

LAST_VERIFIED = re.compile(rb"(?m)^last-verified: .*\n")


def digest(data):
    """The dos-source hash of bytes: 12 hex digits of SHA-256, "last-verified:" lines dropped."""
    return hashlib.sha256(LAST_VERIFIED.sub(b"", data)).hexdigest()[:12]


def source_digest(path):
    with open(path, "rb") as fh:
        return digest(fh.read())


RULES_FILE = "scripts/site-rules.txt"


def rules_digest(path):
    """The hash of a skill's `## Never` and `## Stop point` sections, or None when it has neither."""
    with open(path, encoding="utf-8") as fh:
        body = frontmatter(fh.read())[1]
    found = [re.search(r"^## %s[ \t]*$.*?(?=^## |\Z)" % name, body, re.M | re.S) for name in ("Never", "Stop point")]
    sections = [m.group(0).rstrip() for m in found if m]
    return digest("\n".join(sections).encode("utf-8")) if sections else None


def read_rules():
    """{page: hash} of RULES_FILE, `<page> <hash>` lines and `#` comments; empty without the file."""
    try:
        with open(RULES_FILE, encoding="utf-8") as fh:
            pairs = [line.split() for line in fh if line.strip() and not line.startswith("#")]
    except FileNotFoundError:
        return {}
    return {p[0]: p[1] for p in pairs if len(p) == 2}


def frontmatter_header(text):
    """The lines between the opening and the closing `---`, or None without a closed frontmatter.

    A CRLF file reads as an LF one: the trailing `\\r` of each line is dropped here, once, for every caller."""
    lines = [line.rstrip("\r") for line in text.split("\n")]
    if lines[0] != "---" or "---" not in lines[1:]:
        return None
    return lines[1:lines.index("---", 1)]


def body_lines(text):
    """The lines after the frontmatter, numbered from the file's first line: frontmatter lines become empty."""
    header = frontmatter_header(text)
    lines = text.split("\n")
    if header is None:
        return lines
    return [""] * (len(header) + 2) + lines[len(header) + 2:]


def frontmatter(text, fold=True):
    """(fields, body): top-level `key: value` lines of the leading frontmatter, quotes removed.

    With fold, a block scalar marker (`>`, `|`) gives an empty value and the indented lines under a key are appended
    to it; without, a marker stays as written and indented lines are skipped, so a caller can tell a one-line value."""
    header = frontmatter_header(text)
    if header is None:
        return {}, text
    fields, key = {}, None
    for line in header:
        m = re.match(r"([A-Za-z][\w-]*):\s*(.*)$", line)
        if m:
            key, value = m.group(1), m.group(2).strip()
            if fold and value in (">", "|", ">-", "|-"):
                value = ""
            elif len(value) > 1 and value[0] == value[-1] == "'":
                value = value[1:-1].replace("''", "'")
            elif len(value) > 1 and value[0] == value[-1] == '"':
                value = value[1:-1].replace('\\"', '"')
            fields[key] = value
        elif fold and key and line.startswith((" ", "\t")):
            fields[key] = (fields[key] + " " + line.strip()).strip()
    return fields, "\n".join(text.split("\n")[len(header) + 2:])


def tool_names(value):
    """The tool names of a `tools:` value (comma list, optionally in brackets), `Bash(git log:*)` as `Bash`."""
    return {t.strip().strip("'\"").split("(")[0].strip() for t in value.strip().strip("[]").split(",")} - {""}


def tools_field(header):
    """The names of the `tools:` field in frontmatter lines (comma, [flow] or block list), None without the field."""
    for i, line in enumerate(header or []):
        if line.startswith("tools:"):
            value = line[len("tools:"):]
            for more in header[i + 1:]:
                if not more.lstrip().startswith("- "):
                    break
                value += "," + more.lstrip()[2:]
            return tool_names(value)
    return None


def main(argv):
    if argv[:1] != ["digest"] or len(argv) < 2:
        print("usage: _common.py digest FILE...", file=sys.stderr)
        return 2
    try:
        for path in argv[1:]:
            print("%s %s" % (source_digest(path), path))
    except OSError as e:
        print("_common: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
