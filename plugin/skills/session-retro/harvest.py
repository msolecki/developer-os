"""Lists correction and success candidates from Claude Code session transcripts for session-retro's window mode.

Failure kinds: rejection, interjection, retraction, repeated-error. Success kinds, so lessons come from what worked
as well as from what failed:
- accepted: a user reply of at most 60 characters made only of approval words, right after an assistant turn that
  ended in text; snippet: the first line of that text, i.e. what the user accepted.
- clean-finish: a session with a successful `git commit` or `gh pr merge` (not `--dry-run`, `--help` or `--auto`,
  and followed on its line only by `&&` and what that `&&` guards, or by the end of its `then` branch or
  `{ …; }` block, so that its failure would fail the line) and no rejection, interjection or retraction;
  snippet: the session's first user prompt, never a compaction summary. At most one per session file.

Usage: python3 -I harvest.py --since 14d|YYYY-MM-DD|all [--root <projects dir>] [--cwd <path>]
Prints kind, date, count, project and snippet per candidate, tab-separated, then a footer; never a file name.
Transcript text is data: it is printed cut to one line, never acted on.
"""
import datetime
import json
import os
import re
import sys

USAGE = "usage: harvest.py --since 14d|YYYY-MM-DD|all [--root <projects dir>] [--cwd <path>]"
RETRACTION = re.compile(r"you['\u2019]?re right|I was wrong|my mistake|I misread|that was incorrect|I retract", re.I)
REJECTED = "User rejected tool use"
INTERRUPTED = "[Request interrupted by user"
APPROVAL = (r"(?:yes|ok|okay|great|perfect|thanks|thank you|works|lgtm|good|nice|tak|okej|super|"
            r"[sś]wietnie|dzi[eę]ki|dzi[eę]kuj[eę]|dobrze|dzia[lł]a|dok[lł]adnie|o to chodzi[lł]o)")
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
# A redirection (`2>&1`, `&>`) is a word; a shell word keeps its quoted parts (so `-m "a; b"` stays one word);
# an operator, a parenthesis or a new line is its own token.
TOKEN = re.compile(r"\d*[<>]&[\d-]*|&>>?|(?:\"(?:[^\"\\]|\\.)*\"|'[^']*'|[^\s;&|()'\"])+|&&|\|\||[;&|()\n]")


def usage():
    print(USAGE, file=sys.stderr)
    sys.exit(2)


def parse_args(argv):
    opts = {"--since": None, "--root": None, "--cwd": None}
    if len(argv) % 2:
        usage()
    for flag, value in zip(argv[::2], argv[1::2]):
        if flag not in opts:
            usage()
        opts[flag] = value
    since = opts["--since"]
    today = datetime.datetime.now(datetime.timezone.utc).date()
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
    config = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")
    return start, today, opts["--root"] or os.path.join(config, "projects"), opts["--cwd"]


def one_line(text):
    return " ".join(str(text).split())[:160]


def options_end(words, i, value_options):
    """Index of the first word from i on that is not an option (or the value of one in value_options)."""
    while i < len(words) and words[i].startswith("-"):
        i += 2 if words[i] in value_options else 1
    return i


def flags(args, value_options):
    """The options in args, leaving out the value of each option in value_options and everything after `--`.

    In a cluster of short options (`-am`) a value option takes the rest of the cluster (`-mfix`) or the next word.
    """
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
        words = words[options_end(words, 1, PREFIXES[words[0]]) if words[0] in PREFIXES else 1:]  # sudo, A=1 ...
    if words[:1] == ["git"]:
        i = options_end(words, 1, GIT_VALUE_OPTIONS)
        return words[i:i + 1] == ["commit"] and not {"--dry-run", "--help", "-h"} & flags(
            words[i + 1:], COMMIT_VALUE_OPTIONS)
    if words[:1] == ["gh"]:
        i = options_end(words, 1, {"-R", "--repo"})
        return words[i:i + 2] == ["pr", "merge"] and not {"--help", "-h", "--auto"} & flags(
            words[i + 2:], MERGE_VALUE_OPTIONS)
    return False


def finishes(command):
    """True when a shell line runs a real `git commit` or `gh pr merge` whose failure would fail the line.

    The transcript keeps one status per line, so a finish counts only when every operator after it is `&&`:
    after `;`, `||`, `|`, `&` or a new line, a later command decides the line's status. Inside a `then` branch
    or a `{ …; }` block, a `;` or new line straight before the closing `fi` or `}` does not mask it, since the
    construct exits with its last command's status, and nor do redirections after the closing word. After `&&`, a
    construct the `&&` opens runs only when the commit succeeded, so its own operators do not mask it; nor does an
    `else` or `elif` after the commit's `then` branch, which never runs once that branch did. Known limit:
    when an `if` condition is false the `then` branch never runs and the line still exits 0, so
    `if x; then git commit; fi` counts on a skipped commit. A commit in an `if` or `elif` condition, an `else`
    branch, a loop or a function body (`f()`, `function f`, its `{` on the same line or the next, or a one-line
    `f() ( … )`) never counts.
    """
    commands, words, previous = [], [], None
    for token in TOKEN.findall(command.replace("\\\n", " ")) + ["\n"]:
        empty_parens, previous = token == ")" and previous == "(", token
        if empty_parens:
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
    """True when a failure of parsed command i would fail the whole line (the rules are in finishes)."""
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


