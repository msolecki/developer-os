#!/usr/bin/env python3
"""Prints `<ok|missing|warn> <name>: <detail>` per thing developer-os needs; read-only, always exits 0."""
import calendar
import json
import os
import re
import stat
import subprocess
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _uid

PYTHON_MIN = (3, 8)
GIT_MIN = (2, 38)
GH_MIN = (2, 50)  # the first gh with `gh pr checks --json` (cli/cli#9079)
CLAUDE_MIN = (2, 1, 353)  # the Claude Code release CI installs (scripts/claude-code/package.json; the Tool versions stage)
NO_VAULT = ("warn", "not configured")
MAX_SCAN, SCAN_SECONDS = 3000, 1.5  # the promoted-note scan of the vault stops here
SKIP_DIRS = {"_inbox", "_archive", "templates", "_views", "_reports"}
SF_DATALESS = 0x40000000  # macOS st_flags bit of a file whose content is still in the cloud


TIMED_OUT = "timeout"  # run()'s exit code for a command that did not finish in time


def head(path, size):
    with open(path, "rb") as f:
        return f.read(size).decode("utf-8", "replace")


def run(args, timeout=5):
    """(exit code, first output line) of a command found on PATH; (None, "") when it cannot be run."""
    try:
        p = subprocess.run(args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           timeout=timeout)
    except subprocess.TimeoutExpired:
        return TIMED_OUT, ""
    except (OSError, ValueError, subprocess.SubprocessError):
        return None, ""
    lines = p.stdout.decode("utf-8", "replace").strip().splitlines()
    return p.returncode, (lines[0].strip()[:120] if lines else "")


def version(text):
    m = re.search(r"\d+(?:\.\d+)+", text)
    return m.group(0) if m else ""


def tool(name, minimum=None, why=""):
    code, first = run([name, "--version"])
    if code == TIMED_OUT:
        return "warn", "timed out after 5s"
    if code != 0:
        return "missing", "not found on PATH" if code is None else "`%s --version` failed" % name
    v = version(first)
    if minimum and v and tuple(int(x) for x in v.split(".")[:len(minimum)]) < minimum:
        return "warn", "%s, older than %s%s" % (v, ".".join(str(x) for x in minimum), why)
    return "ok", v or first or "found"


def settings(config):
    """The user-level settings.json as a dict; None when it is missing or not a JSON object."""
    try:
        data = json.loads(head(os.path.join(config, "settings.json"), 1 << 20))
    except (OSError, ValueError):
        return None
    return data if isinstance(data, dict) else None


def option(config):
    # D5, as in hooks/notices.py: not CLAUDE_PLUGIN_OPTION_BRAIN_VAULT, which a project's `env` block could set.
    try:
        configs = json.loads(head(os.path.join(config, "settings.json"), 1 << 20)).get("pluginConfigs") or {}
        for key, entry in configs.items():
            options = entry.get("options")
            if key.split("@")[0] == "developer-os" and isinstance(options, dict) and "brain_vault" in options:
                v = options["brain_vault"]
                return v.strip() if isinstance(v, str) else ""
    except (OSError, ValueError, AttributeError):
        pass  # a missing or malformed settings.json means the option is unset
    return ""


def resolve(config):
    """(the configured vault path, expanded; "" when none, where it was named)."""
    v, source = option(config), "brain_vault option in settings.json"
    if not v:
        source = "Brain vault: line in CLAUDE.md"
        try:
            m = re.search(r"^Brain vault:[ \t]*(\S.*?)[ \t\r]*$", head(os.path.join(config, "CLAUDE.md"), 65536), re.M)
        except OSError:
            m = None
        v = m.group(1) if m else ""
    return (os.path.expanduser(v) if v else ""), source


def vault(config):
    v, source = resolve(config)
    if not v:
        return NO_VAULT
    shown = re.sub(r"[^\x20-\x7e]", "?", v)[:200]
    if os.path.isabs(v) and os.path.isdir(v) and os.access(v, os.R_OK | os.X_OK):
        return "ok", "%s (%s)" % (shown, source)
    return "missing", "%s is not a readable directory (%s)" % (shown, source)


def hook_errors(data, now):
    """Hook crashes of the last 7 days from _devos.crashed()'s errors.jsonl; one count per hook, class and file:line."""
    uid = _uid.uid()  # none on native Windows, where no owner is checked
    if not data:
        data = "%s/developer-os-%s" % (os.environ.get("TMPDIR") or "/tmp", "nouid" if uid is None else uid)
    try:
        # As the hooks write it: a directory of this user's own, not a symlink, so a shared /tmp cannot plant a log.
        st = os.lstat(data)
        if not stat.S_ISDIR(st.st_mode) or (uid is not None and st.st_uid != uid):
            return "ok", "no crash log"
    except OSError:
        return "ok", "no crash log"
    counts = {}
    for name in ("errors.jsonl.1", "errors.jsonl"):
        path = os.path.join(data, name)
        try:
            if not stat.S_ISREG(os.lstat(path).st_mode):
                continue
            text = head(path, 1 << 17)
        except OSError:
            continue
        for raw in text.splitlines():
            try:
                e = json.loads(raw)
                age = now - calendar.timegm(time.strptime(e["ts"], "%Y-%m-%dT%H:%M:%SZ"))
            except (ValueError, KeyError, TypeError, OverflowError):
                continue
            if 0 <= age <= 7 * 86400:
                key = tuple(re.sub(r"[^A-Za-z0-9_.:-]", "?", str(e.get(k, "?")))[:60] for k in ("hook", "error", "at"))
                counts[key] = counts.get(key, 0) + 1
    if not counts:
        return "ok", "no crash logged in the last 7 days"
    shown = "; ".join("%s %s at %s x%d" % (k + (n,)) for k, n in sorted(counts.items(), key=lambda i: -i[1])[:5])
    return "warn", re.sub(r"[^\x20-\x7e]", "?", shown)[:300]


