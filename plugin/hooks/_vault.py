"""Vault reading shared by brain-index.py and patterns.py: the project slug, note frontmatter and the note scan.

Standard library only, reads the vault and never writes it (D2, D3). See docs/reference/hooks.md.
"""
import datetime
import os
import re
import time

import _devos

HEAD, MAX_FILES = 4096, 5000
SCAN_SECONDS = 2.0  # a vault on a cloud or network mount stops the scan here, inside the hook's 10 s timeout
SF_DATALESS = 0x40000000  # macOS st_flags bit of a file whose content is still in the cloud
SKIP_DIRS = {"_archive", "templates", "_views", "_reports"}
DROP = {"superseded", "archived", "rejected"}
INBOX_DAYS = 30
CTRL = re.compile(r"[\x00-\x1f\x7f]")
SLUG = re.compile(r"[a-z0-9-]{1,64}")
WORD = re.compile(r"[a-z0-9]+")
GENERIC = {"src", "lib", "libs", "app", "apps", "package", "packages", "test", "tests", "spec", "specs", "index",
           "doc", "docs", "readme", "changelog", "feat", "fix", "chore", "refactor", "the", "and", "for", "with",
           "from", "into", "mdx", "tsx", "jsx", "mjs", "cjs", "json", "yml", "yaml", "css", "scss", "html", "lock",
           "config", "component", "components", "util", "utils", "type", "types", "main", "master", "development",
           "dev", "new", "old", "update", "add", "use", "script", "scripts", "file", "files"}
# A `refs:` entry is "<slug>:<repository-relative path>"; the path must stay inside the repository.
REF = re.compile(r"([a-z0-9-]{1,64}):((?!-)(?!/)(?!.*(?:^|/)\.\.(?:/|$))[^'\"$`\\\n]{1,512})")


def project_slug(dirs):
    """_Context.md is git-ignored, so a linked worktree without one reads the main checkout's."""
    if not dirs:
        return None
    top, _, common = dirs
    path = os.path.join(top, "_Context.md")
    main = None if os.path.lexists(path) else _devos.main_checkout(top, common)
    if main:
        path = os.path.join(main, "_Context.md")
    try:
        text = _devos.read_regular(path, 65536, links=False)
    except OSError:
        return None
    m = re.search(r"^[ \t>*_-]*Vault project slug:[*_]*[ \t]*(.*)$", text, re.M)
    # The template line goes on after the slug: **Vault project slug:** `my-app` (the `project:` value ...)
    words = m.group(1).split() if m else []
    slug = words[0].strip("`*_\"'") if words else ""
    return slug if SLUG.fullmatch(slug) else None


def terms(text):
    """Lower-case words of a path, branch or summary; camelCase split, short and generic words dropped, plural cut."""
    out = set()
    for w in WORD.findall(re.sub(r"([a-z0-9])([A-Z])", r"\1 \2", text).lower()):
        if len(w) >= 3 and w not in GENERIC and not w.isdigit():
            out.add(w[:-1] if len(w) > 4 and w.endswith("s") else w)
    return out


def unquote(v):
    v = v.strip()
    if len(v) >= 2 and v[0] == v[-1] and v[0] in "\"'":
        v = v[1:-1]
    return v.strip()


def frontmatter(text):
    m = re.match(r"---[ \t]*\r?\n(.*?)^---[ \t]*\r?$", text, re.M | re.S)
    if not m:
        return None
    meta, listing = {}, None
    for line in m.group(1).splitlines():
        kv = re.match(r"([A-Za-z_]+):[ \t]*(.*)$", line)
        item = re.match(r"[ \t]*-[ \t]+(.*)$", line)
        if kv:
            listing = None
            if kv.group(1) not in meta:
                meta[kv.group(1)] = kv.group(2)
                # A block list (`project:` then `- slug` lines) is kept in the inline `[a, b]` form.
                listing = kv.group(1) if not kv.group(2).strip() else None
        elif item and listing:
            items = meta[listing].strip()[1:-1] if meta[listing].strip() else ""
            meta[listing] = "[%s]" % ", ".join(p for p in (items, item.group(1)) if p)
    return meta


