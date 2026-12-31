"""Finds doc `path:line` references a commit range moved, rewrote or deleted; exit 0 none, 1 findings, 2 error."""
import os
import re
import subprocess
import sys

USAGE = "usage: moved_refs.py --base <commit> [--head <commit>] [<doc> ...]"
REF = re.compile(r"(?<![\w./-])((?:\.\.?/)*\.?[A-Za-z0-9_][\w.-]*(?:/[\w.-]+)*\.[A-Za-z0-9]+):(\d+)(?:-(\d+))?(?!\d)")
MAX_RANGE = 500
HUNK = re.compile(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")


class GitError(Exception):
    pass


def git(root, *args, ok=(0,)):
    # The repository's config must not start a signature program or a file-system monitor.
    p = subprocess.run(["git", "-C", root, "-c", "core.quotepath=off", "-c", "log.showSignature=false",
                        "-c", "core.fsmonitor=false", *args],
                       capture_output=True, encoding="utf-8", errors="replace",
                       # A partial clone's lazy fetch would start the program the config names for its remote.
                       env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL=""))
    if p.returncode not in ok:
        raise GitError("git %s: %s" % (args[0], p.stderr.strip() or "exit %d" % p.returncode))
    return p


def commit(root, ref):
    p = git(root, "rev-parse", "--verify", "--quiet", ref + "^{commit}", ok=(0, 1, 128))
    if p.returncode != 0:
        raise GitError("not a commit in this repository: %s" % ref)
    return p.stdout.strip()


def rev_args(base, head):
    return [base, head] if head else [base]


def hunks(root, base, head, old, new):
    paths = [old] if old == new else [old, new]
    out = git(root, "diff", "-M", "-U0", "--inter-hunk-context=0", "--no-color", "--no-ext-diff", "--no-textconv",
              *rev_args(base, head), "--", *paths).stdout
    result = []
    for line in out.splitlines():
        m = HUNK.match(line)
        if m:
            a, b, c, d = m.groups()
            result.append((int(a), 1 if b is None else int(b), int(c), 1 if d is None else int(d)))
    return result


def map_line(n, hs):
    """Where old line n is at head: ('same'|'moved', number), ('changed', c, d) or ('removed', c)."""
    shift = 0
    for a, b, c, d in hs:
        if b == 0:
            if n <= a:
                break
            shift += d
            continue
        if n < a:
            break
        if n <= a + b - 1:
            return ("changed", c, d) if d else ("removed", c)
        shift += d - b
    return ("moved" if shift else "same", n + shift)


def touched_lines(root, base, head, old, doc):
    """Head line numbers of doc (old at base) that the range added or rewrote; None when the doc is new."""
    if git(root, "cat-file", "-e", "%s:%s" % (base, old), ok=(0, 1, 128)).returncode != 0:
        return None
    lines = set()
    for _, _, c, d in hunks(root, base, head, old, doc):
        lines.update(range(c, c + d))
    return lines


