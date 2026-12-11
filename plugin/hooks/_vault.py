"""Vault reading shared by brain-index.py, patterns.py and brain-nudge.py: the project slug, note frontmatter, the
note scan and the once-per-session brain-search reminder.

Standard library only, reads the vault and never writes it (D2, D3). See docs/reference/hooks.md.
"""
import datetime
import json
import os
import re
import time

import _devos
from _notes import expires_on, frontmatter, parse_day, unquote

HEAD, MAX_FILES = 4096, 5000
SCAN_SECONDS = 2.0  # a vault on a cloud or network mount stops the scan here, inside the hook's 10 s timeout
SF_DATALESS = 0x40000000  # macOS st_flags bit of a file whose content is still in the cloud
SKIP_DIRS = {"_archive", "templates", "_views", "_reports"}
DROP = {"superseded", "archived", "rejected"}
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


def expired(meta, today):
    end = expires_on(meta)
    return bool(end) and today > end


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
    if cross and not (tags and status == "active" and origin != "external"
                      and tagset(meta.get("tags")) & set(tags)):
        return None
    if status == "inbox" and expired(meta, today):
        return None
    summary = unquote(meta.get("summary", "")) or unquote(meta.get("title", ""))
    when = parse_day(meta.get("updated")) or parse_day(meta.get("created")) or datetime.date.min
    verified, changed = parse_day(meta.get("verified")), parse_day(meta.get("updated"))
    stale = verified.isoformat() if verified and changed and changed > verified else ""
    strong, weak, refs = terms(os.path.splitext(os.path.basename(rel))[0]), set(), set()
    if status != "inbox" and origin != "external":
        strong |= {w for t in tagset(meta.get("tags")) for w in terms(t)}
        weak = terms(summary) - strong
        refs = refset(meta.get("refs"), slug)
    return (is_hub, when, rel, status, summary, origin, stale, cross, (strong, weak), refs)


TYPED_SEARCH = re.compile(r"<command-name>/(?:[A-Za-z0-9_-]+:)?brain-search</command-name>")
SEARCH_SECONDS = 4.0  # a huge transcript on a slow mount stops here, inside the hook's 10 s timeout


def is_search(name):
    return isinstance(name, str) and (name == "brain-search" or name.endswith(":brain-search"))


def search_line(line):
    """A Skill call of brain-search, or a typed /brain-search in the user's own text; a tool result (a file read that
    quotes either form) is neither."""
    try:
        entry = json.loads(line)
        content = entry["message"]["content"]
        kind = entry.get("type")
    except (ValueError, TypeError, KeyError, AttributeError):
        return False
    if kind == "user":
        if isinstance(content, str):
            return bool(TYPED_SEARCH.search(content))
        return isinstance(content, list) and any(
            isinstance(c, dict) and c.get("type") == "text" and isinstance(c.get("text"), str)
            and TYPED_SEARCH.search(c["text"]) for c in content)
    return kind == "assistant" and isinstance(content, list) and any(
        isinstance(c, dict) and c.get("type") == "tool_use" and c.get("name") == "Skill"
        and isinstance(c.get("input"), dict) and is_search(c["input"].get("skill")) for c in content)


def searched(transcript):
    """Whether the session transcript shows a brain-search run; one streaming pass, prefiltered on the bytes. Past
    SEARCH_SECONDS it gives up and counts no search, so the reminder still comes once."""
    end = time.monotonic() + SEARCH_SECONDS
    with open(transcript, "rb") as f:
        for raw in f:
            if b"brain-search" in raw and search_line(raw.decode("utf-8", "replace")):
                return True
            if time.monotonic() > end:
                return False
    return False


def search_nudge(data, why):
    """One reminder per session to run brain-search before a large task (WHY names the trigger), or "" when no vault
    is set, in a subagent, or once the session has searched or been reminded (#215, D30 amended 2026-12-11)."""
    sid, transcript = _devos.field(data, "session_id"), _devos.field(data, "transcript_path")
    if "agent_id" in data or not _devos.valid_sid(sid) or not os.path.isfile(transcript) or not _devos.vault_path():
        return ""
    marker_dir = _devos.data_dir("brain-nudge")
    if not marker_dir:
        return ""
    marker = os.path.join(marker_dir, sid)
    if os.path.lexists(marker):
        return ""
    found = searched(transcript)
    try:
        os.close(os.open(marker, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600))
    except FileExistsError:
        return ""  # a parallel dispatch of the same session wrote it first and gave the reminder
    now = time.time()
    try:
        for entry in os.scandir(marker_dir):
            try:
                if entry.is_file(follow_symlinks=False) and now - entry.stat(follow_symlinks=False).st_mtime >= 8 * 86400:
                    os.remove(entry.path)
            except OSError:
                pass  # a file another session removed or holds; the next run prunes it
    except OSError:
        pass  # the marker is written, so the reminder below must still be given
    if found:
        return ""
    return ("developer-os: %s starts a large task and this session has not run brain-search. Run the "
            "developer-os:brain-search skill on the libraries and areas the task names, read the notes it finds, and "
            "name the ones that bear on the work in the subagents' briefs (`Vault notes that bear on this item:`)."
            % CTRL.sub("", why))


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