def projects(value):
    v = value.strip()
    if v.startswith("[") and v.endswith("]"):
        return {unquote(p) for p in v[1:-1].split(",")}
    return {unquote(v)}


def tagset(value):
    v = (value or "").strip()
    if v.startswith("[") and v.endswith("]"):
        v = v[1:-1]
    return {unquote(t).lstrip("#").lower() for t in v.split(",") if unquote(t)}


def refset(value, slug):
    """The repository paths of a note's `refs:` that name SLUG; an entry outside the pattern is skipped."""
    v = (value or "").strip()
    if v.startswith("[") and v.endswith("]"):
        v = v[1:-1]
    out = set()
    for r in v.split(","):
        m = REF.fullmatch(unquote(r))
        if m and m.group(1) == slug:
            out.add(m.group(2))
    return out


def day(text):
    try:
        return datetime.date.fromisoformat(unquote(text or "")[:10])
    except ValueError:
        return None


def expired(meta, today):
    end = day(meta.get("expires"))
    if end:
        return today > end
    start = day(meta.get("created"))
    return bool(start) and (today - start).days > INBOX_DAYS


def note(path, rel, is_hub, slug, today, tags=()):
    """(is_hub, updated, path, status, summary, origin, verified, cross, (strong, weak) words, refs) when listed;
    frontmatter must close within HEAD bytes. An unreviewed note's words come from its path only, and it has no refs."""
    try:
        if getattr(os.lstat(path), "st_flags", 0) & SF_DATALESS:
            return None  # a cloud placeholder (iCloud, Dropbox, OneDrive on macOS): opening it starts a download
        meta = frontmatter(_devos.read_regular(path, HEAD, links=False))
    except OSError:
        return None
    if meta is None:
        return None
    status = unquote(meta.get("status", "")).lower()
    if status in DROP:
        return None
    cross = not is_hub and slug not in projects(meta.get("project", ""))
    origin = unquote(meta.get("origin", "")).lower()
    if cross and not (tags and status == "active" and origin != "external" and not rel.startswith("_inbox/")
                      and tagset(meta.get("tags")) & set(tags)):
        return None
    if status == "inbox" and expired(meta, today):
        return None
    summary = unquote(meta.get("summary", "")) or unquote(meta.get("title", ""))
    when = day(meta.get("updated")) or day(meta.get("created")) or datetime.date.min
    verified, changed = day(meta.get("verified")), day(meta.get("updated"))
    stale = verified.isoformat() if verified and changed and changed > verified else ""
    strong, weak, refs = terms(os.path.splitext(os.path.basename(rel))[0]), set(), set()
    if status != "inbox" and origin != "external":
        strong |= {w for t in tagset(meta.get("tags")) for w in terms(t)}
        weak = terms(summary) - strong
        refs = refset(meta.get("refs"), slug)
    return (is_hub, when, rel, status, summary, origin, stale, cross, (strong, weak), refs)


def notes(vault, slug, tags=()):
    """(listed notes, whether the scan stopped early); the hub is read first, so no cut drops it."""
    hub = "PROJECTS/%s.md" % slug
    today = datetime.date.today()
    found, seen = [], 0
    end = time.monotonic() + SCAN_SECONDS
    if not os.path.islink(os.path.join(vault, "PROJECTS")):
        n = note(os.path.join(vault, "PROJECTS", slug + ".md"), hub, True, slug, today)
        if n:
            found.append(n)
    for root, dirs, files in os.walk(vault):
        if time.monotonic() > end:
            return found, True  # listing directories is the slow part on a network or cloud mount
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS and not d.startswith("."))
        for name in sorted(files):
            if not name.lower().endswith(".md"):
                continue
            seen += 1
            if seen > MAX_FILES or time.monotonic() > end:
                return found, True
            path = os.path.join(root, name)
            rel = os.path.relpath(path, vault).replace(os.sep, "/")
            if rel in ("README.md", hub):
                continue
            n = note(path, rel, False, slug, today, tags)
            if n:
                found.append(n)
    return found, False
