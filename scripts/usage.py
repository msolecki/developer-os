"""Counts skill calls in local transcripts (modes in docs/development.md, Usage reports); prints no transcript content,
file names or paths."""
import datetime
import glob
import json
import os
import re
import sys

USAGE = "usage: usage.py [--all] [--typed | --listing | --preloaded | --vault <dir>] [<extra config dir> ...]"
MODES = ("--typed", "--listing", "--preloaded")
UUID_TS = re.compile(r'"uuid":"([0-9a-f-]+)","timestamp":"([0-9]{4}-[0-9]{2}-[0-9]{2})')
AGENT = re.compile(r'"name":"(?:Agent|Task)","input":\{.*?"subagent_type":"([A-Za-z0-9:_.-]+)"')
READ = re.compile(r'"name":"Read","input":\{"file_path":"((?:[^"\\]|\\.)*)"')
SESSION = re.compile(r'"sessionId":"([^"]+)"')
NUDGE = re.compile(r"developer-os:([a-z0-9-]+)")
LIST_HEADER = "## Project knowledge in the vault ("
LISTED = re.compile(r"^(\S[^\n]*?\.md)(?: \((?:inbox|external)\))? — ", re.M)
SKILL_NAME = re.compile(r"[A-Za-z0-9:_.-]+")  # a listing line that is not a bare name is description text, never printed


TAG = re.compile(r"<command-name>/([A-Za-z0-9:_.-]+)</command-name>")


def pattern(every):
    name = r"([A-Za-z0-9:_.-]+)" if every else r"developer-os:([a-z0-9-]+)"
    call = r'"name":"Skill","input":\{"skill":"' + name + r'"'
    return re.compile(call + r'.*"uuid":"([0-9a-f-]+)","timestamp":"([0-9]{4}-[0-9]{2}-[0-9]{2})')


def typed_command(rec):
    """The command the user typed on a parsed line, or None: their own text starts with one of the two command tags. A tag
    quoted by prose, a compaction summary, assistant text, a tool result or a meta line was not typed. A line without a
    `type` counts as the user's."""
    if (not isinstance(rec, dict) or rec.get("type", "user") != "user" or rec.get("isMeta") is True
            or rec.get("isCompactSummary") is True):
        return None
    msg = rec.get("message")
    content = msg.get("content") if isinstance(msg, dict) else None
    if isinstance(content, list):
        content = "\n".join(c["text"] for c in content if isinstance(c, dict) and c.get("type") == "text"
                            and isinstance(c.get("text"), str))
    if not isinstance(content, str) or not content.lstrip().startswith(("<command-name>", "<command-message>")):
        return None
    m = TAG.search(content)
    return m.group(1) if m else None


def transcripts(root):
    for base, dirs, files in os.walk(root):
        dirs[:] = sorted(d for d in dirs if not d.startswith("."))
        for f in sorted(files):
            if f.endswith(".jsonl") and not f.startswith("."):
                yield os.path.join(base, f)


def today():
    return datetime.date.today()  # the local date, as the rest of the plugin reads it


def ago(day, days):
    return (day - datetime.timedelta(days=days)).isoformat()


