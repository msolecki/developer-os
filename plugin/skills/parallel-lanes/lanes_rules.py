"""What a lanes.json may ask for: validate() and the rules on the commands a lane may run. lanes.py imports it; it opens
no file and runs nothing."""
import os
import re
import shlex

# Any other git command could take an output path; matches `/usr/bin/git` and `sh -c 'git ...'`, not `gitleaks`.
GIT_RULE = re.compile(r"(^|[^A-Za-z0-9_.-])git([^A-Za-z0-9_.-]|$)")
# What the allowed fast check and `git commit` run; a lane must not rewrite it and then run it unprompted.
DENY = ["Makefile", ".husky/**", ".githooks/**", ".claude/**"]
# First words that run a command or program text they are given (`find -exec`, `awk '...'`).
WRAPPERS = re.compile(r"env|xargs|exec|eval|command|builtin|nohup|sudo|doas|time|timeout|nice|watch|script|busybox"
                      r"|find|[gmn]?awk|nix-shell|parallel|setsid|strace|corepack|caffeinate|arch|stdbuf|direnv|unbuffer|chroot"
                      r"|ionice|taskset|numactl|runuser|su|flock|systemd-run|chrt|nsenter|unshare"
                      r"|cross-env|concurrently|nodemon|watchexec|dotenvx?|op|xvfb-run|ssh|source|\.")
# Allowed only with a script, module or package after it (`sh check.sh`, `python3 -m venv`), never with -c/-e.
INTERPRETERS = re.compile(r"(ba|z|da|k|mk|a|c|tc)?sh|fish|python[0-9.]*|pypy[0-9.]*|node(js)?|deno|bun|bunx|perl"
                          r"|ruby|php|lua(jit)?|osascript|pwsh|powershell|tclsh|wish|r|rscript|npx|pnpx|uvx|pipx"
                          r"|tsx|ts-node|zx|expect")
# Package managers that run an arbitrary package or binary through one of these subcommands.
RUNNER_SUBS = {"npm": {"exec", "x"}, "pnpm": {"exec", "dlx"}, "yarn": {"exec", "dlx"}, "bun": {"x", "run", "exec"},
               "uv": {"run", "tool"}, "pipx": {"run"}, "deno": {"run", "task", "x"}, "poetry": {"run"}, "pipenv": {"run"},
               "bundle": {"exec"}, "mise": {"x", "exec"}, "nix": {"develop", "run", "shell"}}
# Build tools that run whatever file they are pointed at (`make -f x.mk`, `go run x.go`): the rule names a target, after
# nothing but the options below.
TARGET_TOOLS = re.compile(r"g?make|just|go|cargo|gradlew?|mvnw?|docker|podman")
# Per build tool, the options that may come before its target: flags, and options whose value is a directory or module.
BUILD_FLAGS = {
    "make": {"-k", "--keep-going", "-s", "--silent", "-B", "--always-make"},
    "mvn": {"-B", "--batch-mode", "-q", "--quiet", "-o", "--offline", "-ntp", "--no-transfer-progress", "-U",
            "--update-snapshots", "-e", "--errors"},
    "gradle": {"--no-daemon", "--offline", "-q", "--quiet", "--info", "--stacktrace", "--continue", "--parallel",
               "--no-build-cache", "--console=plain"},
    "cargo": {"-q", "--quiet", "--offline", "--locked", "--frozen", "-v", "--verbose"},
}
BUILD_VALUES = {"make": ("-C", "--directory"), "go": ("-C",), "mvn": ("-pl", "--projects", "-T", "--threads")}
# Package managers whose `run` takes a script name of package.json.
SCRIPT_RUNNERS = {"npm", "pnpm", "yarn"}
# Runner options that take no value; any other option without `=` is read as taking the next word.
RUNNER_FLAGS = {"--", "-r", "--recursive", "-s", "--silent", "-q", "--quiet", "-v", "--verbose", "-W", "--if-present",
                "--workspaces", "--workspace-root", "--include-workspace-root", "--parallel", "--sequential", "--stream",
                "--aggregate-output", "--no-bail", "--offline", "--frozen", "--locked", "--frozen-lockfile",
                "--ignore-scripts", "--foreground-scripts", "--no-sync", "--no-project", "--no-cache", "--color",
                "--no-color"}
