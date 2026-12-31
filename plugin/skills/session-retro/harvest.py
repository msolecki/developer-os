"""Lists correction and success candidates from session transcripts for session-retro's window mode; never a file name."""
import datetime
import json
import os
import re
import sys

USAGE = ("usage: harvest.py repo --since 14d|YYYY-MM-DD|all\n"
         "       harvest.py --since 14d|YYYY-MM-DD|all [--root <projects dir>] [--cwd <path> | --all-projects]")
LIMIT = 15
REDACTED = "[REDACTED]"
# The definition secret_scan.py parses: the pattern is read from guard_core.py's text, since D2 allows no dynamic import.
DEFINITION = re.compile(r'^SECRET = (?:re\.compile|lazy_regex)\(((?:\s*r"(?:[^"\\\n]|\\.)*")+)\s*(?:,\s*(re\.[A-Z]+(?:\s*\|\s*re\.[A-Z]+)*)\s*,?\s*)?\)',
                        re.M)
PRIVATE_KEY = re.compile(r"-----BEGIN[^-]*-----.*?(?:-----END[^-]*-----|\Z)"
                         r"|PuTTY-User-Key-File-\d+:.*?(?:Private-MAC:[^\n]*|\Z)", re.S)
PERSONAL = re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+|\b\d{1,3}(?:\.\d{1,3}){3}\b")
RETRACTION = re.compile(r"you['\u2019]?re right|I was wrong|my mistake|I misread|that was incorrect|I retract", re.I)
REJECTED = "User rejected tool use"
INTERRUPTED = "[Request interrupted by user"
# Approval words of English, Polish, German, Spanish, French and Portuguese; other languages are not detected.
APPROVAL = (r"(?:yes|ok|okay|great|perfect|thanks|thank you|works|lgtm|good|nice|tak|okej|super|"
            r"[sś]wietnie|dzi[eę]ki|dzi[eę]kuj[eę]|dobrze|dzia[lł]a|dok[lł]adnie|o to chodzi[lł]o|"
            r"vielen dank|muchas gracias|merci beaucoup|muito obrigad[oa]|"
            r"ja|danke|danke sch(?:ö|oe|o)n|gut|sehr gut|genau|perfekt|prima|passt|klasse|toll|funktioniert|stimmt|"
            r"s[ií]|gracias|vale|perfecto|genial|bien|muy bien|excelente|funciona|exacto|de acuerdo|listo|"
            r"oui|merci|parfait|g[ée]nial|tr[eè]s bien|d['’]accord|[cç]a marche|nickel|exactement|impeccable|"
            r"sim|obrigad[oa]|valeu|perfeito|[oó]timo|beleza|funcionou|exat(?:o|amente)|isso|certo|tudo bem)")
AFFIRM = re.compile(r"\W*%s(?:\W+%s)*\W*" % (APPROVAL, APPROVAL), re.I)  # fullmatch: approval words only
CONTINUED = "This session is being continued from"
GIT_VALUE_OPTIONS = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path", "--config-env"}
# The options of `git commit` and `gh pr merge` that take the next word as their value (`-m -h` is a message).
COMMIT_VALUE_OPTIONS = {"-m", "--message", "-F", "--file", "-C", "--reuse-message", "-c", "--reedit-message",
                        "--author", "--date", "-t", "--template", "--fixup", "--squash", "--cleanup", "--trailer",
                        "--pathspec-from-file"}
MERGE_VALUE_OPTIONS = {"-t", "--subject", "-b", "--body", "-F", "--body-file", "--match-head-commit", "-A",
                       "--author-email"}
# A command prefix and the options that take the next word as their value (`sudo -u bob git commit`).
PREFIXES = {"sudo": {"-u", "--user", "-g", "--group", "-C", "--close-from", "-D", "--chdir", "-h", "--host", "-p",
                     "--prompt", "-r", "--role", "-t", "--type", "-T", "--command-timeout", "-U", "--other-user",
                     "-R", "--chroot"},
            "env": {"-u", "--unset", "-C", "--chdir", "-S", "--split-string"},
            "time": {"-f", "--format", "-o", "--output"}, "command": set(), "nohup": set(), "exec": {"-a"}}