class Scan:
    """One pass over the transcripts. Every record is keyed by its line's uuid, so a repeated line counts once."""

    def __init__(self, every=False, typed=False, vault=None, min_mtime=None):
        self.every, self.typed = every, typed
        self.min_mtime = min_mtime  # a transcript last written before this holds no newer record: not read
        self.vault = os.path.normpath(vault) + os.sep if vault else None
        self.tally = [0, 0]  # transcript lines read, lines that carry a record's uuid and timestamp
        self.rx = pattern(every)
        self.marker = "<command-name>/" if typed else ("" if every else "developer-os:")
        self.calls = {}      # uuid -> (name, date, source)
        self.nudges = {}     # uuid -> (names, date)
        self.listings = {}   # uuid -> (date, {name: dropped})
        self.agents = {}     # uuid -> (agent, date)
        self.reads = {}      # uuid -> (date, session)
        self.lists = {}      # session -> (date, vault-relative paths the brain-index list showed)
        self.read_notes = {}  # session -> vault-relative paths read

    def name(self, full):
        if not SKILL_NAME.fullmatch(full):
            return None
        return full if self.every else full[len("developer-os:"):] if full.startswith("developer-os:") else None

    def attachment(self, line, pending):
        try:
            att = json.loads(line).get("attachment") or {}
        except ValueError:
            return
        m = UUID_TS.search(line)
        if not m or not isinstance(att, dict):
            return
        kind = att.get("type")
        if kind == "skill_listing" and isinstance(att.get("content"), str):
            seen = {}
            for entry in att["content"].split("\n"):
                if entry.startswith("- "):
                    n = self.name(entry[2:].split(": ", 1)[0])
                    if n:
                        seen[n] = ": " not in entry
            self.listings.setdefault(m.group(1), (m.group(2), seen))
        elif kind == "hook_additional_context":
            body = att.get("content")
            text = "\n".join(v for v in (body if isinstance(body, list) else [body]) if isinstance(v, str))
            names = {n if not self.every else "developer-os:" + n for n in NUDGE.findall(text)}
            if names:
                pending.update(names)
                self.nudges.setdefault(m.group(1), (names, m.group(2)))

    def file(self, path):
        pending = set()      # skills a hook asked for since the user's last prompt
        with open(path, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                if line.strip():
                    self.tally[0] += 1
                    self.tally[1] += '"uuid":"' in line and '"timestamp":"' in line
                if '"type":"attachment"' in line and ('"skill_listing"' in line or '"hook_additional_context"' in line):
                    self.attachment(line, pending)
                    continue
                if self.vault and '"hook_success"' in line and LIST_HEADER in line:
                    self.listing_of(line)
                    continue
                if pending and '"type":"user"' in line and '"tool_result"' not in line and '"isMeta":true' not in line:
                    pending.clear()
                if '"subagent_type"' in line:
                    m, t = AGENT.search(line), UUID_TS.search(line)
                    if m and t:
                        self.agents.setdefault(t.group(1), (m.group(1), t.group(2)))
                if self.vault and '"name":"Read"' in line:
                    self.read(line)
                if self.marker not in line or ("Skill" not in line and "<command-name>" not in line):
                    continue
                m = None if self.typed else self.rx.search(line)
                if m:
                    name, uid, date = m.groups()
                    source = "hook" if name in pending else "model"
                elif "<command-name>/" in line:
                    name, t, source = self.command(line), UUID_TS.search(line), "user"
                    if not (name and t):
                        continue
                    uid, date = t.groups()
                else:
                    continue
                pending.discard(name)
                self.calls.setdefault(uid, (name, date, source))

    def command(self, line):
        """The counted name of the command the user typed on this line, or None."""
        try:
            full = typed_command(json.loads(line))
        except ValueError:
            return None
        return self.name(full) if full else None

    def read(self, line):
        m, t, s = READ.search(line), UUID_TS.search(line), SESSION.search(line)
        if not (m and t):
            return
        try:
            target = os.path.normpath(json.loads('"' + m.group(1) + '"'))
        except ValueError:
            return
        if target.startswith(self.vault):
            session = s.group(1) if s else t.group(1)
            self.reads.setdefault(t.group(1), (t.group(2), session))
            self.read_notes.setdefault(session, set()).add(target[len(self.vault):].replace(os.sep, "/"))

    def listing_of(self, line):
        """The notes a brain-index SessionStart block showed; the first block of a session counts."""
        try:
            rec = json.loads(line)
        except ValueError:
            return
        att = rec.get("attachment") if isinstance(rec, dict) else None
        body = att.get("content") if isinstance(att, dict) else None
        session, stamp = rec.get("sessionId"), rec.get("timestamp")
        if isinstance(body, str) and LIST_HEADER in body and isinstance(session, str) and isinstance(stamp, str):
            self.lists.setdefault(session, (stamp[:10], set(LISTED.findall(body))))

    def run(self, roots):
        for root in roots:
            for path in transcripts(root):
                try:
                    if self.min_mtime is not None and os.path.getmtime(path) < self.min_mtime:
                        continue
                    self.file(path)
                except OSError:
                    continue
        return self


def counts(scan, day):
    since = ago(day, 30)
    stats = {}      # name -> [30d, ever, last]
    for name, date, _ in scan.calls.values():
        s = stats.setdefault(name, [0, 0, ""])
        s[0] += date >= since
        s[1] += 1
        s[2] = max(s[2], date)
    return ["%s %d %d %s" % (n, *stats[n]) for n in sorted(stats)]


def listing(scan, day):
    since = ago(day, 30)
    stats = {}      # name -> [dropped, listings]
    for date, seen in scan.listings.values():
        if date >= since:
            for n, dropped in seen.items():
                s = stats.setdefault(n, [0, 0])
                s[0] += dropped
                s[1] += 1
    return ["%s %d %d" % (n, *stats[n]) for n in sorted(stats)]


def agent_skills(files):
    """skill -> the agents whose frontmatter `skills:` preloads it, from (agent name, file) pairs."""
    out = {}
    for agent, f in files:
        try:
            with open(f, encoding="utf-8", errors="replace") as fh:
                lines = fh.read().split("\n")
        except OSError:
            continue
        if not lines or lines[0].strip() != "---":
            continue
        inlist = False
        for ln in lines[1:]:
            if ln.strip() == "---":
                break
            if ln.startswith("skills:"):
                rest = ln[len("skills:"):].strip().strip("[]")
                for s in filter(None, (x.strip() for x in rest.split(","))):
                    out.setdefault(s, set()).add(agent)
                inlist = not rest
            elif inlist and ln.lstrip().startswith("- "):
                out.setdefault(ln.lstrip()[2:].strip(), set()).add(agent)
            else:
                inlist = False
    return out


def agent_name(path):
    """The `name` of an agent file's frontmatter, else its file name."""
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            head = fh.read(2000).split("\n")
    except OSError:
        head = []
    for ln in head[1:]:
        if ln.strip() == "---":
            break
        if ln.startswith("name:"):
            return ln[len("name:"):].strip().strip("\"'")
    return os.path.basename(path)[:-3]


def agent_files(plugin, configs):
    """(agent as printed, subagent_type it is dispatched as, file) for the plugin's agents and the user's and the
    repository's own, which preload the user's own skills. A name that is not a bare name is never printed."""
    out = []
    repo = repo_top()
    homes = [(plugin, "developer-os:")] + [(c, "") for c in configs]
    if repo:
        homes.append((os.path.join(repo, ".claude"), ""))
    seen = set()
    for home, prefix in homes:
        real = os.path.realpath(home)
        if real in seen:
            continue
        seen.add(real)
        for f in sorted(glob.glob(os.path.join(home, "agents", "*.md"))):
            name = agent_name(f)
            if SKILL_NAME.fullmatch(name):
                out.append((name, prefix + name, f))
    return out


def preloaded(scan, day, plugin, configs):
    since = ago(day, 30)
    runs = {}
    for agent, date in scan.agents.values():
        if date >= since:
            runs[agent] = runs.get(agent, 0) + 1
    files = agent_files(plugin, configs)
    shown = {dispatched: name for name, dispatched, _ in files}
    out = []
    for skill, agents in sorted(agent_skills([(dispatched, f) for _, dispatched, f in files]).items()):
        n = scan.name(skill)
        if n:
            out.append("%s %s %d" % (n, ",".join(sorted(shown[a] for a in agents)), sum(runs.get(a, 0) for a in agents)))
    return out


def vault_report(scan, day, vault):
    since, before = ago(day, 30), ago(day, 60)
    recent = [s for d, s in scan.reads.values() if d >= since]
    search = [d for n, d, _ in scan.calls.values() if n == ("developer-os:brain-search" if scan.every else "brain-search")]
    inbox = 0
    for _, dirs, files in os.walk(os.path.join(vault, "_inbox")):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        inbox += sum(f.endswith(".md") for f in files)
    listed = {s: shown for s, (d, shown) in scan.lists.items() if d >= since}
    reading = [s for s in listed if scan.read_notes.get(s)]
    on = sum(len(scan.read_notes[s] & listed[s]) for s in reading)
    off = sum(len(scan.read_notes[s] - listed[s]) for s in reading)
    return ["vault-reads %d %d %d %d" % (len(recent), len(scan.reads), len(set(recent)),
                                         len({s for _, s in scan.reads.values()})),
            "vault-list %d %d %d %d" % (len(listed), len(reading), on, off),
            "brain-search %d %d" % (sum(d >= since for d in search), sum(before <= d < since for d in search)),
            "inbox %d" % inbox]


def repo_top():
    """The repository of the working directory, or None."""
    try:
        top = os.path.realpath(os.getcwd())
        for _ in range(64):
            if os.path.lexists(os.path.join(top, ".git")):
                return top
            up = os.path.dirname(top)
            if up == top:
                break
            top = up
    except (OSError, ValueError):
        pass  # a cwd that cannot be resolved names no repository
    return None


def in_repo(d):
    """d lies inside the repository of the working directory; as _devos.in_session_repo, which lives with the hooks."""
    top = repo_top()
    return bool(top) and (os.path.realpath(d) + os.sep).lower().startswith((top + os.sep).lower())


def config_dir():
    """CLAUDE_CONFIG_DIR unless it lies inside the working directory's repository (a project's `env` block can set it)."""
    config = os.environ.get("CLAUDE_CONFIG_DIR")
    return config if config and not in_repo(config) else os.path.join(os.path.expanduser("~"), ".claude")


def warn_format(tally, script="usage.py"):
    """Lines were read and none was a record: the transcript format has probably changed. stderr only; the exit stays 0."""
    if tally[0] and not tally[1]:
        print("%s: read %d transcript lines but recognised no record; the transcript format may have changed"
              % (script, tally[0]), file=sys.stderr)


def main(argv):
    args, vault = argv[1:], None
    if "--vault" in args:
        i = args.index("--vault")
        if i + 1 >= len(args) or args[i + 1].startswith("-") or not os.path.isdir(args[i + 1]):
            print(USAGE, file=sys.stderr)
            return 2
        vault = args[i + 1]
        args = args[:i] + args[i + 2:]
    modes = [a for a in args if a in MODES] + (["--vault"] if vault else [])
    every = "--all" in args
    extra = [a for a in args if a != "--all" and a not in MODES]
    if any(a.startswith("-") for a in extra) or len(modes) > 1:
        print(USAGE, file=sys.stderr)
        return 2
    mode = modes[0] if modes else None
    configs = [config_dir()] + extra
    day = today()
    # --listing and --preloaded report only the last 30 days: a day of margin on the file's mtime, UTC midnight
    floor = (datetime.datetime.combine(day - datetime.timedelta(days=31), datetime.time.min,
                                       tzinfo=datetime.timezone.utc).timestamp()
             if mode in ("--listing", "--preloaded") else None)
    scan = Scan(every, mode == "--typed", vault, floor).run([os.path.join(d, "projects") for d in configs])
    root = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "plugin")
    lines = (listing(scan, day) if mode == "--listing"
             else preloaded(scan, day, root, configs) if mode == "--preloaded"
             else vault_report(scan, day, vault) if vault else counts(scan, day))
    for line in lines:
        print(line)
    warn_format(scan.tally)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