# Specifiers deno downloads and runs: a lane must name a local script.
REMOTE_SPECS = ("http:", "https:", "npm:", "jsr:")
# Interpreter subcommands that run program text, the equivalent of `node -e`.
EVAL_SUBS = {"deno": {"eval", "repl"}}
# Options that name a module or a test runner, so the program is not on the command line.
SAFE_OPTIONS = {"-m", "--test"}
REMEDY = "; put the command in a script and allow it as `sh <script>` or `node <script>`"
FILE_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit", "Read"}
LANE = r"[a-z0-9][a-z0-9-]*"
# A model alias (sonnet, opus) or a full model id; never a word that reads as an option.
MODEL = r"[a-z0-9][a-z0-9.\[\]-]*"


def number(value):
    # json.load accepts Infinity and NaN: an infinite budget would lift the cap the user approved.
    return isinstance(value, (int, float)) and not isinstance(value, bool) and value == value and abs(value) < 1e9


def strings(value):
    return isinstance(value, list) and all(isinstance(x, str) and x and not x.startswith("-") for x in value)


def runner_subs(words, i, subs):
    """Indexes where a runner subcommand may sit after the options from words[i]; an option may take a value (`npm -w x
    exec`: x is a value, though it is also a subcommand), so every reading is returned."""
    if i >= len(words):
        return []
    found = [i] if words[i] in subs else []
    if words[i].startswith("-"):
        found += runner_subs(words, i + 1, subs)
        if "=" not in words[i]:
            found += runner_subs(words, i + 2, subs)
    return found


def after_options(words, i, flags, values):
    """The index of the first word from words[i] that is none of the flags and no value option with a path inside the
    worktree. Any other option stops the walk: it could name a file to run (`make -f x.mk`)."""
    while i < len(words):
        option, eq, value = words[i].partition("=")
        if words[i] in flags:
            i += 1
        elif option in values:
            if not eq:
                value = words[i + 1] if i + 1 < len(words) else ""
            if not value or value.startswith(("/", "~", "$", "-")) or ".." in value.split("/"):
                break
            i += 1 if eq else 2
        else:
            break
    return i


def lacks_target(words):
    """True when a build tool's rule names no target or subcommand after the options that run no file of their own, or
    `go run`, `docker run`, `docker exec` or `docker compose` names none after it."""
    def named(i):
        return len(words) > i and not words[i].startswith(("-", ":", "+"))

    first = os.path.basename(words[0]).lower()
    tool = {"gmake": "make", "gradlew": "gradle", "mvnw": "mvn"}.get(first, first)
    if tool == "make":
        words = re.sub(r"(?<!\S)(?:-j ?\d*|--jobs(?:=\d+)?)(?!\S)", " ", " ".join(words)).split()
    at = 1
    while tool == "cargo" and len(words) > at and words[at].startswith("+"):
        at += 1
    at = after_options(words, at, BUILD_FLAGS.get(tool, ()), BUILD_VALUES.get(tool, ()))
    if not named(at):
        return True
    if tool == "go" or tool == "cargo" and at > 1:
        return words[at] == "run" and not named(at + 1)
    if tool in ("docker", "podman"):
        if words[at] == "compose":
            sub = after_options(words, at + 1, (), ("-f", "--file"))
            if sub > at + 1:  # after `-f <file>` only a named service's run or exec, not `up` of whatever the file holds
                return not (named(sub) and words[sub] in ("run", "exec") and named(sub + 1))
            return not named(sub) or words[sub] in ("run", "exec") and not named(sub + 1)
        if words[at] == "container":
            return not named(at + 1) or words[at + 1] in ("run", "exec") and not named(at + 2)
        return words[at] in ("run", "exec") and not named(at + 1)
    return False