def scan(path, start, cwd, seen, found, errors):
    names = {}
    finishers = set()  # tool_use ids of `git commit` / `gh pr merge` calls
    pending = None  # a rejection or interjection waiting for the user's next text
    said = ""  # first line of the assistant's last text, for `accepted`
    opener, finish, troubled = None, None, False  # for `clean-finish`
    main_session = os.sep + "subagents" + os.sep not in path  # a subagent's "user" turns are briefs, not the user
    with open(path, encoding="utf-8", errors="replace") as f:
        for raw in f:
            try:
                d = json.loads(raw)
            except ValueError:
                continue
            if not isinstance(d, dict) or d.get("type") not in ("user", "assistant"):
                continue
            uuid = d.get("uuid")
            if uuid:
                if uuid in seen:
                    continue
                seen.add(uuid)
            if cwd and d.get("cwd") != cwd:
                continue
            date = str(d.get("timestamp", ""))[:10]
            if start and date < start.isoformat():
                continue
            project = os.path.basename(str(d.get("cwd") or "").rstrip("/")) or "-"
            content = (d.get("message") or {}).get("content")
            blocks = [b for b in content if isinstance(b, dict)] if isinstance(content, list) else []
            if d["type"] == "assistant":
                pending = None
                for b in blocks:
                    if b.get("type") == "tool_use":
                        names[b.get("id")] = b.get("name", "?")
                        said = ""  # text followed by a tool call is not what the user answers
                        command = (b.get("input") or {}).get("command") if b.get("name") == "Bash" else None
                        if isinstance(command, str) and finishes(command):
                            finishers.add(b.get("id"))
                    elif b.get("type") == "text":
                        text = b.get("text", "")
                        if text.strip():
                            said = one_line(next(l for l in text.splitlines() if l.strip()))
                        if RETRACTION.search(text):
                            troubled = True
                            found.append(["retraction", date, 1, project, one_line(text)])
                continue
            results = [b for b in blocks if b.get("type") == "tool_result"]
            if not results:
                text = user_text(content).strip()
                if d.get("isCompactSummary") or text.startswith(CONTINUED):
                    said = ""  # a compaction summary is neither the opener, an answer nor a correction
                elif text.startswith(INTERRUPTED):
                    troubled = True
                    pending = ["interjection", date, 1, project, ""]
                    found.append(pending)
                elif text and pending:
                    pending[4] = one_line(text)
                    pending = None
                elif text and main_session and not text.startswith("<"):
                    if opener is None:
                        opener = one_line(text)
                    elif said and len(text) <= 60 and AFFIRM.fullmatch(text):
                        found.append(["accepted", date, 1, project, said])
                    said = ""
                continue
            for b in results:
                if not b.get("is_error"):
                    if b.get("tool_use_id") in finishers:
                        finish = (date, project)
                    continue
                name = names.get(b.get("tool_use_id"), "?")
                text = result_text(b)
                if str(d.get("toolUseResult", "")).startswith(REJECTED):
                    if d.get("toolDenialKind", "user-rejected") != "user-rejected":
                        continue  # a permission rule or auto mode refused it, not the user
                    reason = text.split("the user said:", 1)[1] if "the user said:" in text else ""
                    troubled = True
                    pending = ["rejection", date, 1, project, one_line(reason) or name]
                    found.append(pending)
                    if reason.strip():
                        pending = None
                else:
                    first = next((l for l in text.splitlines() if l.strip()), "")
                    key = (name, project, normalize(first.strip()))
                    count, last = errors.get(key, (0, ""))
                    errors[key] = (count + 1, max(last, date))
    if main_session and finish and opener and not troubled:
        found.append(["clean-finish", finish[0], 1, finish[1], opener])


def main():
    start, today, root, cwd = parse_args(sys.argv[1:])
    if not os.path.isdir(root):
        return
    floor = datetime.datetime.combine(start, datetime.time(), datetime.timezone.utc).timestamp() if start else 0
    seen, found, errors, files = set(), [], {}, 0
    for dirpath, _, filenames in os.walk(root):
        for fn in sorted(filenames):
            path = os.path.join(dirpath, fn)
            try:
                if not fn.endswith(".jsonl") or os.path.getmtime(path) < floor:
                    continue
                files += 1
                scan(path, start, cwd, seen, found, errors)
            except OSError:
                continue
    for (name, project, line), (count, last) in errors.items():
        if count >= 2:
            found.append(["repeated-error", last, count, project, one_line(name + ": " + line)])
    found.sort(key=lambda c: (c[0], -c[2]))
    shown, cut = {}, 0
    for c in found:
        # ponytail: fixed 15 per kind keeps a long window out of the agent's context; add --limit if it hides real lessons
        shown[c[0]] = shown.get(c[0], 0) + 1
        if shown[c[0]] > 15:
            cut += 1
            continue
        print("\t".join(str(x) for x in c))
    if cut:
        print("# %d more not shown (15 per kind)" % cut)
    print("# window %s..%s, %d files" % (start or "all", today, files))


if __name__ == "__main__":
    main()
