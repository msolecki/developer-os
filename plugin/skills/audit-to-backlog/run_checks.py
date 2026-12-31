"""Runs the Checks the audit workflow returned, one line per entry: <id> TAB <status> TAB <detail>; exit 2 on bad input.

The input is the workflow's `checks` (or an object holding it): [{id, commands, verdict?, unrun?}]. commands[0] is the
entry's own Check, the rest belong to findings merged into it. The workflow screened every command; this script adds what
needs the repository: a script a command runs must be tracked, and named with --read once the session has read it. A done
line ends with the entry's verifier verdict, which decides whether the session keeps the item.
"""
import json
import os
import re
import shlex
import subprocess
import sys

USAGE = "usage: run_checks.py <checks.json> [--root <repository>] [--read <script>]... [--timeout <seconds>]"
RUNNERS = ("sh", "node", "python3")
PLAIN_PATH = re.compile(r"[A-Za-z0-9._/-]+\Z")
STATUSES = ("done", "red", "broken", "rewrite", "timeout", "unread", "blocked")
VERDICTS = ("CONFIRMED", "UNDECIDED", "REFUTED", "NONE")


def reads_a_variable(words):
    """Whether a test or [ among the words of a command has -v or -R before the next separator."""
    inside = False
    for word in words:
        if re.match(r"[();<>|&]+$", word):
            inside = False
        elif word in ("test", "["):
            inside = True
        elif inside and word in ("-v", "-R"):
            return True
    return False


def scripts(command):
    """The paths the command hands to sh, node or python3; ValueError when it does not parse or a path is not plain."""
    if re.search(r"[\x00-\x08\x0a-\x1f\x7f]", command):
        raise ValueError("it holds a control character")
    lex = shlex.shlex(command, posix=True, punctuation_chars=True)
    lex.whitespace_split = True
    lex.commenters = ""
    found, start, runner = [], True, False
    try:
        words = list(lex)
    except ValueError:
        raise ValueError("it does not parse as a shell command")
    # test -v expands an array subscript a second time, and quotes hide the `$(` from the workflow's screen. The whole
    # command is searched for one, since a quoted `;` or `(` makes the end of the test unknown here.
    if {"test", "["} & set(words) and (any("[" in w and re.search(r"\$[({\[]|`", w) for w in words)
                                       or reads_a_variable(words)):
        raise ValueError("it uses test in a way that may run a command")
    # shlex hands over a quoted `;` like a real one, so a runner that meets a separator before a path is refused: the
    # shell may read that separator as the script's name.
    for word in words + [";"]:
        if word == "!" or re.match(r"[();<>|&]+$", word):
            if runner:
                raise ValueError("it runs a program without a plain script path")
            start = True
        elif runner:
            if not word.startswith("-"):
                if not PLAIN_PATH.match(word) or word.startswith("/") or ".." in word.split("/"):
                    raise ValueError("its script path is not a plain path inside the repository")
                found.append(word)
                runner = False
        else:
            runner = start and word in RUNNERS
            start = False
    return found


def tracked(root, path):
    # A directory also matches by the files it holds, so the listing must be the path itself.
    p = subprocess.run(["git", "-C", root, "ls-files", "-z", "--", path], stdout=subprocess.PIPE,
                       stderr=subprocess.DEVNULL, encoding="utf-8", errors="replace")
    return p.stdout == os.path.normpath(path) + "\0" and os.path.isfile(os.path.join(root, path))


def held(root, command, read):
    """(status, detail) when the command must not run: blocked or unread; None when it may."""
    try:
        paths = scripts(command)
    except ValueError as e:
        return "blocked", str(e)
    for path in paths:
        if not tracked(root, path):
            return "blocked", "%s is not a file tracked by git" % path
    unread = [p for p in paths if os.path.normpath(p) not in read]
    return ("unread", ", ".join(unread)) if unread else None