def target_at(runner, words, i):
    """The index of the first word from words[i] that is no option and no option's value; len(words) or more when there
    is none, so the rule names no subcommand or script."""
    flags = RUNNER_FLAGS | {"-w"} if runner == "pnpm" else RUNNER_FLAGS  # `-w` takes a workspace's name in npm
    while i < len(words) and words[i].startswith("-"):
        i += 1 if "=" in words[i] or words[i] in flags else 2
    return i


def opens_any_command(command):
    """True when a command prefix lets its rule run any command: a shell, a wrapper, an interpreter without a script, or
    a build tool or `npm run` without a target."""
    # Quotes and backslashes join a word for the shell (`s''h` is `sh`), so they are removed, not read as a space.
    words = re.sub(r"['\"\\]", "", command).split()
    if not words or words[0] in ("*", ":*") or any("*" in w for w in words):
        return True  # a `*` in any word opens the rule past what the user read

    first = os.path.basename(words[0]).lower()
    if WRAPPERS.fullmatch(first) or "=" in words[0]:
        return True
    if TARGET_TOOLS.fullmatch(first):
        return lacks_target(words)
    if first in RUNNER_SUBS:
        if len(words) < 2 or words[1].startswith(":") or "*" in words[1]:
            return True  # `npm:*` alone or `pnpm *:*` (any subcommand)
        at = target_at(first, words, 1)
        if first == "yarn" and words[at:at + 1] == ["workspace"]:
            at = target_at(first, words, at + 2)  # `yarn workspace <name>` is itself a runner
        if at >= len(words):
            return True  # `npm -w web:*`, `pnpm -r:*`: options and their values name no subcommand or script
        if first in SCRIPT_RUNNERS and any(target_at(first, words, sub + 1) >= len(words)
                                           for sub in runner_subs(words, 1, {"run", "run-script"})):
            return True  # `npm run:*`: any script of package.json
        for sub in runner_subs(words, 1, RUNNER_SUBS[first]):
            tail = words[sub + 1:]
            if words[sub] == "tool":
                plain = [i for i, w in enumerate(tail) if not w.startswith("-")]
                if not plain:
                    return True  # `uv tool:*` covers `uv tool run <anything>`
                if tail[plain[0]] != "run":
                    continue  # only `uv tool run` runs a package
                tail = tail[plain[0] + 1:]
            rest = [w for w in tail if not w.startswith("-")]
            if first == "deno" and any("://" in w or w.lower().startswith(REMOTE_SPECS) for w in rest):
                return True  # deno fetches and runs a URL, `npm:` or `jsr:` specifier
            if not rest:
                return True  # `pnpm exec:*`, `pnpm -r exec:*`, `deno run -A:*`: no package or script after it
            if (first, words[sub]) in (("bun", "exec"), ("nix", "run")):
                return True  # `bun exec` is a shell; `nix run <flake ref>` names its program in the ref
            if first in ("npm", "pnpm", "yarn") and words[sub] in ("exec", "x", "dlx"):
                head = tail[:tail.index("--")] if "--" in tail else tail
                if head and head[0].startswith("-") and any(w in ("-c", "--call", "--shell-mode")
                                                            or w.startswith("--call=") for w in head):
                    return True  # `npm exec -c '<command>'` runs a shell command line
            # An option may take a value (`uv run --with x sh`: x is a value, sh the program), so after an option every
            # word may be the program; so may every word of nix and mise (`nix develop .#x -c sh`) and the one after `--`.
            everywhere = first in ("nix", "mise") or tail[0].startswith("-") and tail[0] != "--"
            for j, w in enumerate(tail):
                if w.startswith("-") or not (everywhere or j == tail.index(rest[0]) or tail[j - 1] == "--"):
                    continue
                if opens_any_command(" ".join(tail[j:])):
                    return True  # `pnpm exec sh`, `uv run python -c`: the runner starts a shell or code of its own
    if not INTERPRETERS.fullmatch(first):
        return False
    if len(words) < 2 or words[1].startswith((":", "*")):
        return True
    if words[1] in EVAL_SUBS.get(first, ()):
        return True  # `deno eval '<code>'`, `deno repl`: the interpreter's -e
    if words[1] in SAFE_OPTIONS:
        return words[1] == "-m" and (len(words) < 3 or words[2].startswith(("-", ":", "*")))
    return words[1].startswith("-")


