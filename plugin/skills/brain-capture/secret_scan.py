#!/usr/bin/env python3
"""Scans stdin with guard_core.py's SECRET, read as text (D2: no dynamic import); exit 0 clean, 1 hit, 2 failed."""
import os
import re
import sys

DEFINITION = re.compile(r'^SECRET = (?:re\.compile|lazy_regex)\(((?:\s*r"(?:[^"\\\n]|\\.)*")+)\s*(?:,\s*(re\.[A-Z]+(?:\s*\|\s*re\.[A-Z]+)*)\s*,?\s*)?\)',
                        re.M)


def pattern():
    here = os.path.dirname(os.path.realpath(__file__))
    with open(os.path.join(here, "..", "..", "hooks", "guard_core.py"), encoding="utf-8") as f:
        m = DEFINITION.search(f.read())
    if not m:
        raise ValueError("SECRET definition not found")
    # A raw literal's value is its text between the quotes, as written.
    source = "".join(re.findall(r'r"((?:[^"\\\n]|\\.)*)"', m.group(1)))
    flags = 0
    for name in re.findall(r"re\.([A-Z]+)", m.group(2) or ""):
        flags |= getattr(re, name)
    return re.compile(source, flags)


def main(argv):
    if argv:
        print("usage: secret_scan.py < <file>", file=sys.stderr)
        return 2
    try:
        secret = pattern()
        text = sys.stdin.buffer.read().decode("utf-8", "replace")
    except Exception as e:
        print("scan failed: %s" % e.__class__.__name__, file=sys.stderr)
        return 2
    # The whole text, as the hook scans a Write's content, so a match that spans a newline is found too.
    hits = 0
    for m in secret.finditer(text):
        hits += 1
        print("line %d: %s..." % (text.count("\n", 0, m.start()) + 1, m.group(0)[:4]))
    if hits:
        return 1
    print("no match")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
