#!/usr/bin/env python3
"""Rewrite dos-source hashes under site/ to their sources' current hashes.

Run from anywhere: it works on the repository it lives in, never the current directory's, so a run from another
checkout or worktree cannot rewrite that tree; `--root DIR` (first) names another tree, as the tests do.
docs/development.md "The site" defines the hash.

site-hashes.py              refreshes the pages under site/docs/ only; the Site stage still fails each of them
                            until its words match its source. A stale skill, agent or output-style page (a summary,
                            not a copy) is listed as skipped: carry its source's change into it, then name it.
site-hashes.py PAGE|SOURCE  refreshes every hash on a page named, and a named source's hash on the pages that name
                            it (site/agents.html names every agent: naming one agent leaves the others stale).
"""
import hashlib
import pathlib
import re
import sys

META = re.compile(r'(<meta name="dos-source" content="([^"@]+)@)([^"]*)(">)')


def digest(src):
    text = re.sub(rb"(?m)^last-verified: .*\n", b"", pathlib.Path(src).read_bytes())
    return hashlib.sha256(text).hexdigest()[:12]


def refresher(only=None):
    """A META substitution that refreshes every source's hash, or only those in ONLY."""
    def refresh(match):
        src = match.group(2)
        if not pathlib.Path(src).is_file() or (only is not None and src not in only):
            return match.group(0)
        return match.group(1) + digest(src) + match.group(4)
    return refresh


def main(names):
    pages = sorted(pathlib.Path("site").rglob("*.html"))
    sources = {p.as_posix(): {m.group(2) for m in META.finditer(p.read_text(encoding="utf-8"))} for p in pages}
    unknown = [n for n in names if n not in sources and not any(n in s for s in sources.values())]
    if unknown:
        print("site-hashes: %s names no page under site/ and no dos-source" % ", ".join(unknown), file=sys.stderr)
        return 1
    for page in pages:
        key = page.as_posix()
        only = None if not names or key in names else sources[key] & set(names)
        chosen = (only is None or bool(only)) if names else key.startswith("site/docs/")
        old = page.read_text(encoding="utf-8")
        new = META.sub(refresher(only), old)
        if new == old:
            continue
        if chosen:
            page.write_text(new, encoding="utf-8")
            print(f"updated {page}")
        elif not names:
            print(f"skipped {page}: its source changed; carry the change into the page, then run "
                  f"python3 scripts/site-hashes.py {page}")
    return 0


if __name__ == "__main__":
    import os
    args = sys.argv[1:]
    root = pathlib.Path(__file__).resolve().parent.parent
    if args[:1] == ["--root"] and len(args) > 1:
        root, args = pathlib.Path(args[1]), args[2:]
    os.chdir(root)
    sys.exit(main(args))
