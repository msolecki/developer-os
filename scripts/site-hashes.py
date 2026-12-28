#!/usr/bin/env python3
"""Rewrite dos-source hashes under site/ to their sources' current hashes.

Run from anywhere: it works on the repository it lives in, never the current directory's, so a run from another
checkout or worktree cannot rewrite that tree; `--root DIR` (first) names another tree, as the tests do.
docs/development.md "The site" defines the hash.

site-hashes.py              refreshes the pages under site/docs/ only; the Site stage still fails each of them
                            until its words match its source. A stale skill, agent or output-style page (a summary,
                            not a copy) is listed as skipped: carry its source's change into it, then name it.
site-hashes.py PAGE|SOURCE  refreshes every dos-source hash on a page named, and a named source's hash on the pages
                            that name it (site/agents.html names every agent: naming one agent leaves the others stale).
site-hashes.py --rules PAGE...  records in scripts/site-rules.txt, for each skill page named, the hash of its skill's
                            ## Never and ## Stop point sections, and nothing else: it says the page was checked
                            against them, so no other run does it.
"""
import pathlib
import re
import subprocess
import sys

from _common import RULES_FILE, read_rules, rules_digest
from _common import source_digest as digest

META = re.compile(r'(<meta name="dos-source" content="([^"@]+)@)([^"]*)(">)')
RULES_HEADER = ("# <skill page> <hash of its skill's ## Never and ## Stop point>; "
                "scripts/site-hashes.py --rules <page> writes it.\n")


def refresh_rules(sources, names, record):
    """With RECORD, write the hash of the skill's ## Never and ## Stop point sections for each skill page named (or
    whose source is named). Without it, only list the stale ones, of those pages or of all when none is named."""
    stored = read_rules()
    wanted = {}
    for page in sources:
        src = pathlib.Path("plugin/skills", pathlib.Path(page).stem, "SKILL.md")
        if page.startswith("site/skills/") and src.is_file() and rules_digest(src):
            wanted[page] = (src.as_posix(), rules_digest(src))
    new = {p: stored[p] for p in stored if p in wanted}
    for page, (src, want) in sorted(wanted.items()):
        if stored.get(page) == want:
            continue
        named = page in names or bool(sources[page] & set(names))
        if record and named:
            new[page] = want
            print(f"updated {RULES_FILE} for {page}")
        elif named or not names:
            print(f"skipped {page}: {src}'s ## Never or ## Stop point changed; carry it into the page, then run "
                  f"python3 scripts/site-hashes.py --rules {page}")
    if record and new != stored:
        path = pathlib.Path(RULES_FILE)
        path.parent.mkdir(exist_ok=True)
        path.write_text(RULES_HEADER + "".join(f"{p} {h}\n" for p, h in sorted(new.items())), encoding="utf-8")


def check_source(src):
    """Raise ValueError unless SRC resolves inside the working directory (the repository root) and git tracks it."""
    root = pathlib.Path.cwd().resolve()
    try:
        pathlib.Path(src).resolve().relative_to(root)
    except ValueError:
        raise ValueError("dos-source %s is outside the repository" % src) from None
    tracked = subprocess.run(["git", "ls-files", "--error-unmatch", "--", src],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    if tracked.returncode != 0:
        raise ValueError("dos-source %s is not tracked by git" % src)


def refresher(only=None):
    """A META substitution that refreshes every source's hash, or only those in ONLY."""
    def refresh(match):
        src = match.group(2)
        if not pathlib.Path(src).is_file() or (only is not None and src not in only):
            return match.group(0)
        check_source(src)
        return match.group(1) + digest(src) + match.group(4)
    return refresh


def main(names):
    record = names[:1] == ["--rules"]
    if record:
        names = names[1:]
        if not names:
            print("usage: site-hashes.py --rules PAGE...", file=sys.stderr)
            return 2
    pages = sorted(pathlib.Path("site").rglob("*.html"))
    sources = {p.as_posix(): {m.group(2) for m in META.finditer(p.read_text(encoding="utf-8"))} for p in pages}
    unknown = [n for n in names if n not in sources and not any(n in s for s in sources.values())]
    if unknown:
        print("site-hashes: %s names no page under site/ and no dos-source" % ", ".join(unknown), file=sys.stderr)
        return 1
    if record:
        refresh_rules(sources, names, record)
        return 0
    changes, refused = [], False
    for page in pages:
        key = page.as_posix()
        only = None if not names or key in names else sources[key] & set(names)
        chosen = (only is None or bool(only)) if names else key.startswith("site/docs/")
        old = page.read_text(encoding="utf-8")
        try:
            new = META.sub(refresher(only), old)
        except ValueError as e:
            print("site-hashes: %s: %s" % (key, e), file=sys.stderr)
            refused = True
            continue
        if new != old:
            changes.append((page, new, chosen))
    if refused:  # no page is written when any page is refused, so a refusal leaves the tree as it was
        return 1
    for page, new, chosen in changes:
        if chosen:
            page.write_text(new, encoding="utf-8")
            print(f"updated {page}")
        elif not names:
            print(f"skipped {page}: its source changed; carry the change into the page, then run "
                  f"python3 scripts/site-hashes.py {page}")
    refresh_rules(sources, names, record)
    return 0


if __name__ == "__main__":
    import os
    args = sys.argv[1:]
    root = pathlib.Path(__file__).resolve().parent.parent
    if args[:1] == ["--root"] and len(args) > 1:
        root, args = pathlib.Path(args[1]), args[2:]
    os.chdir(root)
    sys.exit(main(args))