# A word that opens, switches or closes a compound command, and what the commands after it are part of.
OPENERS = {"if": "condition", "while": "loop", "until": "loop", "for": "loop", "{": "block"}
SWITCHES = {"then": "then", "elif": "condition", "else": "else", "do": "loop"}
CLOSERS = {"fi", "done", "}"}
# A redirection keeps a compound command's status: a complete one (`2>&1`, `>log`) or an operator and its target.
REDIRECTION = re.compile(r"\d*(?:[<>]&[\d-]+|(>&|&?>>?|<)(.*))", re.S)
SEPARATORS = {";", "&", "&&", "|", "||", "\n"}
# A redirection is a word; a shell word keeps its quoted parts (`-m "a; b"`); an operator is its own token.
TOKEN = re.compile(r"#[^\n]*|\d*[<>]&[\d-]*|&>>?|(?:\"(?:[^\"\\]|\\.)*\"|'[^']*'|[^\s;&|()'\"])+|&&|\|\||[;&|()\n]")


def usage():
    print(USAGE, file=sys.stderr)
    sys.exit(2)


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


def parse_args(argv):
    # `repo` is the shape the skill pre-approves (`harvest.py" repo *`), so it takes nothing that widens the scope.
    if argv[:1] == ["repo"]:
        argv = argv[1:]
        if len(argv) != 2 or argv[0] != "--since":
            usage()
    opts = {"--since": None, "--root": None, "--cwd": None}
    every = "--all-projects" in argv
    argv = [a for a in argv if a != "--all-projects"]
    if len(argv) % 2:
        usage()
    for flag, value in zip(argv[::2], argv[1::2]):
        if flag not in opts:
            usage()
        opts[flag] = value
    if every and opts["--cwd"]:
        usage()
    since = opts["--since"]
    today = datetime.date.today()  # the local date, as the rest of the plugin reads it
    if since == "all":
        start = None
    elif since and re.fullmatch(r"\d+d", since):
        try:
            start = today - datetime.timedelta(days=int(since[:-1]))
        except (OverflowError, ValueError):
            usage()
    elif since and re.fullmatch(r"\d{4}-\d{2}-\d{2}", since):
        try:
            start = datetime.date.fromisoformat(since)
        except ValueError:
            usage()
    else:
        usage()
    config = config_dir()
    scope = None if every else repository(os.path.abspath(opts["--cwd"] or os.getcwd()))
    return start, today, opts["--root"] or os.path.join(config, "projects"), scope


def secret_pattern():
    """guard_core.py's SECRET, widened to the end of the token it starts; None when it cannot be read."""
    here = os.path.dirname(os.path.realpath(__file__))
    try:
        with open(os.path.join(here, "..", "..", "hooks", "guard_core.py"), encoding="utf-8") as f:
            m = DEFINITION.search(f.read())
        if not m:
            return None
        source = "".join(re.findall(r'r"((?:[^"\\\n]|\\.)*)"', m.group(1)))
        flags = 0
        for name in re.findall(r"re\.([A-Z]+)", m.group(2) or ""):
            flags |= getattr(re, name)
        return re.compile(r"(?:%s)\S*" % source, flags)
    except (OSError, ValueError, re.error, AttributeError):
        return None


SECRET = secret_pattern()


def redact(text):
    if SECRET is None:
        return REDACTED if text.strip() else text
    return PERSONAL.sub(REDACTED, SECRET.sub(REDACTED, PRIVATE_KEY.sub(REDACTED, text)))


def one_line(text):
    """Redact first, then cut: a cut can split a secret so that no pattern matches its head."""
    return " ".join(redact(str(text)).split())[:160]


REPOSITORIES = {}