def shipped():
    """The file names of the notes the plugin's vault-template ships: a sample is no promoted note."""
    root = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "vault-template")
    return {n for _, _, files in os.walk(root) for n in files if n.endswith(".md")}


def promoted(path):
    """An active note outside _inbox/ that the template did not ship; bounded, so a cloud vault cannot stall it."""
    samples, end, seen = shipped(), time.monotonic() + SCAN_SECONDS, 0
    for root, dirs, files in os.walk(path):
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS and not d.startswith("."))
        for name in sorted(files):
            if time.monotonic() > end:
                return False
            if not name.endswith(".md"):
                continue  # an attachment is no note and does not use up the file limit
            seen += 1
            if seen > MAX_SCAN:
                return False
            if name in samples or (root == path and name == "README.md"):
                continue
            full = os.path.join(root, name)
            try:
                st = os.lstat(full)
                if not stat.S_ISREG(st.st_mode) or getattr(st, "st_flags", 0) & SF_DATALESS:
                    continue  # a link, a FIFO, or a cloud placeholder that would download on open
                m = re.match(r"---[ \t]*\r?\n(.*?)^---[ \t]*\r?$", head(full, 4096), re.M | re.S)
            except OSError:
                continue
            if m and re.search(r"^status:[ \t]*[\"']?active[\"']?[ \t]*\r?$", m.group(1), re.M | re.I):
                return True
    return False


def auto_memory(config, vault_path):
    # The vault is optional: without one, auto memory is no second store beside it, so nothing to warn about.
    if vault_path is None:
        return "ok", "not checked, no vault configured"
    if os.environ.get("CLAUDE_CODE_DISABLE_AUTO_MEMORY") == "1":
        return "ok", "off (CLAUDE_CODE_DISABLE_AUTO_MEMORY=1)"
    data = settings(config)
    if data is not None and data.get("autoMemoryEnabled") is False:
        return "ok", "false"
    # The advice waits until the vault can take over: a configured vault without a promoted note holds nothing yet.
    if not (os.path.isdir(vault_path) and promoted(vault_path)):
        return "ok", "on; advice held back, no promoted note in the vault yet (an active note outside _inbox/)"
    if data is None:
        return "warn", "no valid user-level settings.json, so auto memory is on"
    return "warn", "true" if data.get("autoMemoryEnabled") is True else "not set, so auto memory is on"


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


def main():
    config, ignored = os.environ.get("CLAUDE_CONFIG_DIR"), ""
    if config and in_repo(config):
        config, ignored = "", "; CLAUDE_CONFIG_DIR inside the repository is ignored, as the hooks do"
    config = config or os.path.expanduser("~/.claude")
    out = []
    if sys.platform == "win32":
        out.append(("platform", "warn", "native Windows is not supported (the hooks need a POSIX shell and a user id); "
                                        "run Claude Code in WSL"))
    out += [("python3",) + tool("python3", PYTHON_MIN, "; the hooks other than the core rules do not run"),
            ("rg",) + tool("rg"),
            ("jq",) + tool("jq")]
    gh = tool("gh", GH_MIN, "; merge-when-green reads `gh pr checks --json`")
    out.append(("gh",) + gh)
    if gh[0] != "missing" and not gh[1].startswith("timed out"):  # an old gh still has a login
        code, first = run(["gh", "auth", "status"], timeout=10)
        if code == TIMED_OUT:
            out.append(("gh auth", "warn", "no answer within 10 s"))
        else:
            out.append(("gh auth", "ok", "logged in") if code == 0 else ("gh auth", "warn", first or "not logged in"))
    out.append(("git",) + tool("git", GIT_MIN, "; a conflict preview needs `git merge-tree --write-tree`"))
    v = vault(config)
    out.append(("vault", v[0], v[1] + ignored))
    out.append(("autoMemoryEnabled",) + auto_memory(config, resolve(config)[0] or None))
    out.append(("claude",) + tool("claude", CLAUDE_MIN, "; CI tests developer-os on that release"))
    args = sys.argv[1:]
    data = args[args.index("--data") + 1] if "--data" in args[:-1] else ""
    literal = data.startswith("${")  # the skill's ${CLAUDE_PLUGIN_DATA} was not substituted: it names no directory
    data = os.environ.get("CLAUDE_PLUGIN_DATA", "") if literal or not data else data
    if literal and (not data or data.startswith("${")):
        # The TMPDIR fallback would read a directory the hooks do not log to and report "no crash log" falsely.
        out.append(("hook errors", "warn", "unknown: --data reads as a literal ${...} and CLAUDE_PLUGIN_DATA is not "
                                           "set, so the plugin data directory and its crash log are unknown"))
    else:
        out.append(("hook errors",) + hook_errors(data, time.time()))
    for name, status, detail in out:
        print("%s %s: %s" % (status, name, detail))
    return 0


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print("warn setup-check: stopped early (%s)" % type(e).__name__)
    sys.exit(0)
