"""Read-only vault check: prints the offending notes, then a `totals:` line; the checks are in SKILL.md step 2."""
import datetime
import os
import re
import subprocess
import sys

sys.dont_write_bytecode = True
# The hooks' shared note module (frontmatter, expiry), found from this script's own path.
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "..", "hooks"))
import _notes as notes_mod  # noqa: E402

USAGE = "usage: garden.py <vault> [<today YYYY-MM-DD>]"
MD = re.compile(r"\.[mM][dD]\Z")
REQUIRED = ("type", "status", "created", "updated", "project", "tags", "summary")
valid_date = notes_mod.valid_date
# The file types Obsidian embeds; a link to one of them (`[[diagram.png]]`) names a file, not a note.
ATTACHMENTS = frozenset("png jpg jpeg gif bmp svg webp avif mp3 wav m4a ogg flac 3gp webm mp4 ogv mov mkv pdf canvas base".split())


def strip_md(name):
    return MD.sub("", name)


def listed(vault):
    git = None
    try:   # in a git work tree, skip what git ignores; outside one, or when git lists nothing, walk the folder instead
        p = subprocess.run(["git", "-C", vault, "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                           capture_output=True, timeout=10)
        if p.returncode == 0:
            git = [x.decode("utf-8", "replace") for x in p.stdout.split(b"\0") if x]
    except (OSError, subprocess.SubprocessError):
        pass  # no git, or a hung one: the folder walk below lists the notes instead
    if not git:
        git = []
        for root, dirs, files in os.walk(vault):
            dirs[:] = [d for d in dirs if not d.startswith(".")]
            rel = os.path.relpath(root, vault)
            git.extend(f if rel == "." else os.path.join(rel, f).replace(os.sep, "/") for f in files)
    out = []
    for rel in git:
        parts = rel.split("/")
        if any(x.startswith(".") for x in parts) or parts[0] == "templates" or not MD.search(rel):
            continue
        full = os.path.join(vault, rel)
        if os.path.islink(full) or not os.path.isfile(full):
            continue
        out.append(rel)
    return sorted(out, key=lambda r: r.split("/"))


def garden(vault, today):
    day = datetime.date.fromisoformat(today)
    inbox_cut, stale_cut = (day - datetime.timedelta(days=n) for n in (7, 180))
    out = []
    live, arch, upd, inb, tgt, sup, sbt, sbf, cmp = set(), set(), {}, set(), set(), set(), {}, {}, {}
    links = []      # [src, target, provenance, superseded_by, sources]
    waiting = []    # (src, target)
    notes = []      # (path, key)
    inbox = 0

    def supersede(f, k, sb):    # a superseded note, wherever it sits, must name its replacement
        sup.add(k)
        t = re.sub(r"^\[\[", "", sb, count=1)
        t = strip_md(re.sub(r"[\]|#].*", "", t, count=1).rsplit("/", 1)[-1])
        if t == "":
            out.append(f + ": status: superseded without superseded_by")
        else:
            sbt[k] = t.lower()
            sbf[k] = f

    for rel in listed(vault):
        f = "./" + rel
        k = strip_md(rel.rsplit("/", 1)[-1]).lower()
        if rel.startswith(("_views/", "_reports/")):
            live.add(k)     # link targets only
            continue
        archived_path = rel.startswith("_archive/")
        nl0 = len(links)
        seen = {}
        fm = nfm = 0
        has = set()
        st = ty = cr = up = sm = sb = ex = vf = cp = rf = key = sec = ""
        comp = code = False
        try:
            with open(os.path.join(vault, rel), encoding="utf-8", errors="replace", newline="") as fh:
                text = fh.read()
        except OSError as e:
            out.append(f + ": cannot read (" + e.__class__.__name__ + ")")
            (arch if archived_path else live).add(k)   # the note exists, so a link to it is not broken
            continue
        meta = notes_mod.frontmatter(text)   # the hooks' block: a fence may end in blanks, an unclosed one is none
        lines = text.split("\n")
        if lines[-1] == "":
            lines.pop()     # the text after the last newline is not a line
        for ln, line in enumerate(lines, 1):
            line = line[:-1] if line.endswith("\r") else line
            if ln == 1 and meta is not None and re.match(r"---[ \t]*\Z", line):
                fm = 1
                continue
            if fm == 1 and re.match(r"---[ \t]*\Z", line):
                fm = 2
                continue
            if fm == 1:
                nfm += 1
                m = re.match(r"[A-Za-z_][\w-]*:", line)
                if m:
                    key = m.group(0)[:-1]
                    if key not in has:
                        has.add(key)
                        v = notes_mod.unquote(meta.get(key, ""))
                        if key == "status":
                            st = v.lower()   # the hooks read the status in lower case
                        elif key == "type":
                            ty = v
                        elif key == "created":
                            cr = v
                        elif key == "updated":
                            up = v
                        elif key == "summary":
                            sm = v
                        elif key == "superseded_by":
                            sb = v
                        elif key == "expires":
                            ex = v
                        elif key == "verified":
                            vf = v
                        elif key == "compiled":
                            cp = v
                if key == "refs":
                    v = re.sub(r"^refs:", "", line, count=1)
                    rf += "," + re.sub(r"^[ \t]*-[ \t]*", "", v, count=1)
                if key == "tags" and re.search(r"(^|[^a-z-])compiled([^a-z-]|$)", line):
                    comp = True
            # A fence inside a list item is indented; a backtick later on a ``` line makes it inline code.
            elif re.match(r"[ \t]*(~~~|```+(?!`)[^`]*\Z)", line):
                code = not code
                continue
            elif code:
                continue
            elif line.startswith("## "):
                sec = line
            if archived_path:
                continue
            # Links: [[target]] with alias, heading, and folder stripped; provenance = frontmatter or ## Links of a compiled note
            s = re.sub(r"`[^`]*`", "", line)   # inline code is an example, not a link
            while (i := s.find("[[")) >= 0:
                s = s[i + 2:]
                t = re.split(r"\\?[\]|#]", s, maxsplit=1)[0]   # \| is the alias pipe escaped in a table
                t = strip_md(t.rsplit("/", 1)[-1].strip(" \t"))
                if t == "":
                    continue
                m = s.find("]]")
                if m >= 0 and s[m + 2:m + 23] == " (waiting for review)":
                    waiting.append((f, t))
                p = (fm == 1 and key == "sources") or (comp and re.match(r"## Links[ \t]*\Z", sec) is not None)
                if t.lower() in seen:
                    if not p:
                        seen[t.lower()][2] = False   # one body link makes it reportable
                    continue
                link = [f, t, p, fm == 1 and key == "superseded_by", fm == 1 and key == "sources"]
                seen[t.lower()] = link
                links.append(link)
                tgt.add(t.lower())
        crd, upd_day = notes_mod.parse_day(cr), notes_mod.parse_day(up)   # dates compare as dates, not as raw text
        built = notes_mod.parse_day(cp) or upd_day   # a promotion raises `updated`, so it cannot date the synthesis
        if comp and built and st not in ("superseded", "archived"):   # brain-compile never refreshes a retired one
            cmp[f] = built   # a compiled note is out of date once a source is updated after this day
        if st != "superseded":
            for link in links[nl0:]:
                link[3] = False     # superseded_by elsewhere is a plain link
        if rel == "README.md":
            live.add(k)     # a link source and target, not a note
            continue
        if archived_path:
            arch.add(k)
            if st != "archived":
                out.append(f + ": status: " + st + " in _archive/")
            continue
        if st == "archived":
            arch.add(k)
        else:
            live.add(k)
            upd[k] = upd_day
        if rel.startswith("_inbox/"):
            inbox += 1
            inb.add(k)
        else:
            notes.append((f, k))
        if not nfm:
            out.append(f + ": no frontmatter")
            continue
        out.extend(f + ": missing " + r for r in REQUIRED if r not in has)
        if "summary" in has and sm == "":
            out.append(f + ": empty summary")
        if "type" in has and not re.match(r"(decision|knowledge|reference|project)\Z", ty):
            out.append(f + ": invalid type")
        if "created" in has and not crd:
            out.append(f + ": invalid created: " + cr)
        if "updated" in has and not upd_day:
            out.append(f + ": invalid updated: " + up)
        if "expires" in has and not valid_date(ex):
            out.append(f + ": invalid expires: " + ex)
            ex = ""
        if "verified" in has and not valid_date(vf):
            out.append(f + ": invalid verified: " + vf)
        if "compiled" in has and not notes_mod.parse_day(cp):
            out.append(f + ": invalid compiled: " + cp)
        refs = []
        if "refs" in has:   # shape only: "<slug>:<repo-relative path>"; the files are checked by brain-search
            if "verified" not in has:
                out.append(f + ": refs without verified")
            for e in re.sub(r"^[, \t]*\[|\][ \t]*\Z", "", rf).split(","):
                e = re.sub(r"^[\"']|[\"']\Z", "", e.strip(" \t"))
                if e and (not re.match(r"[a-z0-9-]+:[^:/-][^:]*\Z", e) or re.search(r"\.\.|[\"'$`\\]", e)):
                    out.append(f + ": invalid refs entry: " + e)
                elif e:
                    refs.append(e)
        checked = notes_mod.parse_day(vf)   # the hooks flag the same pair as [changed since verified]
        if st == "active" and checked and upd_day and upd_day > checked:
            out.append(f + ": changed since verified " + checked.isoformat() + (", re-check: " + ", ".join(refs) if refs else ""))
        if rel.startswith("_inbox/"):
            if st == "superseded":
                out.append(f + ": status: superseded in _inbox/")
                supersede(f, k, sb)
            elif st == "active":   # a capture the user approved (D4, 2026-12-09): valid; brain-review files it
                if crd and crd < inbox_cut:
                    out.append(f + ": approved capture in _inbox/ since " + crd.isoformat() + " (> 7 days): file it with brain-review")
            elif st != "inbox":
                out.append(f + ": status: " + st + " in _inbox/")
            else:
                if crd and crd < inbox_cut:
                    out.append(f + ": in _inbox/ since " + crd.isoformat() + " (> 7 days)")
                end = notes_mod.expires_on({"expires": ex, "created": cr})
                if end and day > end:
                    out.append(f + ": expired " + (end.isoformat() if ex != "" else "%d days after %s" % (notes_mod.RETENTION_DAYS, crd.isoformat())))
        elif st == "active":
            if upd_day and upd_day < stale_cut:
                out.append(f + ": stale, updated " + upd_day.isoformat())
        elif st == "inbox":
            out.append(f + ": status: inbox outside _inbox/")
        elif st == "archived":
            out.append(f + ": status: archived outside _archive/")
        elif st == "superseded":
            supersede(f, k, sb)
        else:
            out.append(f + ": invalid status: " + st)
    for src, t, p, q, _ in links:
        if t.lower() in live or q:
            continue    # a superseded_by target is checked below
        if t.lower() in arch:
            if not p:
                out.append(src + " → [[" + t + "]]: links to archived note (info)")
        elif "." not in t or t.rpartition(".")[2].lower() not in ATTACHMENTS:   # a name with an attachment extension is no note
            out.append(src + " → [[" + t + "]]: no such note")
    chains = []
    for n, t in sbt.items():
        if t not in live:
            chains.append(sbf[n] + ": superseded_by [[" + t + "]]: " + ("archived note" if t in arch else "no such note"))
            continue
        x, cyc = t, False
        for _ in range(1000):
            if x not in sbt:
                break
            x = sbt[x]
            if x == n:
                cyc = True
                break
        if cyc:
            chains.append(sbf[n] + ": superseded_by cycle")
        elif x in sbt:
            chains.append(sbf[n] + ": superseded_by leads into a cycle")
    out.extend(sorted(chains))
    for src, t, _, _, s in links:
        if not s or src not in cmp:
            continue
        if t.lower() in arch and t.lower() not in live:
            out.append(src + ": source [[" + t + "]] is archived, refresh with brain-compile")
        elif upd.get(t.lower()) and upd[t.lower()] > cmp[src]:
            out.append(src + ": compiled " + cmp[src].isoformat() + ", source [[" + t + "]] updated " + upd[t.lower()].isoformat())
    out.extend(src + " → [[" + t + "]]: (waiting for review), but the note is not in _inbox/"
               for src, t in waiting if t.lower() not in inb)
    orphans = [f + ": orphan" for f, k in notes if k not in tgt and k not in sup]   # a superseded note is history
    out.extend(orphans)
    o, nn = len(orphans), len(notes)
    out.append("totals: notes %d, orphans %d (%d%%), inbox %d" % (nn, o, o * 100 // nn if nn else 0, inbox))
    return out


def main(argv):
    if len(argv) not in (2, 3) or not os.path.isdir(argv[1]) or (len(argv) == 3 and not valid_date(argv[2])):
        print(USAGE, file=sys.stderr)
        return 2
    today = argv[2] if len(argv) == 3 else datetime.date.today().isoformat()
    for line in garden(argv[1], today):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