def repository(cwd):
    """The git common directory holding cwd, so worktrees of one repository share it; else cwd itself."""
    cwd = str(cwd or "").rstrip("/")
    if cwd not in REPOSITORIES:
        found, d = None, cwd
        while d and not found:
            dot = os.path.join(d, ".git")
            try:
                if os.path.isdir(dot):
                    found = dot
                elif os.path.isfile(dot):
                    with open(dot, encoding="utf-8", errors="replace") as f:
                        line = f.readline().strip()
                    if line.startswith("gitdir:"):
                        found = os.path.join(d, line[7:].strip())
                        try:
                            with open(os.path.join(found, "commondir"), encoding="utf-8") as f:
                                found = os.path.join(found, f.read().strip())
                        except OSError:
                            pass  # a submodule's git directory is its own repository
            except OSError:
                break
            parent = os.path.dirname(d)
            d = None if parent == d else parent
        REPOSITORIES[cwd] = os.path.realpath(found) if found else cwd
    return REPOSITORIES[cwd]


def project_name(cwd):
    """The repository's directory name for a worktree too; the last part of cwd outside git."""
    repo = repository(cwd)
    if repo == str(cwd or "").rstrip("/"):
        return os.path.basename(repo) or "-"
    name = os.path.basename(os.path.dirname(repo)) if os.path.basename(repo) == ".git" else os.path.basename(repo)
    return (name[:-4] if name.endswith(".git") else name) or "-"


def options_end(words, value_options):
    """Index of the first word after words[0] that is not an option (or the value of one in value_options)."""
    i = 1
    while i < len(words) and words[i].startswith("-"):
        i += 2 if words[i] in value_options else 1
    return i


def flags(args, value_options):
    """The options before `--`; in a short cluster a value option takes the rest (`-mfix`) or the next word."""
    found, i = set(), 0
    while i < len(args) and args[i] != "--":
        word, i = args[i], i + 1
        if not word.startswith("-"):
            continue
        found.add(word)
        if word in value_options:
            i += 1
        elif not word.startswith("--"):
            for k in range(1, len(word)):
                found.add("-" + word[k])  # `-ah` holds `-h`; letters after a value option are its value
                if "-" + word[k] in value_options:
                    i += 0 if word[k + 1:] else 1
                    break
    return found


def redirections_only(words):
    """True when words hold only redirections (`2>&1`, `> log`), which keep a compound command's status."""
    i = 0
    while i < len(words):
        match = REDIRECTION.fullmatch(words[i])
        if not match:
            return False
        i += 2 if match.group(1) and not match.group(2) else 1  # `>` alone takes the next word as its target
    return True


