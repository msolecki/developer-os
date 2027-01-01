"""Note frontmatter and inbox expiry: the one copy brain-index, notices, brain-search and brain-garden share.

Standard library only, no import of another hook module, so a skill script can import it after putting
the hooks directory on `sys.path` (`../../hooks` from its own path, as brain-garden's garden.py does). See docs/reference/hooks.md.
"""
import datetime
import re

RETENTION_DAYS = 30  # an unreviewed (`status: inbox`) note expires this long after `created`, unless it sets `expires:`
HEAD = 65536  # how much of a note notices and expired.py read for its frontmatter; brain-index keeps its own, shorter
# Group 2 is non-empty when text is glued to the day (`2026-01-01x`, `2026-01-011`).
DATE = re.compile(r"([0-9]{4}-[0-9]{2}-[0-9]{2})((?![ \tT]|$).)?")
# A `refs:` entry is "<slug>:<repository-relative path>"; the path must stay inside the repository: no `..` segment.
REF = re.compile(r"([a-z0-9-]{1,64}):((?![-/])(?!(?:[^\n]*/)?\.\.(?:/|\Z))[^'\"$`\\\n]{1,512})")
# A quoted string (group 1, kept) or a YAML comment: a `#` at the start or after a blank, to the end.
COMMENT = re.compile(r"""("[^"]*"|'[^']*')|(?:^|[ \t])#.*""")


def unquote(v):
    v = v.strip()
    if len(v) >= 2 and v[0] == v[-1] and v[0] in "\"'":
        v = v[1:-1]
    return v.strip()


def uncommented(value):
    """A frontmatter value without its ` # ...` comment; a `#` inside quotes is text."""
    return COMMENT.sub(lambda m: m.group(1) or "", (value or "").strip()).strip()


def scalar(value):
    """The one reading of `status:`, `origin:` and `project:`: no comment, no quotes, a list of one item is that item."""
    v = uncommented(value)
    if v.startswith("[") and v.endswith("]") and "," not in v:
        v = v[1:-1]
    return unquote(v)


def external(meta):
    """Any `origin:` that says something: an unknown one is trusted no more than `external`."""
    return scalar(meta.get("origin")).lower() not in ("", "null", "~")


def ref_entries(value):
    """The entries of a `refs:` value, unquoted; REF says which of them are valid."""
    v = (value or "").strip()
    if v.startswith("[") and v.endswith("]"):
        v = v[1:-1]
    return [e for e in (unquote(r) for r in v.split(",")) if e]


def parse_day(text):
    """The date a frontmatter value starts with, or None. Quotes, a time (`2026-01-01T09:00`, `2026-01-01 09:00`) and a
    trailing ` # comment` may follow the day; anything glued to it (`2026-01-01x`) makes the value no date."""
    m = DATE.match(unquote(text or ""))
    if not m or m.group(2):
        return None  # the regex first: fromisoformat reads other shapes too
    try:
        return datetime.date.fromisoformat(m.group(1))
    except ValueError:
        return None  # 2026-13-45 is not a date


def valid_date(text):
    """True for a real YYYY-MM-DD date: the regex alone passes 2026-13-45."""
    return parse_day(text) is not None


def frontmatter(text):
    """{key: first raw value} of the leading `---` block, or None when it is missing or not closed.
    A block list (`key:` then `- item` lines) is kept in the inline `[a, b]` form, its items without comments.
    A quoted key, a blank before the colon and a value on the next, indented line read like the plain form."""
    m = re.match(r"---[ \t]*\r?\n(.*?)^---[ \t]*\r?$", text, re.M | re.S)
    if not m:
        return None
    meta, listing = {}, None
    for line in m.group(1).splitlines():
        kv = re.match(r"""(?:([A-Za-z_][\w-]*)|"([A-Za-z_][\w-]*)"|'([A-Za-z_][\w-]*)')[ \t]*:[ \t]*(.*)$""", line)
        item = re.match(r"[ \t]*-[ \t]+(.*)$", line)
        if kv:
            listing = None
            key, value = kv.group(1) or kv.group(2) or kv.group(3), kv.group(4)
            if key not in meta:
                opens = not uncommented(value)  # a comment alone leaves the key open for a block list or the next line
                meta[key] = "" if opens else value
                listing = key if opens else None
        elif item and listing:
            items = meta[listing][1:-1]
            meta[listing] = "[%s]" % ", ".join(p for p in (items, uncommented(item.group(1))) if p)
        elif line.strip() and not line.lstrip().startswith("#"):
            if listing and not meta[listing] and line[0] in " \t":
                meta[listing] = line.strip()
            listing = None  # any other text ends the block list
    return meta


def unreviewed(meta):
    """Only such a note expires (D4); the status is read in any case."""
    return scalar(meta.get("status")).lower() == "inbox"


def expires_on(meta):
    """The last day an unreviewed note is live: its valid `expires:`, else `created` + RETENTION_DAYS, else None.
    An `expires:` that is no real date (`never`, `2026-13-45`) falls back to `created`."""
    end = parse_day(meta.get("expires"))
    if end:
        return end
    start = parse_day(meta.get("created"))
    return start + datetime.timedelta(days=RETENTION_DAYS) if start else None
