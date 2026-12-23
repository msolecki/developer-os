"""Counts skill calls in local transcripts (modes in SKILL.md); prints no transcript content, file names or paths."""
import datetime
import glob
import json
import os
import re
import stat
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _uid

USAGE = ("usage: usage.py [--all] [--typed | --listing | --source | --preloaded | --asks | --outcomes | --vault <dir>]"
         " [<extra config dir> ...]")
MODES = ("--typed", "--listing", "--source", "--preloaded", "--asks", "--outcomes")
UUID_TS = re.compile(r'"uuid":"([0-9a-f-]+)","timestamp":"([0-9]{4}-[0-9]{2}-[0-9]{2})')
AGENT = re.compile(r'"name":"(?:Agent|Task)","input":\{.*?"subagent_type":"([A-Za-z0-9:_.-]+)"')
READ = re.compile(r'"name":"Read","input":\{"file_path":"((?:[^"\\]|\\.)*)"')
SESSION = re.compile(r'"sessionId":"([^"]+)"')
NUDGE = re.compile(r"developer-os:([a-z0-9-]+)")
LIST_HEADER = "## Project knowledge in the vault ("
LISTED = re.compile(r"^(\S[^\n]*?\.md)(?: \((?:inbox|external)\))? — ", re.M)
SKILL_NAME = re.compile(r"[A-Za-z0-9:_.-]+")  # a listing line that is not a bare name is description text, never printed


TAG = re.compile(r"<command-name>/([A-Za-z0-9:_.-]+)</command-name>")
# Claude Code's own commands run no skill: with --all they take no outcomes over from the skill before them.
BUILTINS = frozenset("add-dir agents bashes bug clear compact config context cost doctor effort exit export fast help "
                     "hooks ide install-github-app login logout mcp memory model output-style permissions plan plugin "
                     "privacy-settings release-notes reload-plugins rename resume rewind skills status statusline tasks "
                     "terminal-setup theme usage vim".split())


def pattern(every):
    name = r"([A-Za-z0-9:_.-]+)" if every else r"developer-os:([a-z0-9-]+)"
    call = r'"name":"Skill","input":\{"skill":"' + name + r'"'
    return re.compile(call + r'.*"uuid":"([0-9a-f-]+)","timestamp":"([0-9]{4}-[0-9]{2}-[0-9]{2})')


def typed_command(rec):
    """The command of the first tag in the user's own text of a parsed line, or None: a tag quoted by assistant text, a
    tool result or a meta line was not typed. A line without a `type` counts as the user's."""
    if not isinstance(rec, dict) or rec.get("type", "user") != "user" or rec.get("isMeta") is True:
        return None
    msg = rec.get("message")
    content = msg.get("content") if isinstance(msg, dict) else None
    if isinstance(content, list):
        content = "\n".join(c["text"] for c in content if isinstance(c, dict) and c.get("type") == "text"
                            and isinstance(c.get("text"), str))
    m = TAG.search(content) if isinstance(content, str) else None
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


def source(scan):
    stats = {}      # name -> [user, hook, model, nudged]
    col = {"user": 0, "hook": 1, "model": 2}
    for name, _, src in scan.calls.values():
        stats.setdefault(name, [0, 0, 0, 0])[col[src]] += 1
    for names, _ in scan.nudges.values():
        for n in names:
            stats.setdefault(n, [0, 0, 0, 0])[3] += 1
    return ["%s %d %d %d %d" % (n, *stats[n]) for n in sorted(stats)]


CORRECTION = re.compile(r"(?i)^\W*(?:no|nie|nope|wrong|źle|zle)\b"
                        r"(?!\s+(?:problem|problemo|worries|need|ma\s+(?:problemu|sprawy|za\s+co)))")
REVERT = re.compile(r"(?:^|[;&|(\n])\s*git(?:\s+-C\s+\S+)?\s+revert\b")
PR_CHECKS = re.compile(r"(?:^|[;&|(\n])\s*gh\s+pr\s+checks\b")


def checks_state(text):
    """`gh pr checks` output read by its status column (name, status, elapsed, URL, tab-separated): `pending` while any
    check runs, `fail` when one failed or was cancelled, `pass` when every row passed or was skipped, None without rows.
    A check's name is never read, so `error-handling-tests` passing is a pass."""
    states = [row.split("\t")[1].strip().lower() for row in text.splitlines() if row.count("\t") >= 1]
    if not states:
        return None
    if any(s == "pending" for s in states):
        return "pending"
    if any(s in ("fail", "cancel") for s in states):
        return "fail"
    return "pass" if all(s in ("pass", "skipping") for s in states) else None


def user_text(msg):
    """A typed prompt's text, or None for a tool result, a meta line or a typed command."""
    content = msg.get("content") if isinstance(msg, dict) else None
    if isinstance(content, list):
        if any(isinstance(c, dict) and c.get("type") == "tool_result" for c in content):
            return None
        content = "\n".join(c.get("text", "") for c in content if isinstance(c, dict) and c.get("type") == "text")
    if not isinstance(content, str) or "<command-name>" in content or content.startswith("<"):
        return None
    return content