def every_command(prefix):
    """True for a prefix that is empty or only `*`: its rule is bare Bash, refused also where the screen is off."""
    return not prefix.strip("*: \t'\"\\")


def rule_problem(rule, screen=True):
    """Returns why an `allow` rule may not reach a lane, or None. One tool rule, no wildcard Bash, no path outside."""
    m = re.fullmatch(r"([A-Za-z_]+)(?:\(([^(),\n]+)\))?", rule)
    if not m:
        return "is not a single tool rule such as Bash(node check.mjs:*)"
    tool, inner = m.group(1), m.group(2)
    if tool == "Bash":
        if inner is None:
            return "allows every Bash command; name a command prefix such as Bash(node check.mjs:*)"
        prefix = inner[:-2] if inner.endswith(":*") else inner
        if not screen and every_command(prefix):
            return "allows every Bash command; name a command prefix such as Bash(node check.mjs:*)"
        if screen and opens_any_command(prefix):
            return "allows a shell, wrapper, interpreter or package runner that can run any command" + REMEDY
    if tool in FILE_TOOLS and inner is not None:
        path = inner.strip()
        if path.startswith(("/", "~", "$")) or ".." in path.split("/"):
            return "names a path outside the lane's worktree"
    return None


def shell_operator(command):
    """The first token made only of ; & | < > (`&&`, `>>`, `2>&1`'s `>&`), or None. The check runs without a shell, so
    it would reach the first command as an argument; punctuation_chars splits `a&&b` and `a;` as a shell would."""
    lex = shlex.shlex(command, posix=True, punctuation_chars=";&|<>")
    lex.whitespace_split = True
    lex.commenters = ""  # shlex would read a mid-word `#` as a comment and hide what follows
    try:
        for token in lex:
            if re.fullmatch(r"[;&|<>]+", token):
                return token
    except ValueError:
        return None  # an unbalanced quote is reported by the caller, or is no operator
    return None


def needs_shell(command):
    """Why a check cannot run without a shell although it is one command, with the way out, or None: an assignment before
    the program, or a `*` or `?` outside quotes, which reaches the program as it is written. A `[` is no glob here: it is
    the test command (`[ -f x ]`) or part of a file name (`app/[id]/page.tsx`)."""
    if "=" in shlex.split(command)[0]:
        return "starts with a variable assignment, and it runs without a shell; put the command in a script"
    # What a shell reads literally: an escaped character, a single-quoted and a double-quoted string.
    bare = re.sub(r"\\.|'[^']*'|\"(?:[^\"\\]|\\.)*\"", "", command)
    if re.search(r"[*?]", bare):
        return ("holds an unquoted glob, and it runs without a shell; quote the glob when the program expands it itself, or"
                " put the command in a script")
    return None


def command_problems(name, key, command, screen=True):
    """fast_check becomes a Bash rule, where `)` or `,` would open another; check runs without a shell, and integrate runs
    it itself, so no lane is granted it and the rule on commands that run anything does not apply to it."""
    if not (isinstance(command, str) and command.strip() and not re.search(r"[\x00-\x1f\x7f(),]", command)):
        return ["%s: %s is not a one-line command without ( ) , or control characters" % (name, key)]
    if GIT_RULE.search(command):
        return ["%s: %s runs git; a lane gets only git status, add and commit" % (name, key)]
    if key == "check":
        try:
            shlex.split(command)
        except ValueError as e:
            return ["%s: check is not a valid command line: %s" % (name, e)]
    if shell_operator(command):
        if key == "check":
            return ["%s: check holds the shell operator %s, which runs no second command; put the commands in a script"
                    % (name, shell_operator(command))]
        return ["%s: fast_check holds the shell operator %s, which would let the Bash rule cover a second command; "
                "put the commands in a script and allow it as `sh <script>`" % (name, shell_operator(command))]
    if key == "check" and screen and needs_shell(command):
        return ["%s: check %s" % (name, needs_shell(command))]
    if key != "check" and not screen and every_command(command):
        return ["%s: %s allows every Bash command; name a command" % (name, key)]
    if key != "check" and screen and opens_any_command(command):
        return ["%s: %s starts with a shell, wrapper, interpreter or package runner that can run any command%s"
                % (name, key, REMEDY)]
    return []


