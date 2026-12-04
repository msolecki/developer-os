"""Lists correction and success candidates from Claude Code session transcripts for session-retro's window mode.

Failure kinds: rejection, interjection, retraction, repeated-error. Success kinds, so lessons come from what worked
as well as from what failed:
- accepted: a user reply of at most 60 characters made only of approval words, right after an assistant turn that
  ended in text; snippet: the first line of that text, i.e. what the user accepted.
- clean-finish: a session with a successful `git commit` or `gh pr merge` (not `--dry-run`, `--help` or `--auto`,
  and followed on its line only by `&&`, so that its failure would fail the line) and no rejection, interjection or
  retraction; snippet: the session's first user prompt, never a compaction summary. At most one per session file.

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
PREFIXES = {"sudo", "env", "time", "command", "nohup", "exec"}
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


def finishing(words):
    """True when one simple command is a real `git commit` or `gh pr merge`: not a dry run, help or `--auto`."""
    while words and (words[0] in PREFIXES or re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*=.*", words[0])):
        words = words[options_end(words, 1, ()) if words[0] in PREFIXES else 1:]  # sudo, env, VAR=value ...
    if words[:1] == ["git"]:
        i = options_end(words, 1, GIT_VALUE_OPTIONS)
        args = words[i + 1:words.index("--")] if "--" in words[i + 1:] else words[i + 1:]
        return words[i:i + 1] == ["commit"] and not {"--dry-run", "--help", "-h"} & set(args)
    if words[:1] == ["gh"]:
        i = options_end(words, 1, {"-R", "--repo"})
        args = words[i + 2:words.index("--")] if "--" in words[i + 2:] else words[i + 2:]
        return words[i:i + 2] == ["pr", "merge"] and not {"--help", "-h", "--auto"} & set(args)
    return False


def finishes(command):
    """True when a shell line runs a real `git commit` or `gh pr merge` whose failure would fail the line.

    The transcript keeps one status per line, so a finish counts only when every operator after it is `&&`:
    after `;`, `||`, `|`, `&` or a new line, a later command decides the line's status.
    """
    commands, words = [], []
    for token in TOKEN.findall(command.replace("\\\n", " ")) + ["\n"]:
        if token in ("(", ")"):
            continue  # a subshell boundary neither ends nor masks a status
        if token in SEPARATORS:
            commands.append((words, token))
            words = []
        else:
            words.append(token)
    commands = [c for c in commands if c[0]]  # `a;` or a trailing new line ends the line, it adds no command
    for i, (words, _) in enumerate(commands):
        ops = [later for _, later in commands[i:]]  # the last one ends the line: `;`, a new line, or `&` for a list
        if finishing(words) and ops[-1] != "&" and all(later == "&&" for later in ops[:-1]):
            return True
    return False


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