def outcome_name(full, every):
    """The name under which a called skill or typed command collects outcomes, or None when it is not counted."""
    name = full if every else full[len("developer-os:"):] if full.startswith("developer-os:") else None
    return name if name and SKILL_NAME.fullmatch(name) else None


def outcomes(roots, every, tally):
    """Per skill: the user's next prompt after its call starting with a correction (no, nie, wrong, źle; not "no
    problem"), `git revert` runs after it in the same transcript, and the first finished `gh pr checks` after each call
    (a pending one waits for the next): [corrected, reverts, first passed, first seen]. Context beside the call
    counts, never a target; records are keyed by uuid, so a resumed copy counts once."""
    stats, seen = {}, set()
    for root in roots:
        for path in transcripts(root):
            current, awaiting, pending, checked = None, False, {}, set()
            try:
                fh = open(path, encoding="utf-8", errors="replace")
            except OSError:
                continue
            with fh:
                for line in fh:
                    tally[0] += bool(line.strip())
                    try:
                        rec = json.loads(line)
                    except ValueError:
                        continue
                    if not isinstance(rec, dict) or rec.get("isMeta") is True:
                        continue
                    uid, msg = rec.get("uuid"), rec.get("message")
                    tally[1] += isinstance(uid, str)
                    new = isinstance(uid, str) and uid not in seen
                    if isinstance(uid, str):
                        seen.add(uid)
                    content = msg.get("content") if isinstance(msg, dict) else None
                    full = typed_command(rec)
                    name = outcome_name(full, every) if full and full not in BUILTINS else None
                    if name:
                        current, awaiting = name, True
                        stats.setdefault(name, [0, 0, 0, 0])
                        checked.discard(name)
                    for c in content if isinstance(content, list) else []:
                        if not isinstance(c, dict):
                            continue
                        if c.get("type") == "tool_use" and isinstance(c.get("input"), dict):
                            inp = c["input"]
                            if c.get("name") == "Skill" and isinstance(inp.get("skill"), str):
                                name = outcome_name(inp["skill"], every)
                                if name:
                                    current, awaiting = name, True
                                    stats.setdefault(name, [0, 0, 0, 0])
                                    checked.discard(name)  # a new call of the skill gets its own first checks run
                            elif c.get("name") == "Bash" and current and isinstance(inp.get("command"), str):
                                if REVERT.search(inp["command"]) and new:
                                    stats[current][1] += 1
                                if (PR_CHECKS.search(inp["command"]) and current not in checked
                                        and isinstance(c.get("id"), str)):
                                    pending[c["id"]] = current
                        elif (c.get("type") == "tool_result" and isinstance(c.get("tool_use_id"), str)
                              and c["tool_use_id"] in pending):
                            name = pending.pop(c["tool_use_id"])
                            body = c.get("content")
                            text = body if isinstance(body, str) else "\n".join(
                                b["text"] for b in (body if isinstance(body, list) else [])
                                if isinstance(b, dict) and isinstance(b.get("text"), str))
                            state = checks_state(text)
                            # still running or unreadable (gh exits non-zero while pending): wait for a later run
                            if name in checked or state not in ("pass", "fail"):
                                continue
                            checked.add(name)
                            if new:
                                stats[name][2] += state == "pass"
                                stats[name][3] += 1
                    if rec.get("type") == "user" and awaiting and current:
                        text = user_text(msg)
                        if text is not None:
                            awaiting = False
                            if new and CORRECTION.match(text):
                                stats[current][0] += 1
    return ["%s %d %d %d/%d" % (n, s[0], s[1], s[2], s[3]) for n, s in sorted(stats.items())]


def agent_skills(root):
    out = {}
    for f in sorted(glob.glob(os.path.join(root, "agents", "*.md"))):
        try:
            with open(f, encoding="utf-8") as fh:
                lines = fh.read().split("\n")
        except OSError:
            continue
        if not lines or lines[0].strip() != "---":
            continue
        agent, inlist = os.path.basename(f)[:-3], False
        for ln in lines[1:]:
            if ln.strip() == "---":
                break
            if ln.startswith("skills:"):
                rest = ln[len("skills:"):].strip().strip("[]")
                for s in filter(None, (x.strip() for x in rest.split(","))):
                    out.setdefault(s, []).append(agent)
                inlist = not rest
            elif inlist and ln.lstrip().startswith("- "):
                out.setdefault(ln.lstrip()[2:].strip(), []).append(agent)
            else:
                inlist = False
    return out


def preloaded(scan, day, root):
    since = ago(day, 30)
    runs = {}
    for agent, date in scan.agents.values():
        if date >= since and agent.startswith("developer-os:"):
            runs[agent[len("developer-os:"):]] = runs.get(agent[len("developer-os:"):], 0) + 1
    out = []
    for skill, agents in sorted(agent_skills(root).items()):
        n = scan.name(skill)
        if n:
            out.append("%s %s %d" % (n, ",".join(agents), sum(runs.get(a, 0) for a in agents)))
    return out


def own_dir(path, uid):
    """A real directory (not a symlink) owned by uid."""
    try:
        st = os.lstat(path)
    except OSError:
        return False
    return stat.S_ISDIR(st.st_mode) and st.st_uid == uid