def validate(cfg, screen=True):
    """Returns the reasons lanes.json cannot be launched; an empty list when it can. screen=False, for resume and
    integrate, skips the rule on commands that run anything: the launch applied the one of its version."""
    if not isinstance(cfg, dict):
        return ["lanes.json: not an object"]
    errors = ["lanes.json: unknown key %s" % k for k in sorted(set(cfg) - {"root", "base", "trusted", "max_turns", "manifests",
                                                                                     "lanes"})]
    if not isinstance(cfg.get("trusted", False), bool):
        errors.append("lanes.json: trusted is not true or false (step 1's decision; without it the repository is not trusted)")
    root = cfg.get("root")
    if not (isinstance(root, str) and os.path.isabs(root) and os.path.isdir(root)):
        errors.append("lanes.json: root is not an absolute path to a directory")
    if not (isinstance(cfg.get("base"), str) and re.fullmatch(r"[0-9a-f]{40,64}", cfg["base"])):
        errors.append("lanes.json: base is not a full commit id (git rev-parse <base>)")
    if not (number(cfg.get("max_turns")) and int(cfg["max_turns"]) == cfg["max_turns"] and cfg["max_turns"] > 0):
        errors.append("lanes.json: max_turns is not a positive whole number")
    if not strings(cfg.get("manifests")):
        errors.append("lanes.json: manifests is not a list of paths (the package manifest; [] when there is none)")
    lanes = cfg.get("lanes")
    if not (isinstance(lanes, list) and lanes):
        return errors + ["lanes.json: lanes is not a list with at least one lane"]
    seen = set()
    for lane in lanes:
        name = lane.get("name") if isinstance(lane, dict) else None
        if not (isinstance(name, str) and re.fullmatch(LANE, name)):
            errors.append("lanes.json: a lane's name is not [a-z0-9-]: %r" % (name,))
            continue
        if name in seen:
            errors.append("%s: named twice" % name)
        seen.add(name)
        errors += ["%s: unknown key %s" % (name, k)
                   for k in sorted(set(lane) - {"name", "budget_usd", "model", "fast_check", "check", "allow",
                                                "drop_deny", "owns"})]
        if not (number(lane.get("budget_usd")) and lane["budget_usd"] > 0):
            errors.append("%s: budget_usd is required: a positive number of US dollars, there is no default" % name)
        if "model" in lane and not (isinstance(lane["model"], str) and re.fullmatch(MODEL, lane["model"])):
            errors.append("%s: model is not a model alias or id such as sonnet or claude-sonnet-5-6" % name)
        errors += command_problems(name, "fast_check", lane.get("fast_check"), screen)
        if "check" in lane:
            errors += command_problems(name, "check", lane["check"], screen)
        allow = lane.get("allow", [])
        if not strings(allow) or any(re.search(r"[\x00-\x1f\x7f]", x) for x in allow):
            errors.append("%s: allow is not a list of single tool rules such as Bash(node check.mjs:*)" % name)
        elif any(GIT_RULE.search(x) for x in allow):
            errors.append("%s: allow names a git command; a lane gets only git status, add and commit" % name)
        else:
            errors += ["%s: allow entry %s %s" % (name, x, rule_problem(x, screen)) for x in allow if rule_problem(x, screen)]
        owns = lane.get("owns", [])
        if not strings(owns) or any(p.startswith(("/", "~")) or ".." in p.split("/")
                                    or re.search(r"[*?\[]", p[:-3] if p.endswith("/**") else p) for p in owns):
            errors.append("%s: owns is not a list of paths inside the worktree (a file, or a directory as src or src/**)" % name)
        drop = lane.get("drop_deny", [])
        known = DENY + (cfg["manifests"] if strings(cfg.get("manifests")) else [])
        if not (strings(drop) and all(p in known for p in drop)):
            errors.append("%s: drop_deny names a path outside the deny list (%s)" % (name, ", ".join(known)))
    return errors
