"""The usage reports the plugin's maintainer decides from: where skill calls come from (D7), guard asks per rule (D6),
what followed a skill call and how the vault is read (D30). Reads local transcripts, the guard's ask log and the names
of the vault's inbox files; prints counts only, never content, file names or paths."""
import glob
import json
import os
import re
import stat
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I leaves the script's directory off sys.path
import usage

USAGE = "usage: usage-report.py (--source | --asks | --outcomes [--all] | --vault <dir>) [<extra config dir> ...]"
MODES = ("--source", "--asks", "--outcomes")

# Claude Code's own commands run no skill: with --all they take no outcomes over from the skill before them.
BUILTINS = frozenset("add-dir agents background bashes branch btw bug cd chrome clear compact config context copy "
                     "cost desktop diff doctor effort exit export extra-usage fast feedback fork goal help hooks ide "
                     "import install-github-app install-slack-app login logout mcp memory model new output-style "
                     "permissions plan plugin privacy-settings release-notes reload-plugins remote-control rename "
                     "resume rewind sandbox setup-bedrock setup-vertex skills stats status statusline tasks "
                     "terminal-setup theme tui usage usage-credits vim web-setup".split())
CORRECTION = re.compile(r"(?i)^\W*(?:no|nie|nope|wrong|źle|zle)\b"
                        r"(?!\s+(?:problem|problemo|worries|need|ma\s+(?:problemu|sprawy|za\s+co)))")
# Records written under the user's role that the user did not type: they do not use up the next-prompt slot.
NOT_A_PROMPT = ("[Request interrupted by user", "This session is being continued from")
REVERT = re.compile(r"(?:^|[;&|(\n])\s*git(?:\s+-C\s+\S+)?\s+revert\b")
PR_CHECKS = re.compile(r"(?:^|[;&|(\n])\s*gh\s+pr\s+checks\b")
JSON_ROWS = re.compile(r"\[\s*\{")


def source(scan):
    stats = {}      # name -> [user, hook, model, nudged]
    col = {"user": 0, "hook": 1, "model": 2}
    for name, _, src in scan.calls.values():
        stats.setdefault(name, [0, 0, 0, 0])[col[src]] += 1
    for names, _ in scan.nudges.values():
        for n in names:
            stats.setdefault(n, [0, 0, 0, 0])[3] += 1
    return ["%s %d %d %d %d" % (n, *stats[n]) for n in sorted(stats)]


def json_states(text):
    """The `bucket` of each row of `gh pr checks --json name,bucket` output (after an "Exit code N" line too), or
    None when the text holds no such array."""
    found = JSON_ROWS.search(text)
    if not found:
        return None
    try:
        rows = json.JSONDecoder().raw_decode(text, found.start())[0]
    except ValueError:
        return None
    states = [r.get("bucket") if isinstance(r, dict) else None for r in rows]
    return states if all(isinstance(s, str) for s in states) else None


def checks_state(text):
    """`gh pr checks` output, the tab-separated table (name, status, elapsed, URL) or the JSON rows: `pending` while any
    check runs, `fail` when one failed or was cancelled, `pass` when every row passed or was skipped, None without rows.
    A check's name is never read, so `error-handling-tests` passing is a pass."""
    states = json_states(text)
    if states is None:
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
    return name if name and usage.SKILL_NAME.fullmatch(name) else None


def outcomes(roots, every, tally):
    """Per skill: the user's next prompt after its call starting with a correction (no, nie, wrong, źle; not "no
    problem"), `git revert` runs after it in the same transcript, and the first finished `gh pr checks` after each call
    (a pending one waits for the next): [corrected, reverts, first passed, first seen]. Context beside the call
    counts, never a target; records are keyed by uuid, so a resumed copy counts once."""
    stats, seen = {}, set()
    for root in roots:
        for path in usage.transcripts(root):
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
                    full = usage.typed_command(rec)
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
                        if (text is not None and not rec.get("isCompactSummary")
                                and not text.startswith(NOT_A_PROMPT)):
                            awaiting = False
                            if new and CORRECTION.match(text):
                                stats[current][0] += 1
    return ["%s %d %d %d/%d" % (n, s[0], s[1], s[2], s[3]) for n, s in sorted(stats.items())]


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
    uid = getattr(os, "getuid", lambda: None)()  # none on native Windows, where the guard keeps no per-user /tmp log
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
    """Per rule: asks in the last 30 days, asks ever, and the sessions they came from (`n/a` when no ask of the rule
    carries a session)."""
    since = usage.ago(day, 30)
    stats = {}      # rule -> [30d, ever, sessions]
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
                        if not (isinstance(e, dict) and isinstance(e.get("ts"), str)
                                and (e.get("rule") or e.get("reason"))):
                            continue
                        rule = re.sub(r"[\x00-\x1f\x7f-\x9f]", "?", str(e.get("rule") or e.get("reason")))
                        s = stats.setdefault(rule, [0, 0, set()])
                        s[0] += e["ts"][:10] >= since
                        s[1] += 1
                        if isinstance(e.get("session"), str):
                            s[2].add(e["session"])
            except OSError:
                continue
    return ["%s %d %d %s" % (r, s[0], s[1], len(s[2]) or "n/a") for r, s in sorted(stats.items())]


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
    if any(a.startswith("-") for a in extra) or len(modes) != 1 or (every and modes != ["--outcomes"]):
        print(USAGE, file=sys.stderr)
        return 2
    configs = [usage.config_dir()] + extra
    roots = [os.path.join(d, "projects") for d in configs]
    tally = [0, 0]
    if modes == ["--asks"]:
        lines = asks(configs, usage.today())
    elif modes == ["--outcomes"]:
        lines = outcomes(roots, every, tally)
    else:
        scan = usage.Scan(vault=vault).run(roots)
        lines = usage.vault_report(scan, usage.today(), vault) if vault else source(scan)
        tally = scan.tally
    for line in lines:
        print(line)
    usage.warn_format(tally, "usage-report.py")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