def regular(path):
    try:
        return stat.S_ISREG(os.lstat(path).st_mode)
    except OSError:
        return False


def ask_dirs(configs):
    dirs = []
    for c in configs:
        dirs += sorted(glob.glob(os.path.join(c, "plugins", "data", "developer-os*", "guard")))
    data = os.environ.get("CLAUDE_PLUGIN_DATA")
    uid = _uid.uid()  # none on native Windows, where the guard keeps no per-user /tmp log
    if data:
        dirs.append(os.path.join(data, "guard"))
    elif uid is not None:
        # As the hooks write it: this user's own real directories, so a shared /tmp cannot plant forged rows.
        parent = "%s/developer-os-%d" % (os.environ.get("TMPDIR") or "/tmp", uid)
        if own_dir(parent, uid) and own_dir(os.path.join(parent, "guard"), uid):
            dirs.append(os.path.join(parent, "guard"))
    seen, out = set(), []
    for d in dirs:
        r = os.path.realpath(d)
        if r not in seen and os.path.isdir(d):
            seen.add(r)
            out.append(d)
    return out


def asks(configs, day):
    since = ago(day, 30)
    rows, ran = [], set()
    for d in ask_dirs(configs):
        for f in ("asks.jsonl.1", "asks.jsonl"):
            if not regular(os.path.join(d, f)):
                continue
            try:
                with open(os.path.join(d, f), encoding="utf-8", errors="replace") as fh:
                    for line in fh:
                        try:
                            e = json.loads(line)
                        except ValueError:
                            continue
                        if not isinstance(e, dict):
                            continue
                        if "ran" in e:
                            ran.add(str(e["ran"]))
                        elif isinstance(e.get("ts"), str) and (e.get("rule") or e.get("reason")):
                            rule = re.sub(r"[\x00-\x1f\x7f-\x9f]", "?", str(e.get("rule") or e.get("reason")))
                            rows.append((rule, e["ts"][:10], e.get("id")))
            except OSError:
                continue
    stats = {}      # rule -> [30d, ever, approved, tracked]
    for rule, date, ident in rows:
        s = stats.setdefault(rule, [0, 0, 0, 0])
        s[0] += date >= since
        s[1] += 1
        if ident is not None:
            s[3] += 1
            s[2] += str(ident) in ran
    return ["%s %d %d %s" % (r, s[0], s[1], "%d/%d" % (s[2], s[3]) if s[3] else "n/a")
            for r, s in sorted(stats.items())]


def vault_report(scan, day, vault):
    since, before = ago(day, 30), ago(day, 60)
    recent = [s for d, s in scan.reads.values() if d >= since]
    search = [d for n, d, _ in scan.calls.values() if n == ("developer-os:brain-search" if scan.every else "brain-search")]
    inbox = 0
    for base, dirs, files in os.walk(os.path.join(vault, "_inbox")):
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


def in_repo(d):
    """d lies inside the repository of the working directory; a copy of _devos.in_session_repo (skill scripts stand alone, DUP-01)."""
    try:
        top = os.path.realpath(os.getcwd())
        for _ in range(64):
            if os.path.lexists(os.path.join(top, ".git")):
                return (os.path.realpath(d) + os.sep).lower().startswith((top + os.sep).lower())
            up = os.path.dirname(top)
            if up == top:
                break
            top = up
    except (OSError, ValueError):
        pass  # a cwd that cannot be resolved names no repository: the directory counts as outside it
    return False


def config_dir():
    """CLAUDE_CONFIG_DIR unless it lies inside the working directory's repository (a project's `env` block can set it)."""
    config = os.environ.get("CLAUDE_CONFIG_DIR")
    return config if config and not in_repo(config) else os.path.join(os.path.expanduser("~"), ".claude")


def warn_format(tally):
    """Lines were read and none was a record: the transcript format has probably changed. stderr only; the exit stays 0."""
    if tally[0] and not tally[1]:
        print("usage.py: read %d transcript lines but recognised no record; the transcript format may have changed"
              % tally[0], file=sys.stderr)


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
    tally = [0, 0]
    if mode == "--asks":
        lines = asks(configs, day)
    elif mode == "--outcomes":
        lines = outcomes([os.path.join(d, "projects") for d in configs], every, tally)
    else:
        # --listing and --preloaded report only the last 30 days: a day of margin on the file's mtime, UTC midnight
        floor = (datetime.datetime.combine(day - datetime.timedelta(days=31), datetime.time.min,
                                           tzinfo=datetime.timezone.utc).timestamp()
                 if mode in ("--listing", "--preloaded") else None)
        scan = Scan(every, mode == "--typed", vault, floor).run([os.path.join(d, "projects") for d in configs])
        tally = scan.tally
        root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
        lines = (listing(scan, day) if mode == "--listing" else source(scan) if mode == "--source"
                 else preloaded(scan, day, root) if mode == "--preloaded"
                 else vault_report(scan, day, vault) if vault else counts(scan, day))
    for line in lines:
        print(line)
    warn_format(tally)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