def run(root, command, limit):
    """(status, detail) of one command; status is done, red, broken or timeout."""
    # A session of its own, so a timeout also ends what the command started.
    p = subprocess.Popen(["sh", "-c", command], cwd=root, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
    try:
        code = p.wait(timeout=limit)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(p.pid, 9)
        except OSError:  # the group ended by itself between the limit and the kill
            pass
        p.wait()
        return "timeout", "over %d s" % limit
    if code in (126, 127) or (code == 2 and re.search(r"(^|[\s|;&(])(grep|rg)\s", command)):
        return "broken", "exit %d" % code
    return ("red" if code else "done"), "exit %d" % code


def judge(entry, hold, runner):
    """An entry is done only when its own Check and those of every finding merged into it exit 0."""
    stops = [hold(c) for c in entry["commands"]]
    unread = [s[1] for s in stops if s and s[0] == "unread"]
    if unread:  # before anything runs, so the entry can be run whole once the scripts are read
        return "unread", ", ".join(unread)
    status, detail = stops[0] or runner(entry["commands"][0])
    if status != "done":
        return status, detail
    for command, stop in zip(entry["commands"][1:], stops[1:]):
        other, why = stop or runner(command)
        if other in ("blocked", "timeout"):
            return other, "the Check of a finding merged into it: %s" % why
        if other != "done":
            return "rewrite", "its own Check exits 0, the Check of a finding merged into it does not (%s)" % why
    if entry.get("unrun"):
        return "blocked", "its own Check exits 0, a finding merged into it has a Check that was not run: " + \
            ", ".join(entry["unrun"])
    return status, detail


def load(path):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    entries = data.get("checks") if isinstance(data, dict) else data
    if not isinstance(entries, list):
        raise ValueError("no list of checks")
    seen = set()
    for e in entries:
        if not isinstance(e, dict) or not isinstance(e.get("id"), str) or not e["id"]:
            raise ValueError("an entry without an id")
        commands, unrun = e.get("commands"), e.get("unrun", [])
        if not isinstance(commands, list) or not commands or not all(isinstance(c, str) and c.strip() for c in commands):
            raise ValueError("%s: no commands" % e["id"])
        if not isinstance(unrun, list) or not all(isinstance(u, str) for u in unrun):
            raise ValueError("%s: unrun is not a list of ids" % e["id"])
        if "verdict" in e and e["verdict"] not in VERDICTS:
            raise ValueError("%s: unknown verdict" % e["id"])
        if e["id"] in seen:
            raise ValueError("%s: listed twice" % e["id"])
        seen.add(e["id"])
    return entries


def main(argv):
    source, root, read, limit = None, ".", set(), 120
    i = 0
    while i < len(argv):
        a = argv[i]
        value = argv[i + 1] if i + 1 < len(argv) else None
        if a in ("--root", "--read", "--timeout") and value:
            if a == "--root":
                root = value
            elif a == "--read":
                read.add(os.path.normpath(value))
            elif value.isdigit() and int(value) > 0:
                limit = int(value)
            else:
                print(USAGE, file=sys.stderr)
                return 2
            i += 2
            continue
        if a.startswith("-") or source:
            print(USAGE, file=sys.stderr)
            return 2
        source = a
        i += 1
    if not source:
        print(USAGE, file=sys.stderr)
        return 2
    try:
        entries = load(source)
        root = os.path.realpath(root)
        top = subprocess.run(["git", "-C", root, "rev-parse", "--show-toplevel"], stdout=subprocess.PIPE,
                             stderr=subprocess.DEVNULL, encoding="utf-8", errors="replace")
        if top.returncode != 0 or os.path.realpath(top.stdout.rstrip("\n")) != root:
            raise ValueError("%s is not the top directory of a git repository" % root)
    except (OSError, ValueError) as e:
        print("run_checks: %s" % e, file=sys.stderr)
        return 2

    ran = 0

    def runner(command):
        nonlocal ran
        ran += 1
        return run(root, command, limit)

    counts = dict.fromkeys(STATUSES, 0)
    for e in entries:
        status, detail = judge(e, lambda c: held(root, c, read), runner)
        counts[status] += 1
        if status == "done" and "verdict" in e:
            detail += ", verdict " + e["verdict"]
        print("%s\t%s\t%s" % (e["id"], status, detail), flush=True)
    print("ran %d commands for %d entries: %s" % (
        ran, len(entries), ", ".join("%d %s" % (counts[s], s) for s in STATUSES if counts[s]) or "none"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