def finishing(words):
    """True when one simple command is a real `git commit` or `gh pr merge`: not a dry run, help or `--auto`."""
    while words and (words[0] in PREFIXES or re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*=.*", words[0])):
        words = words[options_end(words, PREFIXES[words[0]]) if words[0] in PREFIXES else 1:]  # sudo, A=1 ...
    if words[:1] == ["git"]:
        i = options_end(words, GIT_VALUE_OPTIONS)
        return words[i:i + 1] == ["commit"] and not {"--dry-run", "--help", "-h"} & flags(
            words[i + 1:], COMMIT_VALUE_OPTIONS)
    if words[:1] == ["gh"]:
        i = options_end(words, {"-R", "--repo"})
        return words[i:i + 2] == ["pr", "merge"] and not {"--help", "-h", "--auto"} & flags(
            words[i + 2:], MERGE_VALUE_OPTIONS)
    return False


def finishes(command):
    """A real commit or merge whose failure fails the line; known limit: `if x; then git commit; fi` counts when skipped."""
    commands, words, previous = [], [], None
    for token in TOKEN.findall(command.replace("\\\n", " ")) + ["\n"]:
        empty_parens, previous = token == ")" and previous == "(", token
        if token.startswith("#"):
            continue  # an unquoted word that starts with `#` is a comment up to the end of the line
        elif empty_parens:
            words.append("()")  # `f()`: a function definition, not a subshell
        elif token in ("(", ")"):
            continue  # a subshell boundary neither ends nor masks a status
        elif token in SEPARATORS:
            commands.append((words, token))
            words = []
        else:
            words.append(token)
    commands = [c for c in commands if c[0]]  # `a;` or a trailing new line ends the line, it adds no command
    parsed, stack = [], []  # per command: its words without keywords, its operator, enclosing constructs, closes
    defining = False  # a function name was read, so the next `{` opens a body that this line only defines
    for words, op in commands:
        closes = 0
        while words:
            if words[0] in CLOSERS:
                closes += 1 if stack else 0
                stack = stack[:-1]
            elif words[0] == "{" and defining:
                stack = stack + ["function"]
            elif words[0] in OPENERS:
                stack = stack + [OPENERS[words[0]]]
            elif words[0] in SWITCHES and stack:
                stack = stack[:-1] + [SWITCHES[words[0]]]
            elif words[0] == "function" or words[1:2] == ["()"]:
                words = words[2:]  # `function f`, `function f()` or `f()`
                words = words[1:] if words[:1] == ["()"] else words
                defining = True
                continue
            else:
                words = [] if defining else words  # `f() ( … )`: a subshell body that this line only defines
                defining = False
                break
            defining = False
            words = words[1:]
        parsed.append((words, op, tuple(stack), closes))
    return any(finishing(words) and all(c in ("then", "block") for c in inside) and fails_line(parsed, i)
               for i, (words, _, inside, _) in enumerate(parsed))


def fails_line(parsed, i):
    """True when a failure of parsed command i would fail the whole line."""
    depth, j = len(parsed[i][2]), i  # depth: how many enclosing constructs exit with the command's status
    while j + 1 < len(parsed):
        op, inside = parsed[j][1], parsed[j][2]
        following, after, closes = parsed[j + 1][0], parsed[j + 1][2], parsed[j + 1][3]
        if op == "&&":
            j += 1  # a construct opened after `&&` runs only when the command succeeded: skip to its end
            while j < len(parsed) and len(parsed[j][2]) > depth:
                j += 1
            if j == len(parsed):
                return False  # never closed
            depth = min(depth, len(parsed[j][2]))
        elif op not in (";", "\n") or not depth:
            return False
        elif closes and redirections_only(following):
            depth -= closes  # the closing `fi` or `}` exits with the command's status
            j += 1
        elif not closes and inside[depth - 1:] == ("then",) and after[depth - 1:depth] in (("else",), ("condition",)):
            j += 1  # `else` or `elif` after the `then` branch that ran never runs: skip to the closing `fi`
            while j < len(parsed) and len(parsed[j][2]) >= depth:
                j += 1
            if j == len(parsed) or not redirections_only(parsed[j][0]):
                return False
            depth = len(parsed[j][2])
        else:
            return False
    return parsed[j][1] != "&"  # the last operator ends the line: `;`, a new line, or `&` for a list


def result_text(block):
    content = block.get("content")
    if isinstance(content, list):
        content = "\n".join(b.get("text", "") for b in content if isinstance(b, dict))
    return str(content or "")


def user_text(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return "\n".join(b.get("text", "") for b in content if isinstance(b, dict) and b.get("type") == "text")
    return ""


def normalize(line):
    line = re.sub(r"(~|\.{0,2})/[^\s:'\"]+", "<path>", line)
    line = re.sub(r"\b[0-9a-f]{7,}\b", "<id>", line)
    return re.sub(r"\d+", "N", line)


PROBE = 100  # a scoped scan gives up on a file after this many lines of other repositories before its first in scope
CWD_FIELD = re.compile(r'"cwd":\s*"((?:[^"\\]|\\.)*)"')


def out_of_scope(raw, scope):
    """True when every "cwd" string in the raw line names another repository, so json.loads can be skipped.

    A line without one, or with an escaped one, is parsed as before."""
    cwds = CWD_FIELD.findall(raw)
    return bool(cwds) and all("\\" not in c and repository(c) != scope for c in cwds)


def scan(path, start, scope, seen, found, errors, gone=None):
    """Adds one transcript's candidates to found and errors, and its path to gone when a scoped run left the session
    out and its first directory no longer exists; returns the lines read and the records recognised."""
    names = {}
    finishers = set()  # tool_use ids of `git commit` / `gh pr merge` calls
    pending = None  # a rejection or interjection waiting for the user's next text
    rejected = False  # the user rejected a tool call and neither side has said anything since
    said = ""  # first line of the assistant's last text, for `accepted`
    opener, finish, troubled = None, None, False  # for `clean-finish`
    main_session = os.sep + "subagents" + os.sep not in path  # a subagent's "user" turns are briefs, not the user
    entered, strangers = False, 0  # entered: a line of the scoped repository was seen; strangers: lines before it
    began = ""  # the directory of the first stranger
    # Lines read, and those that were a user or assistant record. A line out_of_scope skips unparsed carries a "cwd"
    # field, which only a record has: it counts as read and recognised.
    lines = records = 0
    with open(path, encoding="utf-8", errors="replace") as f:
        for raw in f:
            if scope is not None and not entered:
                if out_of_scope(raw, scope):
                    began = began or CWD_FIELD.findall(raw)[0]
                    strangers += 1
                    lines += 1
                    records += 1
                    if strangers >= PROBE:
                        break  # the file began in another repository: the rest of it is not read
                    continue
                entered = bool(CWD_FIELD.search(raw))
            elif scope is not None and out_of_scope(raw, scope):
                lines += 1
                records += 1
                continue
            lines += bool(raw.strip())
            try:
                d = json.loads(raw)
            except ValueError:
                continue
            if not isinstance(d, dict) or d.get("type") not in ("user", "assistant"):
                continue
            records += 1
            uuid = d.get("uuid")
            if uuid:
                if uuid in seen:
                    continue
                seen.add(uuid)
            if scope is not None and repository(d.get("cwd")) != scope:
                continue
            date = str(d.get("timestamp", ""))[:10]
            if start and date < start.isoformat():
                continue
            project = project_name(d.get("cwd"))
            session = str(d.get("sessionId") or "")[:8] or "-"
            message = d.get("message")
            if message is not None and not isinstance(message, dict):
                continue
            content = (message or {}).get("content")
            blocks = [b for b in content if isinstance(b, dict)] if isinstance(content, list) else []
            if d["type"] == "assistant":
                pending, rejected = None, False
                for b in blocks:
                    if b.get("type") == "tool_use":
                        names[b.get("id")] = b.get("name", "?")
                        said = ""  # text followed by a tool call is not what the user answers
                        command = (b.get("input") or {}).get("command") if b.get("name") == "Bash" else None
                        # finishes() reads the command as the shell does, which is costly over a wide window.
                        if isinstance(command, str) and ("commit" in command or "merge" in command) and finishes(command):
                            finishers.add(b.get("id"))
                    elif b.get("type") == "text":
                        text = b.get("text", "")
                        if text.strip():
                            said = one_line(next(l for l in text.splitlines() if l.strip()))
                        if RETRACTION.search(text):
                            troubled = True
                            found.append(["retraction", date, 1, project, session, one_line(text)])
                continue
            results = [b for b in blocks if b.get("type") == "tool_result"]
            if not results:
                if d.get("isMeta") is True:
                    continue  # injected text, such as a skill body: not the user's words, and `pending` stays
                text = user_text(content).strip()
                if d.get("isCompactSummary") or text.startswith(CONTINUED):
                    said = ""  # a compaction summary is neither the opener, an answer nor a correction
                elif text.startswith(INTERRUPTED):
                    troubled = True
                    if not rejected:  # after a rejection the interrupt line is the same event, already listed
                        pending = ["interjection", date, 1, project, session, ""]
                        found.append(pending)
                elif text:
                    rejected = False
                    if pending:
                        pending[5] = one_line(text)
                        pending = None
                    elif main_session and not text.startswith("<"):
                        if opener is None:
                            opener = one_line(text)
                        elif said and len(text) <= 60 and AFFIRM.fullmatch(text):
                            found.append(["accepted", date, 1, project, session, said])
                        said = ""
                continue
            for b in results:
                if not b.get("is_error"):
                    if b.get("tool_use_id") in finishers:
                        finish = (date, project, session)
                    continue
                name = names.get(b.get("tool_use_id"), "?")
                text = result_text(b)
                if str(d.get("toolUseResult", "")).startswith(REJECTED):
                    if d.get("toolDenialKind", "user-rejected") != "user-rejected":
                        continue  # a permission rule or auto mode refused it, not the user
                    reason = text.split("the user said:", 1)[1] if "the user said:" in text else ""
                    troubled, rejected = True, True
                    pending = ["rejection", date, 1, project, session, one_line(reason) or name]
                    found.append(pending)
                    if reason.strip():
                        pending = None
                else:
                    first = next((l for l in text.splitlines() if l.strip()), "")
                    key = (name, project, normalize(redact(first).strip()))  # normalize would hide a secret's shape
                    count, last, sid = errors.get(key, (0, "", "-"))
                    errors[key] = (count + 1, date, session) if date >= last else (count + 1, last, sid)
    if main_session and finish and opener and not troubled:
        found.append(["clean-finish", finish[0], 1, finish[1], finish[2], opener])
    # repository() of a removed directory inside a repository is that repository; of one outside, the directory itself.
    if gone is not None and main_session and began and not entered and not os.path.isdir(began) \
            and repository(began) == began.rstrip("/"):
        gone.append(path)
    return lines, records


def sample(rows):
    """At most LIMIT rows: highest count, then newest, taken in turn from each project so one cannot fill the cut."""
    rows = sorted(rows, key=lambda c: (c[3], c[4], c[5]))  # a total order, independent of the walk
    rows.sort(key=lambda c: c[1], reverse=True)
    rows.sort(key=lambda c: -c[2])
    queues = {}
    for c in rows:
        queues.setdefault(c[3], []).append(c)
    picked = []
    while len(picked) < LIMIT and any(queues.values()):
        for queue in queues.values():
            if queue and len(picked) < LIMIT:
                picked.append(queue.pop(0))
    return picked


def main():
    start, today, root, scope = parse_args(sys.argv[1:])
    if not os.path.isdir(root):
        return
    floor = datetime.datetime.combine(start, datetime.time(), datetime.timezone.utc).timestamp() if start else 0
    seen, found, errors, files, gone = set(), [], {}, 0, []
    lines = records = 0
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames.sort()
        for fn in sorted(filenames):
            path = os.path.join(dirpath, fn)
            try:
                if not fn.endswith(".jsonl") or os.path.getmtime(path) < floor:
                    continue
                files += 1
                n, m = scan(path, start, scope, seen, found, errors, gone)
                lines, records = lines + n, records + m
            except OSError:
                continue
    for (name, project, line), (count, last, session) in errors.items():
        if count >= 2:
            found.append(["repeated-error", last, count, project, session, one_line(name + ": " + line)])
    kinds, cut = {}, 0
    for c in found:
        kinds.setdefault(c[0], []).append(c)
    for kind in sorted(kinds):
        # ponytail: fixed 15 per kind keeps a long window out of the agent's context; add --limit if it hides real lessons
        picked = sample(kinds[kind])
        cut += len(kinds[kind]) - len(picked)
        for c in picked:
            print("\t".join(str(x) for x in c))
    if cut:
        print("# %d more not shown (%d per kind)" % (cut, LIMIT))
    if lines and not records:
        # stderr only, exit status unchanged: the transcript format is undocumented, so a change reads as "nothing found"
        print("harvest.py: read %d transcript lines but recognised no user or assistant record; the transcript format "
              "may have changed" % lines, file=sys.stderr)
    if SECRET is None:
        print("# snippets withheld: the redaction pattern in hooks/guard_core.py could not be read")
    if gone:
        print("# %d sessions left out: their directory no longer exists, so their repository is unknown (a removed "
              "worktree?); --all-projects reads them" % len(gone))
    print("# window %s..%s, %d files, %s" % (start or "all", today, files, "this repository" if scope is not None else "all projects"))


if __name__ == "__main__":
    main()