def read_doc(root, head, doc):
    if head:
        p = git(root, "show", "%s:%s" % (head, doc), ok=(0, 128))
        return p.stdout if p.returncode == 0 else None
    try:
        with open(os.path.join(root, doc), encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return None


def main(argv):
    base = head = None
    docs = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("--base", "--head") and i + 1 < len(argv):
            if a == "--base":
                base = argv[i + 1]
            else:
                head = argv[i + 1]
            i += 2
            continue
        if a.startswith("-"):
            print(USAGE, file=sys.stderr)
            return 2
        docs.append(a)
        i += 1
    if not base or base.startswith("-") or (head or "").startswith("-"):
        print(USAGE, file=sys.stderr)
        return 2
    try:
        root = git(os.getcwd(), "rev-parse", "--show-toplevel").stdout.strip()
        base = commit(root, base)
        if head:
            head = commit(root, head)
        status = git(root, "diff", "-M", "--name-status", "-z", *rev_args(base, head)).stdout.split("\0")
        changed = {}  # path at base -> path at head, for every file the range modified or renamed
        j = 0
        while j < len(status) and status[j]:
            kind = status[j]
            width = 3 if kind[0] in "RC" else 2  # R and C carry two paths
            if j + width > len(status) or not all(status[j + 1:j + width]):
                raise ValueError("truncated git diff --name-status listing at %r" % kind)
            if kind[0] == "R":
                changed[status[j + 1]] = status[j + 2]
            elif kind[0] in "MT":  # a type change (file to symlink) rewrites the path in place
                changed[status[j + 1]] = status[j + 1]
            elif kind[0] == "D":
                changed[status[j + 1]] = None
            # C leaves its source as it was; only the new path appears
            j += width
        renamed_from = {new: old for old, new in changed.items() if new is not None and new != old}
        if docs:  # arguments are relative to the current directory; the listing below is relative to the root
            docs = [os.path.relpath(os.path.join(os.getcwd(), d), root).replace(os.sep, "/") for d in docs]
        elif head:  # the checked-out index misses a doc the head renamed or added
            listing = git(root, "ls-tree", "-r", "-z", "--name-only", head).stdout
            docs = [d for d in listing.split("\0") if d.endswith(".md")]
        else:
            listing = git(root, "ls-files", "-z", "--", "*.md").stdout
            docs = [d for d in listing.split("\0") if d]
        cache = {}
        at_base = {}

        def exists(path):
            if path not in at_base:
                p = git(root, "cat-file", "-e", "%s:%s" % (base, path), ok=(0, 1, 128))
                at_base[path] = p.returncode == 0
            return at_base[path]

        findings = checked = 0
        for doc in docs:
            if doc.startswith("../"):
                continue
            text = read_doc(root, head, doc)
            if text is None:
                continue
            touched = None
            for no, line in enumerate(text.split("\n"), 1):  # git counts lines by \n only
                for m in REF.finditer(line):
                    start, end = int(m.group(2)), m.group(3)
                    cited = os.path.normpath(m.group(1)).replace(os.sep, "/")
                    rel = os.path.normpath(os.path.join(os.path.dirname(doc), m.group(1))).replace(os.sep, "/")
                    path = next((p for p in (cited, rel) if not p.startswith("../") and exists(p)), None)
                    if path is None:
                        continue
                    checked += 1
                    if path not in changed:
                        continue
                    if touched is None:
                        touched = touched_lines(root, base, head, renamed_from.get(doc, doc), doc)
                        if touched is None:
                            touched = "new"
                    if touched == "new" or no in touched:
                        continue
                    if changed[path] is None:
                        print("%s:%d\t%s\tremoved\t%s deleted" % (doc, no, m.group(0), path))
                        findings += 1
                        continue
                    if path not in cache:
                        cache[path] = hunks(root, base, head, path, changed[path])
                    last = int(end) if end and start < int(end) <= start + MAX_RANGE else start
                    spots = [map_line(n, cache[path]) for n in range(start, last + 1)]
                    new_path = changed[path]
                    if new_path == path and all(s[0] == "same" for s in spots):
                        continue
                    worst = next((s for s in spots if s[0] == "removed"), None) or \
                        next((s for s in spots if s[0] == "changed"), None)
                    if worst and worst[0] == "removed":
                        kind, where = "removed", "%s near line %d" % (new_path, worst[1])
                    elif worst:
                        span = (worst[1],) if worst[2] == 1 else (worst[1], worst[1] + worst[2] - 1)
                        kind, where = "changed", "%s:%s" % (new_path, "-".join(str(n) for n in span))
                    else:
                        kind = "moved"
                        span = (spots[0][1],) if len(spots) == 1 else (spots[0][1], spots[-1][1])
                        where = "%s:%s" % (new_path, "-".join(str(n) for n in span))
                    print("%s:%d\t%s\t%s\t%s" % (doc, no, m.group(0), kind, where))
                    findings += 1
    except (GitError, OSError, ValueError) as e:  # never exit 1, which means findings
        print("moved_refs: %s" % e, file=sys.stderr)
        return 2
    print("checked %d references in %d docs; %d moved, changed or removed" % (checked, len(docs), findings))
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
