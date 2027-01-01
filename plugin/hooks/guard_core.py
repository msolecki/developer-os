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
leading assignment), core.hooksPath set by git (`-c`, a `git config` write) or a GIT_CONFIG_* variable (a read
or a mention passes), a git config key that makes git run a program
(core.fsmonitor, core.sshCommand, ... : gitconfig_exec()), and before a
command that destroys uncommitted or untracked work: `rm` with both a recursive and a force flag,
`git reset --hard`, `git clean -f` (not a dry run), `git checkout -f`, `git switch --discard-changes`,
`git worktree remove --force`, `git rm -f`, `git stash drop`/`clear`, `git read-tree --reset -u`,
`git checkout-index -f`, `find -delete`, and `git checkout` or `git restore` of `.`, `:/` or `*` (an unstage-only restore passes),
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
shares the stash). A delegate (a subagent, or any session whose worktree is `<root>/.worktrees/<name>` or a
parallel-lanes lane in `<root>/.worktrees/<run>/<lane>`, the run's `_integrate` aside) asks before `git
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
file:line only), and DEVELOPER_OS_HOOK_TRACE=1 prints the traceback; so is a check that safe() skips, unless it
raised an OSError.

Inside the read-only agents (code-reviewer, database-reviewer, dependency-upgrader, infra-reviewer,
performance-engineer, scout, security-auditor; `agent_type` is `developer-os:<name>`) a Bash call also asks when it writes: a
file-changing binary (unless every path it writes is in a temp directory, TEMP plus the session's own `$TMPDIR`:
session_temp(); `patch` always) or `sed -i` in command
position, a git command in command position that changes state or writes an output file, `gh pr checkout`, a formatter or test run that rewrites files
(`--write`, `--fix`, `--update-snapshots`, `-u` next to a test runner), or a redirect to anything but
`/dev/null`, the standard streams or a temp directory. A redirect inside quotes (`awk '$1>3'`,
`grep "<a>" f`, `python3 -c "print(1>2)"`) is not one, unless the shell runs the quoted text
(`sh -c '...'`, `eval "..."`, `trap '...'`, `"$(...)"`: RunText). `chmod`, `chown` and `chgrp` write too. A read-only agent's Bash call
also asks when it sends data off the machine or acts on GitHub (egress()): a `gh` subcommand other than a read
(`view`, `list`, `diff`, `status`, `checks`, `search`, ...), a `gh api` request other than GET or with `--input`, a
`gh api graphql` mutation, curl with a body, form, upload or non-GET method, a curl or wget download into the tree,
`nc`, `scp`, `rsync`, `ssh` and the other NET_SEND commands, `git send-email`, or a curl or wget URL that leaks().

Inside the writer agents (docs-writer, implementer, qa-expert: WRITERS) a Bash call asks on what moves HEAD, changes
the index, the working tree or refs, or rewrites files through a tool (rewrites(): a git write, `gh pr checkout`,
FIX_FLAGS); implementer's `git add` of explicit paths and `git commit` without `-a` pass (WRITER_GIT, whole_tree()).
It also asks when it sends data off the machine or acts on GitHub (egress(); a download into the tree is no send).
Their Edit, Write, MultiEdit or NotebookEdit, and a Bash redirect (writer_redirects()), ask outside their role
(out_of_scope()): docs-writer outside documentation or on CLAUDE.md or AGENTS.md, qa-expert outside tests, implementer
on CLAUDE.md or AGENTS.md. Their writes by operand (`tee`, `sed -i`, `cp`, a download) pass.

A `git commit` that passes every check gets no decision, only a short `additionalContext` (COMMIT) pointing back to
the core rule on the fast check, which fades in a long session; the rule's text is not repeated.

Quotes are stripped before matching, so `sh -c "pnpm add zod"` asks. Install and push words count in command
position (scan()), so a mention such as `grep -rn "npm install" docs` or `echo "pnpm add zod"` passes, unless the
line holds a shell, an interpreter, a remote or another command that may run text as code (feeds(): `echo "pnpm add
zod" | sh`, `ssh host "npm i x"`), where every word counts. A newline inside quotes does not end a command (joined()).
Text the shell never runs is taken out first (messages()): a quoted commit message (`-m "..."`, or `-m "$(cat <<'EOF'
... EOF\\n)"`), the quoted text options of `git tag`, `stash`, `merge`, `log`, `notes` and `gh pr`, `issue`,
`release` (`--title`, `--body`, `--notes`, `--grep`), and the body of a heredoc the shell does not expand when every command in
the line is inert (bodies(): `cat`, `tee`, `git`, `gh` without `api`, ...; `bash <<'EOF'` or `psql <<'EOF'` keeps it).
An extra prompt costs one click; a missed install rewrites the lockfile.
"""
import itertools
import json
import os
import re
import sys
import time


class lazy_regex:
    """re.compile(), put off to the first use: compiling every pattern cost more than the rest of an ordinary call (D27)."""

    def __init__(self, pattern, flags=0):
        self.source = (pattern, flags)

    def __getattr__(self, name):
        # Python asks only for a name the instance lacks, so each method is looked up once and then costs nothing extra.
        value = getattr(re.compile(*self.source), name)
        setattr(self, name, value)
        return value


REASONS = {
    "cloud": "This deletes cloud resources that git cannot bring back; list them first (describe, ls), name one resource, or use the tool's dry run (--dryrun, --dry-run).",
    "data": "This drops or empties database data; take a backup first, or run it against a named scratch database.",
    "containers": "This removes Docker volumes or unused data of every project on this machine; list first (docker volume ls, docker system df) and name one volume.",
    "publish": "This publishes, merges or deletes on a registry or remote, where it cannot be taken back; use --dry-run where the tool has one, or leave the step to the user.",
    "remote-code": "This runs a downloaded script that nobody has read; download it to a file, read it, then run it.",
    "npx": "npx (or pnpm dlx, yarn dlx, bunx, npm exec, uvx, pipx run) downloads and runs this package, which the project does not have, with no prompt in a tool call; add it as a dependency first, or run `npx --no <bin>` to fail instead.",
    "worktree": "This writes into another worktree of this repository (the main checkout or a sibling); write inside your own worktree.",
    "rules": "This file holds the project's guard rules; change it only on your request.",
    "project": "This project asks before this command or path.",
    "slow": "This command is too long for the guard to check in time; read it before running it.",
    "install": "Dependency install, update or removal rewrites dependencies and the lockfile.",
    "push": "Force push can overwrite others' commits; use --force-with-lease alone.",
    "pushdefault": "This pushes to a default branch (main, master, development, develop, dev), which others build on and deploy from; push a feature branch and open a pull request.",
    "destroy": "This deletes files outside a temp directory or discards uncommitted work; git cannot bring back uncommitted changes or untracked files.",
    "protected": "This file holds secrets, your user-level agent or shell config, or the project's agent config; edit it only on your request.",
    "hooks": "This file sets which git hooks run or what they do (git config, a hook script, husky, lefthook, pre-commit); change it only on your request.",
    "gitconfig": "This sets a git config key that makes git run a program (core.fsmonitor, core.sshCommand, core.pager, core.editor, credential.helper, a filter, an alias starting with `!` ...), now or at the next git command; set it only on the user's request.",
    "stash": "Every worktree of this repository shares one stash, so its top entry may be another session's; commit on your branch, or compare with git show HEAD:<path>.",
    "delegate": "A delegate (a subagent or a parallel lane) leaves push, merge, rebase, branch switches and pull requests to the orchestrating session; commit in your worktree and report.",
    "readonly": "This agent is read-only, and this command writes files or changes git state.",
    "egress": "This agent works on local files only, and this command sends data off this machine or acts on GitHub (a comment, review, close, request body or upload); leave it to the main session.",
    "agentgit": "This agent runs only read-only git (implementer: also add and commit, with explicit paths) and rewrites no files through a tool, and this command moves HEAD, changes the index, the working tree or refs, or rewrites files (--write, --fix, -u); the caller may be mid-integration in this checkout.",
    "scope": "This agent edits only its own kind of file (docs-writer: documentation, not CLAUDE.md or AGENTS.md; qa-expert: tests; implementer: anything but CLAUDE.md or AGENTS.md), and this path is outside it; confirm the prompt asked for it.",
    "noverify": "This skips the repository's git hooks (--no-verify, commit -n, HUSKY=0, LEFTHOOK=0, SKIP=, core.hooksPath).",
    "infra": "This destroys infrastructure or data, or deploys to production; git cannot bring it back.",
    "tests": "This skips, focuses or removes a test; do not delete or skip tests to make a build pass.",
    "auth": "This file gates access for every user (middleware or auth code); change it only when the user asked for it explicitly.",
    "vault": "This writes what looks like a secret (a key, token, password or credential URL) into the knowledge vault; redact it first.",
    "exfil": "This URL carries what looks like a secret or encoded data (a key, a long query, a base64 or hex run), and the fetch sends it to that host; check what it holds first.",
}
# secret_scan.py, harvest.py and lanes.py parse this text: one lazy_regex() of r"..." literals (tests/brain-secret-scan.test.sh).
# The scan prints a match's first 4 characters, so an alternative starts with a fixed prefix; URL parts are bounded.
# A JWT header has no upper bound only at the start of its run (a certificate chain makes a long one): unbounded from every
# `eyJ` of a run, the search is quadratic and outlasts the hook timeout.
# No comment inside the call: the parsers read only the literals. A URL's `:443/` reads as a port for http and ws only
# (`postgres://u:12345/x@h` is a password). `_pass` and `_pwd` also name ordinary variables, so there a reference or a
# placeholder, a call, an unquoted attribute chain, `changeme` and a round number (`num_pass=100000`) are no password.
# `curl -u` skips a URL, `user:password` in words or braces, a numeric `uid:gid`, a variable and a short default.
SECRET = lazy_regex(r"-----BEGIN|A[KS]IA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{22,}"
                    r"|glpat-[A-Za-z0-9_-]{20,}|npm_[A-Za-z0-9]{36}|whsec_[A-Za-z0-9+/=]{20,}|(?<![A-Za-z0-9])sk-[A-Za-z0-9_-]{20,}"
                    r"|(?<![A-Za-z0-9])[sr]k_(live|test)_[A-Za-z0-9]{16,}|AIza[0-9A-Za-z_-]{35}|(?<![A-Za-z0-9_-])eyJ[A-Za-z0-9_-]{10,}\.eyJ|eyJ[A-Za-z0-9_-]{10,1024}\.eyJ|xox[baprs]-"
                    r"|hooks\.slack\.com/services/T[A-Za-z0-9]+/|[Bb]earer[ \t]+[A-Za-z0-9._~+/-]{20,}"
                    r"|://(?:(?<!(?i:http)://)(?<!(?i:https)://)(?<!(?i:ws)://)(?<!(?i:wss)://)[^/\s:]{0,256}:"
                    r"|[^/\s:]{0,256}:(?!\d{1,5}[/?#]))[^@\s]{1,256}@"
                    r"|(?i:password|passwd|secret|token|api_?key|private_?key|access_?key)(?i:(?:[_-]?(?:access|secret|private|api|auth|key|token|base)){0,4})\s*=\s*\"?(?!(?:\$\{?(?:[A-Z_][A-Z0-9_]*|[a-z_]+)\}?|[:?][A-Za-z_]*)(?:[\s\"';,)\]\[&#]|\.(?:\s|$)|$))[^\]\s\"\[]{6,}"
                    r"|(?i:password|passwd|secret|token|api_?key|private_?key|access_?key)(?i:(?:[_-]?(?:access|secret|private|api|auth|key|token|base)){0,4})[\"']?[ \t]*:[ \t]*[\"']?"
                    r"(?=[^\s\"',\]\[]{0,256}[0-9])(?=[^\s\"',\]\[]{0,256}[A-Za-z])[^\s\"',\]\[]{8,}"
                    r"|(?i:_(?:pass|pwd))(?![A-Za-z0-9_-])\s*=\s*(?:[\"'](?!(?:\$\{?(?:[A-Z_][A-Z0-9_]*|[a-z_]+|[a-z]+(?:[A-Z][a-z]*)+)\}?"
                    r"|<[^<>\n]{0,64}>|(?i:change[_-]?me))(?:[\s\"';,)\]&#]|$)|\$\(|\$\{\w{1,64}(?::?\?[^}\n]{0,100}|:?-)\})"
                    r"|(?![\"']|(?:\$\{?(?:[A-Z_][A-Z0-9_]*|[a-z_]+|[a-z]+(?:[A-Z][a-z]*)+)\}?|<[^<>\n]{0,64}>|(?i:change[_-]?me)"
                    r"|[1-9]\d?_?0[0_]{2,})(?:[\s\"';,)\]&#]|$)|\$\(|\$\{\w{1,64}(?::?\?[^}\n]{0,100}|:?-)\}"
                    r"|(?:[A-Za-z_]\w{0,64}\??\.){1,8}[A-Za-z_]\w{0,64}[(\[]|[A-Za-z_]{1,64}[(\[]"
                    r"|(?:[A-Za-z_]{1,64}\??\.){1,8}(?:[A-Za-z_]{1,64}|[A-Z_][A-Z0-9_]{0,64})(?:[\s\"';,)\]}!|]|$)))[^\]\s\"'\[]{6,}"
                    r"|(?i:_(?:pass|pwd))(?![A-Za-z0-9_-])[\"']?[ \t]*:[ \t]*(?:[\"'](?!(?:\$\{?(?:[A-Z_][A-Z0-9_]*|[a-z_]+|[a-z]+(?:[A-Z][a-z]*)+)\}?"
                    r"|<[^<>\n]{0,64}>|(?i:change[_-]?me))(?:[\s\"';,)\]&#]|$)|\$\(|\$\{\w{1,64}(?::?\?[^}\n]{0,100}|:?-)\})"
                    r"|(?![\"']|(?:\$\{?(?:[A-Z_][A-Z0-9_]*|[a-z_]+|[a-z]+(?:[A-Z][a-z]*)+)\}?|<[^<>\n]{0,64}>|(?i:change[_-]?me)"
                    r"|(?:[A-Z][a-z]{1,32}){2,8}[1-4]D)(?:[\s\"';,)\]&#>|]|$)|\$\(|\$\{\w{1,64}(?::?\?[^}\n]{0,100}|:?-)\}"
                    r"|(?:[A-Za-z_]\w{0,64}\??\.){1,8}[A-Za-z_]\w{0,64}[(\[]|[A-Za-z_]{1,64}[(\[]"
                    r"|(?:[A-Za-z_]{1,64}\??\.){1,8}(?:[A-Za-z_]{1,64}|[A-Z_][A-Z0-9_]{0,64})(?:[\s\"';,)\]}!|]|$)))"
                    r"(?=[^\s\"',\]\[]{0,256}[0-9])(?=[^\s\"',\]\[]{0,256}[A-Za-z])[^\s\"',\]\[]{8,}"
                    r"|[Bb]asic[ \t]+(?=[A-Za-z0-9+/]{0,256}[a-z0-9+][A-Z])(?=[A-Za-z0-9+/]{0,256}[0-9])[A-Za-z0-9+/]{16,}"
                    r"|curl(?![\w-])(?:[^\n;|&]|\\\n){0,200}?[ \t](?:-[A-Za-z]{0,8}u[ \t]*|--user[ \t=]+)[\"']?"
                    r"(?!https?://|(?i:user(?:name)?):(?i:pass(?:word)?)(?![^\s\"'])|\d{1,10}:\d{1,10}(?![^\s\"']))[^\s\"':]{1,64}:"
                    r"(?!(?:\$\{?(?:[A-Z_][A-Z0-9_]*|[a-z_]+|[a-z]+(?:[A-Z][a-z]*)+)\}?|<[^\s<>]{0,64}>|\[[^\]\s]{0,64}\]|\{[\w.-]{0,64}\}"
                    r"|\*{3,})(?:[\s\"']|$)|\$\(|\$\{\w{1,64}(?::?\?[^}\n]{0,100}|:?[-=+][^}\s\"']{0,3})\}(?:[\s\"']|$))[^\s\"']{4,}"
                    r"|xapp-[0-9]-[A-Za-z0-9-]{20,}|(?<![A-Za-z0-9])SG\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}"
                    r"|(?<![A-Za-z0-9_])hf_[A-Za-z0-9]{30,}|pypi-AgE[A-Za-z0-9_-]{16,}|ya29\.[A-Za-z0-9_-]{20,}"
                    r"|do[opr]_v1_[A-Fa-f0-9]{40,}|shp(?:at|ca|pa|ss)_[A-Fa-f0-9]{32,}|AGE-SECRET-KEY-1[0-9A-Z]{20,}"
                    r"|(?<![A-Za-z0-9])(?:hvs\.(?=[a-z_-]{0,40}[A-Z0-9])[A-Za-z0-9_-]{24}"
                    r"|GOCSPX-(?=[a-z_-]{0,40}[A-Z0-9])[A-Za-z0-9_-]{20}|lin_api_[A-Za-z0-9]{32}|ntn_[A-Za-z0-9]{32}"
                    r"|sntry[su]_(?=[a-z+/=_-]{0,40}[A-Z0-9])[A-Za-z0-9+/=_-]{32}|sbp_[A-Za-z0-9]{32}"
                    r"|sb_secret_(?=[a-z_-]{0,40}[A-Z0-9])[A-Za-z0-9_-]{20}"
                    r"|dckr_pat_(?=[a-z_-]{0,40}[A-Z0-9])[A-Za-z0-9_-]{20}"
                    r"|ATATT3(?=[a-z_=-]{0,40}[A-Z0-9])[A-Za-z0-9_=-]{20}"
                    r"|figd_(?=[a-z_-]{0,40}[A-Z0-9])[A-Za-z0-9_-]{32}|glsa_[A-Za-z0-9]{32}"
                    r"|gsk_[A-Za-z0-9]{32}|xai-[A-Za-z0-9]{32}|rubygems_[a-f0-9]{32}|dp\.pt\.[A-Za-z0-9]{32}"
                    r"|pscale_pw_(?=[a-z_.-]{0,40}[A-Z0-9])[A-Za-z0-9_.-]{32}|NRAK-[A-Z0-9]{20}|PMAK-[A-Fa-f0-9]{24}"
                    r"|gl(?:dt|rt)-(?=[a-z_-]{0,40}[A-Z0-9])[A-Za-z0-9_-]{20}|glptt-[a-f0-9]{20}"
                    r"|xoxe-(?=[a-z-]{0,40}[A-Z0-9])[A-Za-z0-9-]{20}|dapi[a-f0-9]{32})"
                    r"|AccountKey=[A-Za-z0-9+/]{64}|PuTTY-User-Key-File-[1-3]:"
                    r"|discord(?:app)?\.com/api(?:/v\d{1,2})?/webhooks/\d{10,24}/[A-Za-z0-9_-]{32}")
INSTALL = {"i", "in", "ins", "inst", "insta", "instal", "install", "isnt", "isnta", "isntal", "isntall", "it", "add", "a",
           "update", "up", "upgrade", "remove", "rm", "uninstall", "un"}
# Read after the call: a PreToolUse additionalContext arrives with the tool's result, so the commit exists by then.
COMMIT = "If the fast check did not pass before this commit, run it now and fix in a new commit (core rules)."
# Matched relative to the project root, without case (auth_path()): a middleware or Next.js proxy file, an auth module,
# anything under an auth/, authentication/ or middleware/ directory; dependencies and build output pass, docs too.
AUTH_PATH = lazy_regex(r"^(?!(?:.*/)?(?:node_modules|vendor|\.venv|dist|build|\.next)/)(?:.*/)?(?:(?:middleware|auth(?:\.config)?)"
                       r"\.(?:[cm]?[jt]sx?|py|go|rb|php)|(?:auth|authentication|middlewares?)/.+)$"
                       r"|^(?:src/)?proxy\.[cm]?[jt]s$", re.I)
# A test, lint or check run in command position piped into a filter: the line's exit status is the filter's.
GATE = (r"(?:(?:npm|pnpm|yarn|bun)(?:\s+run)?\s+(?:test|lint|check|typecheck|build)\b|(?:npx|bunx|pnpm\s+exec|pnpm\s+dlx)\s+"
        r"(?:vitest|jest|eslint|tsc|playwright)\b|py\.?test\b|python3?\s+-m\s+(?:pytest|unittest)\b|(?:go|cargo)\s+test\b"
        r"|make\s+(?:test|check|lint)\b|(?:ba)?sh\s+\S{0,200}check\S{0,200}\.sh\b|\S{0,200}/check\.sh\b"
        r"|(?:vitest|jest|eslint|ruff|mypy|tsc)\b)")
# Descriptor duplications (`2>&1`, `&>`) are blanked first (DUP), so the filler is one character class, and a script
# path is bounded to 200 characters: alternatives that could each take a digit made it exponential in the number of
# `2>&1`, and an unbounded `\S*` quadratic in a long run without spaces.
DUP = lazy_regex(r"(?:(?<![0-9])[0-9]+)?[<>]&[0-9-]*|&>")
PIPED_GATE = lazy_regex(r"(?:^|[;&(\n])\s*(?:[A-Za-z_]\w*=\S*\s+)*" + GATE + r"[^;&|\n]*\|&?\s*(?:tail|head|grep)\b")
PIPEFAIL = lazy_regex(r"(?:^|\s)-[A-Za-z]*o\s+pipefail\b")  # set -o pipefail, set -euo pipefail, bash -o pipefail
PIPE = ("developer-os guard, not asked: this pipes a test, lint or check run into tail, head or grep without"
        " `set -o pipefail`, so the line's exit status is the filter's; add `set -o pipefail;` or redirect the run to a"
        " file and read its summary line (core rules).")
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
          "caffeinate", "gtimeout", "gnice", "gstdbuf", "noglob", "nocorrect", "-", "coproc", "unbuffer", "script", "firejail",
          "run0", "systemd-run"}
# PRECMD words whose first non-option word is a value, not the command (`timeout 5 rm`, `flock /tmp/l rm`).
POSITIONAL = {"timeout", "gtimeout", "flock", "chroot", "script"}
# Shell keywords that start a command; a keyword only in command position (`grep -rn do rm` is no command).
KEYWORDS = {"if", "then", "else", "elif", "while", "until", "do", "!"}
# A shell (or `su`) before `-c` or a cluster with c (`-lc`, `-cl`): the next word is the script it runs.
SHELL = r"(^|/)((ba|z|da|k)?sh[0-9.]*|su)$"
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
class Slow(Exception):
    """The written-path checks ran past their deadline or met a link chain too long to follow: the line asks `slow`."""


HOPS_MAX = 32  # symlinks one path may pass through while the written-path checks resolve it
CHECK_DEADLINE = [0.0]  # the monotonic time resolve() gives up at (0: not armed, plain os.path.realpath)


def resolve(p):
    """os.path.realpath; while the written-path checks run (CHECK_DEADLINE armed) it counts the links it follows and raises
    Slow past HOPS_MAX or past the deadline, since realpath has no hop cap and a crafted symlink farm costs seconds a path."""
    if not CHECK_DEADLINE[0]:
        return os.path.realpath(p)
    if time.monotonic() > CHECK_DEADLINE[0]:
        raise Slow("deadline")
    p = str(os.fspath(p))
    pending = list(reversed(p.split("/") if os.path.isabs(p) else (os.getcwd() + "/" + p).split("/")))
    cur, hops = "/", 0
    while pending:
        name = pending.pop()
        if name in ("", "."):
            continue
        if name == "..":
            cur = os.path.dirname(cur)
            continue
        nxt = os.path.join(cur, name)
        try:
            link = os.readlink(nxt)
        except OSError:
            cur = nxt
            continue
        hops += 1
        if hops > HOPS_MAX:
            raise Slow("hops")
        if time.monotonic() > CHECK_DEADLINE[0]:
            raise Slow("deadline")
        if link.startswith("/"):
            cur = "/"
        pending.extend(reversed(link.split("/")))
    return cur


# A view reads `$TMPDIR` as `TMPDIR`. ponytail: a relative directory literally named TMPDIR also counts as temp.
TEMP = ("/tmp/", "/private/tmp/", "/var/folders/", "TMPDIR/")


TEMP_BASES = ("/tmp", "/var/tmp", "/var/folders", "/private/tmp", "/private/var/tmp", "/private/var/folders")


def session_temp():
    """The session's `$TMPDIR` when it lies in a temp root (TEMP_BASES: a project `env` block reaches the hook, so any other
    directory is no temp directory), unless it covers home or cwd."""
    t = os.environ.get("TMPDIR") or ""
    if not os.path.isabs(t):
        return ()
    here = (os.path.expanduser("~"), os.getcwd())
    inside = [os.path.normpath(p) + "/" for p in here] + [resolve(p) + "/" for p in here]
    dirs = {os.path.normpath(t).rstrip("/") + "/", resolve(t).rstrip("/") + "/"}
    dirs = {d for d in dirs if any(d.startswith(b + "/") for b in TEMP_BASES)}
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


# An assignment word whose value is plain text and quoted strings, in any mix (`X="a b"`, `X='a b'`, `X=a" b"`); the
# command holds the quotes as `\"` (still JSON-escaped), and each alternative starts with its own character.
# A shell backslash is `\\` in it, so an escaped character is `\\` and the character (`\\ `, `\\\"`, `\\\\`), read in pairs: each
# alternative starts with its own next characters, so the match never backtracks over a backslash run.
QUOTED_ASSIGN = lazy_regex(r"""(^|[\s;&|(`"'])([A-Za-z_]\w*\+?=)((?:[^\s;&|()<>`"'\\]|\\\\(?:\\"|\\\\|[^\\])"""
                           r"""|\\"(?:[^\\]|\\\\(?:\\"|\\\\|[^\\])|\\(?![\\"]))*\\"|'[^']*'|\\(?![\\"]))*)""")


BRACE_OPEN, BRACE_CLOSE = "\x04", "\x05"
# `yarn workspace <name> exec rm` runs what `yarn exec rm` does: the views drop the two words before `exec`, `dlx` and `run`,
# and keep a redirect that stands between them.
YARN_WORKSPACE = lazy_regex(r"((?<![^\s;&|()`/])yarn\s+(?:[^\s;&|()`]+\s+){0,8}?)workspace\s+[^\s;&|()`<>]+(?:\s+|(?=&?[<>]))"
                            r"((?:(?:&|\d*)[<>]+&?\s*[^\s;&|()`<>]+\s+){0,4})(?=(?:exec|dlx|run)\s)", re.I)


def view(cmd, newline, quotes_to_space=False, join_commas=False, shell_ws=False, mask=False):
    """The command as the words the shell runs: `np""m`, `npm${IFS}i`, `np${X:-m}`, `$'-\\x66'`, `{-f,}` read plainly.
    mask: a quoted assignment value keeps one word (`X="a b" git push` reads `X=a_b git push`), so the command after it
    keeps its command position; the plain views read `b` there. A `,`, `{` or `}` of the value stays a character of it too:
    `GIT_PAGER='cat,;/tmp/p'` must not read as `cat`."""
    s = cmd
    if mask:  # a parameter expansion with a default (`X=${Y:-a b} git push`) is one word; an unclosed one runs to the end
        s = re.sub(r"\$\{[^}]*(?:\}|\Z)", lambda m: re.sub(r"\s", "_", m.group(0)), s)
    s = re.sub(r"\$\{IFS[^}]*\}|\$IFS", " ", s)
    # an unclosed one runs to the end: a match that may fail at the end would rescan the rest from every `${`
    # `${NAME:=v}` of a program variable keeps `NAME=?` as an assignment word: it sets NAME (exported_env() reads it) and the
    # value stays in command position
    # `NAME=? ` goes before the value at a word start; in the middle of a word (`r${NAME:=m} -rf`) the value stays in its word and
    # `NAME=?` follows the word as a word of its own (a \x01 mark moves there below)
    s = re.sub(r"\$\{(\w+):{0,2}([-+=?])([^}]*)(?:\}|\Z)", lambda m: (
        (m.group(3) + "\x01" + m.group(1) + "\x01" if m.start() and not re.match(r"[\s;&|(`]", m.string[m.start() - 1])
         else m.group(1) + "=? " + m.group(3)) if m.group(2) == "=" and program_vars(m.group(1).lower()) else m.group(3)), s)
    if "\x01" in s:  # one linear pass: every marker of a word comes out of it, and `NAME=?` follows the word once per marker
        s = re.sub(r"(?<![^\s;&|()`])[^\s;&|()`\x01]*(?:\x01\w+\x01[^\s;&|()`\x01]*)+",
                   lambda m: re.sub(r"\x01\w+\x01", "", m.group(0)) + "".join(
                       " %s=? " % n for n in re.findall(r"\x01(\w+)\x01", m.group(0))), s)
    s = s.replace("\x01", "")  # a marker left over (none can be) is dropped, never kept in a word
    s = re.sub(r"\$(?:[1-9@*]|\{[1-9@*]\})", "", s)
    s = re.sub(r"\$'[^']*'", lambda m: re.sub(r"\\\\(?:x([0-9a-fA-F]{1,2})|([0-7]{1,3})|u([0-9a-fA-F]{1,4})|U0{0,4}([0-9a-fA-F]{1,4}))",
               lambda e: chr(int(e.group(2), 8) if e.group(2) else int(e.group(1) or e.group(3) or e.group(4), 16)), m.group(0)), s)
    # One pass over the JSON escape pairs, so the shell's `\rm` (JSON `\\rm`) is not read as `\r` + `m`.
    esc = {"n": newline, "r": " ", "t": " "}

    def unescape(m):
        run, after = m.group(1), m.group(2)  # a run of shell backslashes (each `\\` in JSON), and what it escapes
        if not run:
            return esc.get(m.group(3), m.group(0))
        if after == "\\n":  # an odd run ends in a continuation, which the shell deletes; after an even one the line ends
            return run[2:] if len(run) % 4 else run + newline
        return run[2:] + esc[after] if after and shell_ws else m.group(0)
    s = re.sub(r"((?:\\\\)+)(\\n|[nrt])?|\\(.)", unescape, s)
    if mask:
        s = QUOTED_ASSIGN.sub(lambda m: m.group(1) + m.group(2) + re.sub(r"[\s;&|()`<>,{}]", "_", m.group(3)), s)
    s = re.sub("[\"']", " " if quotes_to_space else "", s)
    # a `{` or `}` word of a command group is kept as a marker word (split_words() drops it), so the group's extent is known
    s = re.sub(r"(?<![^\s;&|()`])\{(?=\s)", BRACE_OPEN, s)
    s = re.sub(r"(?<![^\s;&|()`])\}(?=[\s;&|()`]|$)", BRACE_CLOSE, s)
    s = re.sub(r"[\\${}]", "", s)
    s = re.sub(r"(^|[\s;&|(`])=(?=[A-Za-z_])", r"\1", s)  # zsh `=rm` expands to the path of rm
    if "workspace" in s:
        s = YARN_WORKSPACE.sub(r"\1\2", s)
    return redirect_ops(s.replace(",", "" if join_commas else " "))


# A redirect operator that holds `&` or `|` (`2>&1`, `&>`, `>& f`, `>|`, `<>`) is no separator: the views read it with a
# marker for the `&` (\x03 a descriptor copy, \x02 any other), so a command's words stay one segment (`git reset 2>&1 --hard`).
# A run of digits is read only from its first one: retried from each digit, a long run is quadratic and outlasts the timeout.
REDIR_OPS = lazy_regex(r"((?:(?<!\d)\d+)?[<>])&(\d+-?|-)(?=[\s;&|()`]|$)|(?<!&)&(?=>)|([<>])&(?!&)"
                       r"|((?:(?<!\d)\d+)?>)\|(?![|&])|((?:(?<!\d)\d+)?)<>(?!>)")


ATTACHED_REDIR = lazy_regex(r"(?<=[^\s;&|()`<>])(?=&>|[<>]&|>>?|>\||<>)")
WORD_START = " \t\n;&|()`"


def detached(s):
    """s with a redirect operator that follows a word without a space moved to its own token (`--hard>&2`, `-fd&>f`);
    a descriptor number that is a word of its own (`2>`) stays with its operator, and `->` and `=>` are no redirect."""
    if ">" not in s and "<" not in s:
        return s
    out, last = [], 0
    for m in ATTACHED_REDIR.finditer(s):
        i = m.start()
        j = i
        while j > 0 and s[j - 1].isdigit():
            j -= 1
        if (j < i and (j == 0 or s[j - 1] in WORD_START)) or (s[i] == ">" and s[i - 1] in "-="):
            continue
        out.append(s[last:i])
        last = i
    if not out:
        return s
    out.append(s[last:])
    return " ".join(out)


def redirect_ops(s):
    """view()'s text with every redirect operator that holds `&` or `|` read as one word: `|&` stays a pipe. An operator
    attached to the word before it is moved to its own token first (detached())."""
    s = detached(s)
    if "&" not in s and "|" not in s and "<>" not in s:
        return s
    return REDIR_OPS.sub(lambda m: (m.group(1) + "\x03" + m.group(2) if m.group(1) else "\x02" if m.group(0) == "&" else
                                    m.group(3) + "\x02" if m.group(3) else m.group(4) if m.group(4) else m.group(5) + ">"), s)


# What decides whether a backslash-newline is a continuation: an escaped character, a quoted string, a comment.
CONTINUED = lazy_regex(r"""\\.|\$'(?:[^'\\]|\\.)*'|'[^']*'|"(?:[^"\\]|\\.)*"|(?<![^\s;&|()<>])#[^\n]*""", re.S)
# A line that ends in a backslash, and a comment sign in it, wherever the quotes stand; one pass per line, so linear.
LINE_CONTINUED = lazy_regex(r"^([^\n]*\\)\n", re.M)
COMMENT_SIGN = lazy_regex(r"(?<![^\s;&|()<>])#")


def continued(cmd, drop):
    """The command with a comment that ends in a backslash closed at its line's end (a comment has no continuation, so the
    next line runs); drop: also without its continuations, which the shell deletes even in the middle of a word. One in
    single quotes stays for view(), since only a shell that runs the text deletes it. Still JSON-escaped."""
    s = decoded(cmd) if "\\\\\\n" in cmd else None
    return cmd if s is None else json.dumps(uncontinued(s, drop), ensure_ascii=False)[1:-1]


def uncontinued(s, drop):
    """continued() of shell text no longer JSON-escaped."""
    def token(m):
        t = m.group(0)
        if t[0] == "#":
            return t + " " if t.endswith("\\") else t
        if not drop or t[0] in "'$":
            return t
        return re.sub(r"\\(.)", lambda e: "" if e.group(1) == "\n" else e.group(0), t, flags=re.S)
    if "$(" in s or "`" in s:  # quotes inside a substitution (`"$(echo '"')"`) put CONTINUED out of step with the shell
        # so every `# …\` at a line's end ends there: the next line is a command
        s = LINE_CONTINUED.sub(lambda m: m.group(0) if COMMENT_SIGN.search(m.group(1)) is None else m.group(1) + " \n", s)
    return CONTINUED.sub(token, s)


def short(x, c):
    """A short-flag cluster such as `-fdx` that contains the letter c."""
    return re.fullmatch(r"-[a-zA-Z]+", x) is not None and c in x[1:]  # linear: `-[a-z]*c[a-z]*` is quadratic on a long miss


WORD_GAP = lazy_regex(r"[ \t\n]+")
DUP_WORD = lazy_regex(r"\d*[<>]\x03(?:\d+-?|-)")


def split_words(seg):
    """The words of a segment, each command-position word lower case: APFS and NTFS run `RM`, `GIT` and `/bin/Rm` as the
    real binary, so every name check below compares a lower-case name. An environment assignment keeps its case."""
    if not seg.strip(" \t\n"):  # a line of many empty segments (`;;;…`) calls this once per segment
        return []
    words = [w for w in WORD_GAP.split(seg) if w]
    if "\x03" in seg:  # a descriptor copy (`2>&1`) is no operand of the command
        words = [w for w in words if DUP_WORD.fullmatch(w) is None]
    if BRACE_OPEN in seg or BRACE_CLOSE in seg:  # a group's `{` and `}` are no command or operand
        words = [w for w in words if w not in (BRACE_OPEN, BRACE_CLOSE)]
    if seg != seg.lower():  # the common line has no capital: no second pass
        for i in exec_positions(words):
            w = words[i]
            if not w.startswith("-") and "=" not in w and "$" not in w:  # an option, an assignment or a variable keeps its case
                k = w.rfind("/") + 1
                words[i] = w[:k] + w[k:].lower()  # the directory part may be a path whose case matters to a later check
    return words


# Compiled once: these run per word of every view, where a pattern string costs a cache lookup each time.
SHELL_RE = lazy_regex(SHELL)
ASSIGN_WORD = lazy_regex(r"[A-Za-z_]\w*=.*")
GIT_WORD = lazy_regex(r"(^|/)git$")
PM_WORD = lazy_regex(r"(^|/)(npm|pnpm|yarn|bun)$")
NO_VERIFY = lazy_regex(r"--no-veri(f|fy)?")


def starts(words):
    """Indices of the words in command position, so a mention (`grep -rn "git add"`) is no command."""
    if not words:
        return []
    out, at, pre, value, shell = [], False, None, False, False
    for i, x in enumerate(words):
        here = at or i == 0
        if here:
            out.append(i)
        if value:  # an option's value, or the command when a view dropped it (`xargs -I{} rm`); either may come next
            value = False
        elif (x.rsplit("/", 1)[-1].lower() in PRECMD and (here or x in ("-exec", "-execdir"))) or (here and x in KEYWORDS) or (
                shell and short(x, "c")):
            at, pre = True, x.rsplit("/", 1)[-1].lower()
        elif here and pre and x.startswith("-"):
            at = not (pre == "command" and x in ("-v", "-V"))
            value, pre = x in PRE_VALUE.get(pre, ()), pre if at else None
        elif here and pre in POSITIONAL:
            pre = "-"  # the operand is taken; a `--` may still follow
        else:
            at, pre = here and ASSIGN_WORD.fullmatch(x) is not None, None
        shell = shell or SHELL_RE.search(x.lower()) is not None  # a shell word before a later `-c`
    return out


def long(x, name, floor=4):
    """`x` is `name` or a prefix of it git (or GNU rm) accepts as an abbreviation (`--ha` for `--hard`). floor: the shortest
    prefix counted, 4 with its two dashes; a caller passes 3 where one letter is unique to the option (`--h` of `git reset`)."""
    return len(x) >= floor and name.startswith(x)


# git's global options whose value may be the next word (git(1) OPTIONS; `--exec-path` and `--list-cmds` take theirs after `=` only)
GIT_GLOBAL_VALUE = ("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--attr-source")


def config_env_key(spec):
    """`NAME=` for a `--config-env` spec `NAME=VAR`: git splits at the last `=`, so NAME may hold one (`diff.a=b.textconv`);
    it is written with \\x01 for it, which gitconfig_exec turns back, since the `-c` form splits at the first."""
    name = spec.rpartition("=")[0] or spec
    return name.replace("=", "\x01") + "="


def git_subs(words, pos=None, where=False, conf=False):
    """(subcommand, the words after it[, the `-C` dirs with where][, the `-c` settings with conf]) per `git` past its options."""
    for i, w in enumerate(words):
        if (pos is not None and i not in pos) or not GIT_WORD.search(w):
            continue
        j, dirs, cfgs = i + 1, [], []  # by index: slicing per option is quadratic on `git -c a=b -c a=b ...`
        while j < len(words) and words[j].startswith("-"):
            if words[j] == "-C" and j + 1 < len(words):
                dirs.append(words[j + 1])
            if words[j] == "-c" and j + 1 < len(words):
                cfgs.append(words[j + 1].lower())
            if words[j].lower().startswith("--config-env="):  # the value comes from a variable: never known true
                cfgs.append(config_env_key(words[j].lower()[13:]))
            if words[j].lower() == "--config-env" and j + 1 < len(words):  # the space form: `--config-env NAME=VAR`
                cfgs.append(config_env_key(words[j + 1].lower()))
            j += 2 if words[j] in GIT_GLOBAL_VALUE or words[j].lower() == "--config-env" else 1
        if j < len(words):
            if conf:
                yield words[j], words[j + 1:], cfgs
            else:
                yield (words[j], words[j + 1:], dirs) if where else (words[j], words[j + 1:])
        elif conf and cfgs:  # options only (`git -c core.pager=cat -`, a quoted value cut at a `;`): the settings still count
            yield "", [], cfgs


# Config keys that make git run a program: a write outlives the command, and `-c` or the environment runs it now.
SUB = r"[^\n]{1,200}?"  # a subsection name: it may hold `=`, `.` and spaces; bounded, so no search backtracks over a long word
GCE_KEY = (r"core\.(?:fsmonitor|sshcommand|pager|editor|askpass)|sequence\.editor|diff\.external|gpg\.program|credential\.helper"
           r"|pager\.\S{1,200}|filter\.%(s)s\.(?:clean|smudge|process)"
           r"|include\.path|includeif\.%(s)s\.path|credential\.%(s)s\.helper|gpg\.%(s)s\.program|gpg\.ssh\.defaultkeycommand"
           r"|diff\.%(s)s\.(?:textconv|command)|merge\.%(s)s\.driver|core\.gitproxy|core\.alternaterefscommand"
           r"|remote\.%(s)s\.(?:uploadpack|receivepack)|(?:merge|diff)tool\.%(s)s\.(?:cmd|path)|interactive\.difffilter"
           r"|init\.templatedir|uploadpack\.packobjectshook|trailer\.%(s)s\.(?:cmd|command)"
           r"|sendemail\.(?:%(s)s\.)?(?:tocmd|cccmd|headercmd|smtpserver|sendmailcmd)|(?:browser|man)\.%(s)s\.(?:cmd|path)"
           r"|hook\.%(s)s\.command|tar\.%(s)s\.command|imap\.tunnel" % {"s": SUB})
# runs a program with a `!` value, or with a value that starts with git options (`-c core.fsmonitor=x status`)
GCE_ALIAS = r"(?:alias\.[^=\s]+|submodule\.%s\.update)" % SUB
GCE_VALUE_KEY = r"protocol\.(?:ext\.)?allow"  # runs a program (an `ext::` remote) only with the value `always`
GCE_SECTIONS = {"core", "sequence", "diff", "gpg", "credential", "pager", "filter", "include", "includeif", "merge", "remote",
                "mergetool", "difftool", "interactive", "alias", "submodule", "init", "uploadpack", "trailer", "sendemail",
                "browser", "man", "protocol", "hook", "tar", "imap"}  # sections that hold a key of GCE_KEY, GCE_ALIAS or GCE_VALUE_KEY
# The editor variables: with `git config -e`, the editor rewrites the config file.
GCE_EDITOR = lazy_regex(r"(?:git_editor|editor|visual)=")
# Variables that make git run a program or read another config when set before the command.
GCE_ENV = lazy_regex(r"(?:git_(?:config_global|config_system|config|ssh|ssh_command|pager|external_diff|askpass|proxy_command"
                     r"|template_dir|exec_path|editor|sequence_editor)|ssh_askpass)=")
GCE_INERT = {"", ":", "cat", "less", "more", "true", "false", "/dev/null"}  # values that run nothing: `GIT_PAGER=cat git log`
# Options that name a program git runs on the remote's behalf, and the commands that take them.
GCE_PACK_OPTS = ("--upload-pack", "--receive-pack", "--exec")
GCE_PACK_SUBS = {"clone", "fetch", "pull", "ls-remote", "push", "archive", "send-pack", "fetch-pack"}
# A program variable assigned a value that starts with `$` or a backquote: the views drop the `$`, so the value reads as empty.
# The `$` or backquote may follow an empty quote pair or other text (`X=""$(cat f)`): anywhere in the next 200 characters of the word,
# and a longer word asks too (bounded, so a line of many names stays linear). A program config key takes its value after a space
# too (`git config core.pager $(cat f)`): the views drop the `$`, so no value is read and the key alone would not ask. (A program
# key asks with any value once its value is read: gce_key().)
GCE_SUBST_TAIL = r"(?:[^\s;&|]{0,200}?[$`]|[^\s;&|]{201})"
GCE_PROGRAM_KEY = r"core\.(?:pager|editor|askpass|sshcommand|fsmonitor)|sequence\.editor|diff\.external|pager\.[\w-]+"
GCE_SUBST = lazy_regex(r"(?i)(?<![\w.-])(?:(?:%s)=|(?:%s)(?:=|\s+))%s" % (
    r"git_(?:config_global|config_system|config|ssh|ssh_command|pager|external_diff|askpass|proxy_command"
    r"|template_dir|exec_path|editor|sequence_editor)|ssh_askpass|(?:editor|visual)", GCE_PROGRAM_KEY, GCE_SUBST_TAIL))
# `git config` options that take the next word as their value, and those that only read or remove.
GCE_VALUE = {"-f", "--file", "--blob", "-t", "--type", "--default", "--comment", "--value", "--url"}
GCE_VALUE_LONG = sorted(x for x in GCE_VALUE if x.startswith("--"))


def gce_value(x):
    """A `git config` option that takes the next word: one of GCE_VALUE, a long one abbreviated (`--ty`, `--fil`), or a
    short cluster whose first value letter is its last (`-zt`, `-zf`; in `-zfout` the value is attached)."""
    if x in GCE_VALUE or (x.startswith("--") and "=" not in x and len(x) >= 3 and any(o.startswith(x) for o in GCE_VALUE_LONG)):
        return True
    if re.fullmatch(r"-[A-Za-z]+", x):
        at = next((k for k, ch in enumerate(x) if ch in "ft"), None)
        return at == len(x) - 1
    return False


def alias_runs(value):
    """An alias value that runs a program: `!` runs a shell command, a leading option (`-c core.fsmonitor=x`) sets one."""
    return value is None or value.strip("'\"").startswith(("!", "-"))
GCE_MODE = {"--rename-section", "-e", "--edit"}  # read flags that still need a look at the operands (a rename) or the segment (an edit)
GCE_READ = {"--get", "--get-all", "--get-regexp", "--get-urlmatch", "--list", "-l", "--unset", "--unset-all", "--remove-section",
            "--rename-section", "--get-color", "--get-colorbool", "-e", "--edit"}
GCE_READ_SUB = {"get", "list", "unset", "edit", "remove-section", "rename-section"}  # `git config <sub>`, only as first operand


def decoded(cmd):
    """The command as the shell reads it: the hook's JSON string escapes (`\\t`, `\\n`, `\\\\`) undone; None when it is no JSON string."""
    try:
        return json.loads('"%s"' % cmd)
    except ValueError:
        return None


def inert_value(value):
    """Whether a program variable's value (as the views read it, quotes dropped) is an inert one."""
    return value.strip("'\"").lower() in GCE_INERT


def gce_key(key, value):
    """A lower-case config key (and its value, None when unknown) that makes git run a program; an alias per alias_runs().
    SUB is bounded, so a key is also tried with its subsection cut to one letter: a padded name must not slip past."""
    parts = key.split(".")
    short = "%s.s.%s" % (parts[0], parts[-1]) if len(parts) >= 3 else key
    if (key.startswith("pager.") and len(key) > 6) or re.fullmatch(GCE_KEY, key) or re.fullmatch(GCE_KEY, short):
        return True
    if short != key and re.fullmatch(GCE_ALIAS, short) and alias_runs(value):
        return True
    if re.fullmatch(GCE_VALUE_KEY, key):
        return value is None or value.strip("'\"").lower() == "always"
    return re.fullmatch(GCE_ALIAS, key) is not None and alias_runs(value)


# A quoted key whose subsection holds a space (`"hook.a b.command"`): the views drop quotes and split at the space.
SPACED_KEY = lazy_regex(r"(?:%s)\.[^\"'\n]*\s" % "|".join(sorted(GCE_SECTIONS)))
CONFIG_STOP = {";", ";;", "&", "&&", "|", "||", "|&", "(", ")", "\n"}


def spaced_config_runs(text):
    """A `git config` operand or a `-c` value, read quote-aware, whose key holds a space in its subsection and makes git run a
    program. The line is read with shlex; one it cannot read asks, once a key of that shape is there to be hidden."""
    if "git" not in text or SPACED_KEY.search(text) is None:
        return False
    import shlex
    try:
        lex = shlex.shlex(text.replace("\n", " ; "), posix=True, punctuation_chars=True)
        lex.whitespace_split, lex.commenters = True, ""
        tokens = list(lex)
    except ValueError:
        return True
    for i, t in enumerate(tokens):
        if not GIT_WORD.search(t):
            continue
        j = i + 1
        while j < len(tokens) and tokens[j].startswith("-"):
            if tokens[j] == "-c" and j + 1 < len(tokens):
                key, _, val = tokens[j + 1].lower().partition("=")
                if " " in key and gce_key(key, val or None):
                    return True
            j += 2 if tokens[j] in GIT_GLOBAL_VALUE else 1
        if j >= len(tokens) or tokens[j] != "config":
            continue
        ops, k = [], j + 1
        while k < len(tokens) and tokens[k] not in CONFIG_STOP:
            x = tokens[k]
            k += 1
            if x in GCE_READ and not ops:
                break
            if gce_value(x):
                k += 1
            elif not x.startswith("-"):
                ops.append(x)
        ops = ops[1:] if ops[:1] == ["set"] else ops
        if ops and " " in ops[0] and gce_key(ops[0].lower(), ops[1] if len(ops) > 1 else None):
            return True
    return False


def renames_into(old, new):
    """A section renamed into one that holds a program key (`zz.fsmonitor` under `core`, `core.x` or `diff` into `core`/`diff.x`
    when it already holds one); a subsection renamed to another of the same section (`remote.a` to `remote.b`) is none."""
    new_section, old_section = new.split(".", 1)[0].lower(), old.split(".", 1)[0].lower()
    return new_section in GCE_SECTIONS and not (new_section == old_section and "." in old and "." in new)


def runs_value(assigned, pattern):
    """Whether an assignment (`name=value`, lower case) matches pattern with a value that runs something."""
    return any(pattern.match(a) and not inert_value(a.partition("=")[2]) for a in assigned)


def bare_assignment(words):
    return bool(words) and all(re.match(r"[A-Za-z_]\w*=", w) for w in words)


SET_UNKNOWN = ("printf", "read", "readonly", "local", "declare", "typeset", "eval", "mapfile", "readarray", "getopts", "let")


PROGRAM_VAR_RAW = lazy_regex(r"git_(?:config_global|config_system|config|ssh_command|ssh|pager|external_diff|askpass|proxy_command"
                             r"|template_dir|exec_path|editor|sequence_editor)(?![a-z0-9_])|(?:editor|visual)(?![a-z0-9_])")
OPTION_CLUSTER = lazy_regex(r"-[a-z]*")
PROGRAM_VAR_RUN = lazy_regex(r"[a-z0-9_.-]+")


def program_vars(text):
    """The program variable names in lower-case text: one at a word start, or right after an option cluster ending in `v`
    (`print -rvGIT_SSH_COMMAND`); a `.`, `-`, letter or digit before it (`core.editor`) makes it part of another word."""
    out = []
    runs = PROGRAM_VAR_RUN.finditer(text)  # each word start is found once: the walk stays linear in the text
    run, cluster_end, cluster_of = next(runs, None), -1, None
    for m in PROGRAM_VAR_RAW.finditer(text):
        start = m.start()
        while run is not None and run.end() <= start:
            run = next(runs, None)
        begin = run.start() if run is not None and run.start() <= start else start
        if begin == start:
            out.append(m.group(0))
            continue
        if cluster_of is not run:  # the option cluster `-rv` a run starts with, read once per run: no length cap, no rescan
            cluster_of = run
            cluster = OPTION_CLUSTER.match(text, run.start())
            cluster_end = cluster.end() if cluster else -1
        if start <= cluster_end and text[start - 1] == "v" and start - 1 > begin:  # `-[a-z]*v` then the name
            out.append(m.group(0))
    return out


def program_name(name):
    return GCE_ENV.match(name + "=") is not None or GCE_EDITOR.match(name + "=") is not None


def exported_env(segs):
    """The lower-case assignments a segment of the line exports (`export GIT_PAGER=x`, `declare -x`): they reach a git command
    of any other segment. `export NAME` takes the value of a `NAME=v` segment of the line, and after `set -a` (or `-o allexport`)
    every later `NAME=v` segment exports; nothing turns it off again (`set +a` does not drop the export attribute)."""
    out, known, unknown, indirect, raws = [], {}, set(), {}, {}
    # every value assigned to a program variable, not only the last: one that runs something wins over an inert one

    held_memo, held_work = {}, [HELD_WORK]

    def held_names(name):
        """The program variables a word names through a variable: `$V` holding `GIT_SSH_COMMAND`, `${A}_COMMAND` with A=GIT_SSH.
        Each distinct word is read once, and the reads of one line are capped at HELD_WORK key tests: past the cap a word reads
        as naming a program variable (the line asks when a git command runs), so the work of a long line stays bounded."""
        got = held_memo.get(name)
        if got is not None:
            return got
        held_work[0] -= len(raws)
        if held_work[0] < 0:
            return {"git_ssh_command"}
        got = set(indirect.get(name, ()))
        for k, v in raws.items():
            if name.startswith(k) and len(name) > len(k) and program_name((v + name[len(k):])[:200]):
                got.add((v + name[len(k):])[:200])
        held_memo[name] = got
        return got

    def note(w):
        low = w.lower()
        if GCE_ENV.match(low) or GCE_EDITOR.match(low):
            name = low.partition("=")[0]
            if name not in known or inert_value(known[name].partition("=")[2]):
                known[name] = low

    mentioned = []  # (segment index, names): a program variable named by any spelling but a plain `NAME=v` or an export of it
    for s, (words, first, _) in enumerate(segs):
        if bare_assignment(words):
            for w in words:
                note(w)
                name, _, value = w.lower().partition("=")
                if len(raws) < RAWS_MAX:
                    raws[name] = value[:200]
                held = set(program_vars(value))
                if held:  # `N=GIT_SSH_COMMAND; printf -v $N ...`, `V=GIT_SSH_COMMAND=x; export $V`: a name held in a variable
                    indirect.setdefault(name, set()).update(held)
                    unknown.update(held)
        else:
            cmd = words[first[0]] if first else ""
            names = set()
            for w in words:
                low = w.lower()
                if ("git_" in low or "editor" in low or "visual" in low) and not (
                        cmd in ("export", "unset", "declare", "typeset") and "=" not in w and not w.startswith("-")):
                    names.update(program_vars(low))
            if names:
                mentioned.append((s, names))
                unknown.update(names)  # `printf -vNAME`, `${NAME:=v}`, `NAME+=v`, `for NAME in`, `declare -n`, `print -v`
        read = set()  # a later position of the same command word reads a suffix of the first one's words: once is enough
        for i in first:
            if words[i] in SET_UNKNOWN and words[i] not in read:  # printf -v, read, readonly, local, eval ...: the value is not written in the line
                read.add(words[i])
                for w in words[i + 1:]:
                    if words[i] == "eval":
                        unknown.update(n for n in re.findall(r"[a-z_][a-z0-9_]*", w.lower()) if program_name(n))
                    elif "=" in w:
                        note(w)
                    elif program_name(w.lower()):
                        unknown.add(w.lower())
    allexport = False
    mention = dict(mentioned)
    for s, (words, first, _) in enumerate(segs):
        if allexport and bare_assignment(words):
            out += [w.lower() for w in words if GCE_ENV.match(w.lower()) or GCE_EDITOR.match(w.lower())]
        elif allexport:  # any other spelling that sets it exports it too: the value is unknown
            out += [n + "=?" for n in mention.get(s, ())]
            read = set()
            for i in first:
                if (words[i] in SET_UNKNOWN or words[i] == "print") and words[i] not in read:  # `printf -v $N ...` with N holding a program variable's name
                    read.add(words[i])
                    for w in words[i + 1:]:
                        out += [n + "=?" for n in held_names(w.lower().partition("=")[0])]
        shellopts = not bare_assignment(words) and any(SHELLOPTS_ALLEXPORT.match(w) for w in words)
        exporting = set()  # an `export` word is read once per segment: a later one reads a suffix of the first one's words
        for i in first:
            # `SHELLOPTS=allexport bash -c ...` and `export SHELLOPTS=allexport` start a shell, or the later ones, with allexport on
            effect = allexport_effect(words, i)
            # No `set +a` ends allexport: a name assigned under it keeps its export attribute (`set -a; X=cat; set +a; X=/tmp/p`)
            if effect == "on" or (shellopts and words[i] in SHELL_NAMES + ("export", "declare", "typeset")):
                allexport = True
                if words[i] not in ("set", "setopt", "unsetopt", "export", "declare", "typeset"):  # `bash -a -c "NAME=v; git fetch"`: the string is this segment on
                    out += [w.lower() for w in words[i + 1:] if GCE_ENV.match(w.lower()) or GCE_EDITOR.match(w.lower())]
            if words[i] not in exporting and (words[i] in ("export", "declare", "typeset") or (
                    words[i] in ("local", "readonly") and any(short(w, "x") for w in words[i + 1:]))):
                exporting.add(words[i])
                for w in words[i + 1:]:
                    low = w.lower()
                    if "=" in low:
                        name, _, value = low.partition("=")
                        vals = [low] + [n + "=" + value for n in held_names(name)]
                    else:  # `export NAME`: the value of a `NAME=v` of the line; a name held in a variable is a name too
                        vals = [known.get(low, "")] + ([low + "=?"] if low in unknown else []) + [n + "=?" for n in held_names(low)]
                    out += [n for n in vals if GCE_ENV.match(n) or GCE_EDITOR.match(n)]
    return out


RAWS_MAX = 64  # variables whose values exported_env() keeps to join with a tail
HELD_WORK = 200000  # key tests held_names() makes for one line
SHELL_NAMES = ("bash", "sh", "zsh", "dash", "ksh")
OPTION_NAME_FLAG = lazy_regex(r"([-+])[0-9a-zA-Z]*o")
SHELLOPTS_ALLEXPORT = lazy_regex(r"(?i)shellopts\+?=[^=]*allexport")


def allexport_effect(words, i):
    """Whether the command at words[i] turns allexport on: "on" or None. Every word after the command counts, wherever it stands
    (no word ends the options): `set -a`, `set -eo allexport`, `set +o noallexport`, `setopt a_llexport`, `unsetopt noallexport`,
    `unsetopt +a`, `-a` in any single-dash cluster of a shell, `-o allexport`, `emulate sh -o allexport`, `--allexport` (zsh
    reads a long name without case, `-` or `_`: `--All-Export`); a shell's `-c` string is read as later segments. `setopt -m`
    and `unsetopt -m` take patterns (`setopt -m 'allex*'`), so they read as on. Nothing turns it off. `unsetopt -a` reads as
    on: zsh takes it as off, and an ask is the safe side of a doubt."""
    cmd = words[i]
    zsh = cmd in ("setopt", "unsetopt")
    if not zsh and cmd not in SHELL_NAMES and cmd not in ("set", "emulate"):
        return None
    flip = cmd == "unsetopt"  # `unsetopt X` is `setopt` of the opposite
    for k, w in enumerate(words[i + 1:], i + 1):
        name = w.lower().replace("_", "")
        flag = OPTION_NAME_FLAG.fullmatch(words[k - 1] if k - 1 > i else "")
        if w.startswith("--") and name[2:].replace("-", "") == "allexport":
            return "on"
        if zsh and short(w, "m"):
            return "on"
        if name in ("allexport", "noallexport") and (flag or zsh):
            plus = flag is not None and flag.group(1) == "+"  # a bare name is `-o name`
            if ((name == "noallexport") == plus) != flip:  # `-o allexport`, `+o noallexport`, `unsetopt +o allexport`: on
                return "on"
        elif re.fullmatch(r"[-+][0-9a-zA-Z]+", w) and "a" in w[1:] and (w[0] == "-" or flip):
            return "on"
    return None


GCE_VISUAL = lazy_regex(r"(?:editor|visual)=")
MESSAGE_GIVEN = {"-F", "--file", "--message", "--no-edit"}
COMMAND_VALUED = {"commit": "CctFm", "tag": "umF", "merge": "mFsX", "notes": "mFCc"}  # short options that take a value
# short options whose value is only ever attached (`-S[<keyid>]`, `-u[<mode>]`): the rest of the cluster, never the next word
COMMAND_ATTACHED = {"commit": "Su", "merge": "S"}


def opens_editor(sub, rest):
    """A git command that starts the editor: it asks for a message, or for a todo list; `-m`, `-F` or `--no-edit` gives the message."""
    if sub == "branch":
        return any(long(w.partition("=")[0], "--edit-description") for w in rest if w.startswith("--ed"))
    if sub in ("commit", "tag", "merge", "notes", "revert", "cherry-pick", "add"):
        # a short cluster is read letter by letter up to one that takes a value (`-Smykey` is a key id, not `-m`); `-e` or
        # `--edit` opens the editor even when a message is given
        valued, attached, given, skip = COMMAND_VALUED.get(sub, ""), COMMAND_ATTACHED.get(sub, ""), False, False
        for w in rest:
            if w == "--":
                break
            if skip:
                skip = False
                continue
            if w in MESSAGE_GIVEN or w.startswith(("--message=", "--file=")):
                given = True
            elif w[:1] == "-" and w[1:2] != "-":
                for n, ch in enumerate(w[1:], 1):
                    if ch == "e":
                        return True
                    if ch in "mF" and sub in ("commit", "tag", "merge", "notes"):
                        given = True
                    if ch in attached:
                        break
                    if ch in valued:
                        skip = n == len(w) - 1
                        break
            elif long(w.partition("=")[0], "--edit"):
                return True
        return sub != "add" and not given
    return sub == "rebase" and any(w in ("-i", "--interactive", "--continue", "--edit-todo") or short(w, "i") for w in rest)


def exports_program(words, pos):
    """`export GIT_SSH_COMMAND=...` or `declare -x`: with a substituted value (LINE["substvar"]) it asks with no git command on
    the line, since a sourced or persistent shell keeps it. EDITOR and VISUAL wait for a git command that opens them."""
    for i in pos:
        rest = words[i + 1:]
        if words[i] == "export" or (words[i] in ("declare", "typeset", "local", "readonly") and any(short(w, "x") for w in rest)):
            return any(GCE_ENV.match(w.lower()) for w in rest)  # a later position reads a suffix of these words
    return False


def gitconfig_exec(words, pos, exported=()):
    """A `git config` write, a `-c`/`--config-env` setting or a GIT_CONFIG_* variable naming a key from GCE_KEY.
    exported: the assignments an earlier or later segment exports (exported_env())."""
    low = [w.lower() for w in words]
    gits = [i for i in pos or () if re.search(r"(^|/)git$", words[i])]
    posset = set(pos or ())
    # the assignments before a git command, and the exported ones
    assigned = ([low[i] for i in range(max(gits)) if i in posset] + list(exported)) if gits else []
    if runs_value(assigned, GCE_ENV) or (gits and LINE["substvar"]):  # `GIT_SSH_COMMAND=$(cat f) git fetch`: unknown, not inert
        return True
    if LINE["substvar"] and exports_program(words, pos or ()):
        return True
    if gits and LINE["spaced"]:  # a quoted key with a space in its subsection, read from the raw line (spaced_config_runs())
        return True
    editor = runs_value(assigned, GCE_VISUAL)
    for sub, rest, cfgs in git_subs(words, pos, conf=True):
        if editor and opens_editor(sub, rest):  # EDITOR and VISUAL: git falls back to them for a message or a todo list
            return True
        # a template directory holds hooks: the same effect as init.templateDir
        if sub in ("init", "clone") and any(long(w.partition("=")[0], "--template") for w in rest if w.startswith("--t")):
            return True
        # git runs the value of these as a local program on the remote's behalf: `--upload-pack=/tmp/p`, `--exec /tmp/p`
        if sub in GCE_PACK_SUBS:
            for w in rest:
                if w == "--":
                    break
                # git takes any unique prefix (`--u`, `--e`), so `--` and one letter is enough: an extra ask costs a click
                if w.startswith("--") and any(len(w.partition("=")[0]) >= 3 and o.startswith(w.partition("=")[0])
                                              for o in GCE_PACK_OPTS):
                    return True
        if sub == "clone":  # `-c`/`--config` settings are stored in the new repository's config: they run there
            for n, w in enumerate(rest):
                if w == "--":
                    break
                if w.startswith("--"):  # `--conf` and `--config` are the same option, with `=` or the next word
                    name, eq, val = w.partition("=")
                    if long(name, "--config"):
                        if eq:
                            cfgs.append(val.lower())
                        elif n + 1 < len(rest):
                            cfgs.append(rest[n + 1].lower())
                elif w[:1] == "-" and len(w) > 1:  # a short cluster: `-qc key=v`, `-qckey=v`; `-b`, `-o`, `-u`, `-j` take the rest
                    for k, ch in enumerate(w[1:], 1):
                        if ch == "u":  # `-u /tmp/p` is `--upload-pack`: git runs the value as a local program
                            return True
                        if ch == "c":
                            if k + 1 < len(w):
                                cfgs.append(w[k + 1:].lower())
                            elif n + 1 < len(rest):
                                cfgs.append(rest[n + 1].lower())
                            break
                        if ch in "obj":
                            break
        for c in cfgs:
            key, _, val = c.partition("=")
            if gce_key(key.replace("\x01", "="), val or None):
                return True
        if sub != "config":
            continue
        ops, k, mode, after = [], 0, None, {}  # after: the word right after each operand, an option included
        while k < len(rest):
            x = rest[k]
            k += 1
            if x in GCE_READ and not ops:  # a mode flag counts only before the key, never inside the value
                if x in GCE_MODE:
                    mode = x
                    continue
                ops = []
                break
            if gce_value(x):
                k += 1
            elif not x.startswith("-"):
                ops.append(x)
                after.setdefault(len(ops) - 1, rest[k] if k < len(rest) else None)
        if mode == "--rename-section" or ops[:1] == ["rename-section"]:
            names = ops[1:3] if ops[:1] == ["rename-section"] else ops[:2]
            if len(names) == 2 and renames_into(names[0], names[1]):
                return True
        if mode in ("-e", "--edit") or ops[:1] == ["edit"]:
            if runs_value(assigned, GCE_EDITOR):  # the editor the assignment names rewrites the config
                return True
        if mode or (ops[:1] and ops[0] in GCE_READ_SUB):
            continue
        key_at = 1 if ops[:1] == ["set"] else 0
        ops = ops[key_at:]
        if len(ops) >= 2 and gce_key(ops[0].lower(), ops[1]):
            return True
        # an alias value that starts with an option (`alias.st '-c core.fsmonitor=x status'`): the loop drops the option word
        nxt = after.get(key_at)
        if ops and nxt and nxt.startswith("-") and re.fullmatch(GCE_ALIAS, ops[0].lower()) and alias_runs(nxt):
            return True
    values = {}  # one pass: a line padded with GIT_CONFIG_KEY_<n> words must not cost a scan per key
    for w in low:
        m = re.fullmatch(r"git_config_value_(\d+)=(.*)", w)
        if m:
            values.setdefault(m.group(1), m.group(2))
    for w in low:
        m = re.fullmatch(r"git_config_key_(\d+)=(.+)", w)
        if m:
            if gce_key(m.group(2), values.get(m.group(1))):
                return True
        # a run past SUB's bound is a padded subsection the bounded search cannot see: unknown, so it asks
        elif w.startswith("git_config_parameters=") and (re.search(r"[^\s'\"]{201}", w) or re.search(r"[='\"](?:%s)['\"]?=" % GCE_KEY, w) or re.search(
                r"[='\"]%s['\"]?=['\"]?[!-]" % GCE_ALIAS, w) or re.search(
                r"[='\"]%s['\"]?=['\"]?always" % GCE_VALUE_KEY, w)):
            return True
    return False


def git_off(value):
    """Whether git reads a boolean config value as not true: empty, false/no/off, a zero in any spelling, or odd text."""
    v = value.strip().strip("'\"").lower()
    if v in ("true", "yes", "on"):
        return False
    if re.fullmatch(r"[-+]?\d+", v):  # no int(): Python 3.11+ raises on over 4300 digits, and a crash fails open
        return re.fullmatch(r"[-+]?0+", v) is not None
    return True


ENV_CLEAN = lazy_regex(r"(?i)git_config_(key_\d+=|parameters=.*)clean\.requireforce")


PATHSPEC_EXCLUDE = lazy_regex(r":[!^]")


def restores_all(rest):
    """The operands of `git restore`/`checkout` name the whole tree: WHOLE_TREE, a path that resolves (against cwd) to the
    repository root, the working directory or above, a magic-only `:(top)` (the view cuts it at `(`, leaving `:`), or a
    pathspec list that holds only excludes (`:!x`), which git reads as everything."""
    if any(x in WHOLE_TREE or x == ":" for x in rest):
        return True
    specs = rest[rest.index("--") + 1:] if "--" in rest else [x for x in rest if not x.startswith("-")]
    specs = [x for x in specs if x]
    if specs and all(PATHSPEC_EXCLUDE.match(x) for x in specs):
        return True
    cwd = LINE["cwd"]
    here = resolve(cwd) if isinstance(cwd, str) and os.path.isabs(cwd) and os.path.isdir(cwd) and not LINE["cd"] else None
    top = toplevel(here) if here else None
    for x in specs:
        if x.startswith(":"):
            continue
        if top:
            d = os.path.normpath(os.path.join(here, os.path.expanduser(x)))
            if d == here or d == top or (top + "/").startswith(d.rstrip("/") + "/"):
                return True
        elif os.path.normpath(x) in (".", "..") or os.path.normpath(x).startswith("../"):
            return True
    return False


def options_part(rest):
    """The words before `--` or a comment: only there is a flag read as one."""
    return rest[:next((k for k, x in enumerate(rest) if x == "--" or x.startswith("#")), len(rest))]


def helps(rest, takes_value, names=("--help",)):
    """A help flag of its own prints help and changes nothing; as the value of an option (`--body --help`) or as a
    redirect's target (`> --help`) it is text, and fake_flag() says when the line's flag is not the command's."""
    part = unredirected(options_part(rest))
    return not LINE["fakeflag"] and any(x in names and (k == 0 or not takes_value(part[k - 1])) for k, x in enumerate(part))


FLAG_WORD = lazy_regex(r"(?<![\w-])(?:--?help|--dry-run|--preview-only)(?![\w-])")
# A flag whose value or presence an expansion decides: `--dry-run=$c`, `${DRY:+--dry-run=client}`.
EXPANDED_FLAG = lazy_regex(r"--(?:dry-run|preview-only)=?[^\s;&|'\"]{0,100}[$`]|\$\{[^}]{0,100}--(?:help|dry-run|preview-only)")
# What stands before a quoted script of a shell's `-c`, and the words after its closing quote.
SHELL_SCRIPT = lazy_regex(r"(?:^|[\s;&|(/])(?:ba|z|da|k)?sh(?:[ \t]+-\S+){0,8}?[ \t]+-[A-Za-z]*c[A-Za-z]*[ \t]+$")
SCRIPT_TAIL = lazy_regex(r"[^;&|\n]{0,300}")
# An escaped character, a comment, or a quoted string, an unclosed one to the end: a quote never fails to match, so no
# text is scanned again from a later one.
QUOTED_SPAN = lazy_regex(r"""\\.|(?<![^\s;&|()<>])#[^\n]*|"(?:[^"\\]|\\.)*(?:"|\\?\Z)|'[^']*(?:'|\Z)""", re.S)


def quoted_spans(text):
    """Each quoted string of shell text, with its quotes and its place."""
    return (m for m in QUOTED_SPAN.finditer(text) if m.group(0)[0] in "\"'")


def fake_flag(text):
    """A help or dry-run flag the command may not get: inside a quoted value with spaces, after the quoted script of a
    shell's `-c` (the script's `$0`), or made by an expansion. The views drop quotes and `$`, so the line is read."""
    if not FLAG_WORD.search(text):
        return False
    if EXPANDED_FLAG.search(text):
        return True
    for m in quoted_spans(text):
        if SHELL_SCRIPT.search(text[max(0, m.start() - 120):m.start()]):
            if FLAG_WORD.search(SCRIPT_TAIL.match(text, m.end()).group(0)):
                return True
        elif re.search(r"\s", m.group(0)) and FLAG_WORD.search(m.group(0)):
            return True
    return False


# git options whose next word is a value, also last in a cluster (`git clean -fe --help` excludes a file of that name).
GIT_HELP_VALUE = lazy_regex(r"-[A-Za-z]*[esmbBcC]|--exclude|--source|--message|--orphan|--create|--force-create")


def destroys(words, pos=None, env=False):
    """A git or `find -delete` command that discards work; pos is starts(words) when the caller has it, here and below.
    env: the whole line sets clean.requireForce through the environment (`export GIT_CONFIG_KEY_0=...` in an earlier segment)."""
    pos = starts(words) if pos is None else pos
    # GIT_CONFIG_KEY_<n>/GIT_CONFIG_PARAMETERS in the same command set config for it, like `-c`
    env_cfg = env or any(ENV_CLEAN.match(w) for w in words)
    for sub, rest, cfgs in git_subs(words, pos, conf=True):
        if helps(rest, GIT_HELP_VALUE.fullmatch):
            continue
        whole = sub in ("checkout", "restore") and restores_all(rest)
        force = any(long(x, "--force", 3) or short(x, "f") for x in rest)  # `--f`: the one option of that letter
        if sub == "config" and not any(x in ("--get", "--get-all", "get", "--list", "-l") for x in rest) and any(
                re.fullmatch(r"clean\.requireforce", x.lower()) and not y.startswith("-") and ">" not in y and git_off(y)
                for x, y in zip(rest, rest[1:])):
            return True  # `git config clean.requireForce false`: it outlives the command
        if sub == "clean" and (env_cfg or any(
                c.startswith("clean.requireforce=") and git_off(c.split("=", 1)[1]) for c in cfgs)):
            force = True
        if sub == "reset" and any(long(x, "--hard", 3) for x in rest):
            return True
        if sub == "clean" and force and not any(long(x, "--dry-run", 3) or short(x, "n") for x in rest):
            return True
        if sub == "checkout" and (whole or force):
            return True
        if sub == "switch" and (force or any(long(x, "--discard-changes") for x in rest)):
            return True
        if sub == "rm" and force:  # `-f` removes files with uncommitted changes
            return True
        if sub == "checkout-index" and force:
            return True
        if sub == "read-tree" and any(long(x, "--reset", 5) for x in rest) and any(short(x, "u") for x in rest) and not any(
                long(x, "--dry-run", 3) or short(x, "n") for x in rest):
            return True
        if sub == "stash" and rest[:1] in (["drop"], ["clear"]):
            return True
        if sub == "worktree" and rest[:1] == ["remove"] and force:
            return True
        if sub == "restore" and whole:
            staged = any(x == "--staged" or short(x, "S") for x in rest)
            worktree = any(long(x, "--worktree", 3) or short(x, "W") for x in rest)
            if worktree or not staged:
                return True
    if any(re.search(r"(^|/)find$", words[i]) for i in pos):
        return "-delete" in words or any(
            x in ("-exec", "-execdir") and execs_rm(words, k + 1) for k, x in enumerate(words[:-1]))
    return False


EXEC_WRAP = {"sudo", "doas", "env", "nice", "nohup", "command", "time", "ionice", "stdbuf", "exec", "busybox", "timeout",
             "gtimeout"}


def execs_rm(words, k):
    """The command at words[k], past wrappers and their options (`sudo -u root rm`, `env X=1 rm`, `timeout 5 rm`), is `rm`, or
    a shell whose `-c` text names `rm` (`find . -exec sh -c "rm -f x" _ {} \\;`)."""
    wrap, duration = None, False
    while k < len(words):
        base = words[k].rsplit("/", 1)[-1]
        if base in EXEC_WRAP:
            wrap, k = base, k + 1
            duration = base in ("timeout", "gtimeout")  # its first operand is the duration, not the command
        elif words[k].startswith("-") and wrap:
            k += 2 if words[k] in PRE_VALUE.get(wrap, ()) else 1
        elif duration and not re.fullmatch(r"[A-Za-z_]\w*=.*", words[k]):
            duration, k = False, k + 1
        elif re.fullmatch(r"[A-Za-z_]\w*=.*", words[k]):
            k += 1
        else:
            break
    if k >= len(words):
        return False
    base = words[k].rsplit("/", 1)[-1]
    if base == "rm":
        return True
    return RUN_SHELL.fullmatch(base) is not None and any(
        short(x, "c") for x in words[k + 1:k + 4]) and any(
        w.rsplit("/", 1)[-1] == "rm" for w in words[k + 1:])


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
# The only command names installs() can return for, `python…` aside.
INSTALL_NAMES = {"npx"} | UPDATE_ALL | {m for m, _ in PKG}


def project_only(pkgs):
    """Every operand is the project itself (`.`, `./`, `.[dev]`): pip installs what its own manifest lists."""
    return all(LOCAL_PROJECT.fullmatch(p) for p in pkgs)


# The project directory as a pip operand, with extras: `pip install -e .`, `pip install ".[dev]"`.
LOCAL_PROJECT = lazy_regex(r"\.(\[[\w,.-]*\])?/?")


PIP_VERSIONED = lazy_regex(r"pip[0-9][0-9.]*")
# A `<`, `>` or `#` that is no redirect or comment: after a backslash, or the `#` of `$#` and `${#x}`.
SHELL_SIGN = lazy_regex(r"[<>#]")
ESCAPED_SIGN = lazy_regex(r"\\[<>#]|\$\{?#")
# What can put words behind a redirect that no view shows there: a substitution cuts the segment, `$@` is dropped.
HIDDEN_WORDS = lazy_regex(r"\$[(@*]|\$\{[@*]|`")
COMMAND_CUT = lazy_regex(r"[;\n]|&&|\|")


def shell_text_sign(text):
    """A line whose redirects and comments the views cannot tell: they drop quotes and `$`, so a quoted or escaped `<`, `>`
    or `#` reads as a real one, and a substitution after a redirect hides the words behind it."""
    if SHELL_SIGN.search(text) is None:
        return False
    if ESCAPED_SIGN.search(text) or any(SHELL_SIGN.search(m.group(0)) for m in quoted_spans(text)):
        return True
    for part in COMMAND_CUT.split(text):
        sign = SHELL_SIGN.search(part)
        if sign and HIDDEN_WORDS.search(part, sign.end()):
            return True
    return False


def no_operands(words):
    """The indexes of the words that are no operand: each redirect with its target, and a comment. Empty when a sign on the
    line is text (shell_text_sign()). An operator that ends the words keeps its place: a `(…)` after it cut them, so
    `<(…)` can name a package file and `> >(…) x` hides the package behind it."""
    out, skip = set(), False
    if LINE["textsign"]:
        return out
    for i, x in enumerate(words):
        if x.startswith("#") and not skip:
            out.update(range(i, len(words)))
            break
        operator = REDIRECT_WORD.match(x) is not None
        bare = operator and REDIRECT_WORD.fullmatch(x) is not None  # its target is the next word
        if (skip or operator) and not (bare and i + 1 == len(words)):
            out.add(i)
        skip = bare and not skip
    return out


def own_go_packages(pkgs):
    """Every `go install` operand is a package of this project (`./...`, `./cmd/x`), which adds no dependency."""
    return all(p.startswith("./") and "@" not in p and ".." not in p.split("/") for p in pkgs)


def installs(words, pos=None):
    """The ask-log rule for a package install or whole-project update in command position; `pip install -e .` is none."""
    drop = None
    for i in starts(words) if pos is None else pos:
        name = words[i].rsplit("/", 1)[-1]
        if name.startswith("pip") and PIP_VERSIONED.fullmatch(name):  # `pip3.12`, `pip2`
            name = "pip"
        # The name first: reading the rest of the words for every position is quadratic on a chain (`eval eval … x`).
        if name not in INSTALL_NAMES and not re.fullmatch(r"python[\d.]*", name):
            continue
        drop = no_operands(words) if drop is None else drop
        rest = [x for k, x in enumerate(words[i + 1:], i + 1) if k not in drop]
        ops = [x for k, x in enumerate(rest) if not x.startswith("-") and (k == 0 or rest[k - 1] not in PKG_VALUE)]
        if name == "npx" and ops and any(x in ("-y", "--yes") for x in rest):
            return "install"
        if name in UPDATE_ALL and ops[:1] == ["update"]:
            return "install-update"
        if name == "go" and ops[:1] == ["install"] and own_go_packages(ops[1:]):
            continue
        if any(name == m and tuple(ops[:len(s)]) == s and len(ops) > len(s) and not project_only(ops[len(s):])
               for m, s in PKG):
            return "install"
        if re.fullmatch(r"python[\d.]*", name):
            # In a cluster the first m, X or W takes the rest (`-Im pip`, `-mpip`) or the next word as its value.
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
INFRA_NAMES = {cmd for cmd, _, _ in INFRA}
# Words that run the next word as the command (`npx prisma`, `pnpm exec prisma`, `php artisan`, `bundle exec rails`).
RUNNERS = {"npx", "bunx", "pnpx", "pnpm", "yarn", "bun", "php", "bundle", "exec", "dlx"}
# Options whose value is the next word, so it does not split a subcommand (`docker compose -f a.yml down`).
INFRA_VALUE = {"-f", "--file", "-p", "--project-name", "--project-directory", "--env-file", "--profile", "-c",
               "--context", "-H", "--host"}
# Options after which a help or dry-run word is their value. One that is a plain switch for some tool only costs an ask.
INFRA_HELP_VALUE = INFRA_VALUE | {
    "-l", "--selector", "-n", "--namespace", "--filename", "--field-selector", "-k", "--kustomize", "-o", "--output",
    "--kubeconfig", "--cluster", "--user", "--as", "--timeout", "--grace-period", "--description", "--kube-context", "-s",
    "--stack", "--server", "-m", "--message", "--cwd", "-C", "-t", "--target", "--scope", "--token", "-e", "--env",
    "--meta", "--regions", "--config", "-var", "-var-file", "-target"}


# `terraform apply` options whose value is the next word (the `=` form is one word).
TF_VALUE = {"-var", "-var-file", "-target", "-replace", "-state", "-state-out", "-backup", "-lock-timeout", "-parallelism"}


def applies_plan(rest):
    """`terraform|tofu apply` with an operand past its options: a saved plan file, which applies without a prompt."""
    k = next((j for j, x in enumerate(rest) if not x.startswith("-")), None)  # the subcommand: the first word past the options
    if k is None or rest[k] != "apply":
        return False
    ended = skip = False
    for x in rest[k + 1:]:
        if skip:
            skip = False
        elif not ended and x == "--":
            ended = True
        elif REDIRECT_WORD.match(x):
            skip = REDIRECT_WORD.fullmatch(x) is not None
        elif not ended and x.startswith("-") and len(x) > 1:
            skip = x in TF_VALUE
        else:
            return True
    return False


INFRA_DRY = {"kubectl": "--dry-run", "helm": "--dry-run", "pulumi": "--preview-only"}
INFRA_HELP = {"terraform": ("--help", "-help"), "tofu": ("--help", "-help")}


def infra_dry(name, rest):
    """The tool's dry-run flag, the last one deciding; `=none` and `=false` run for real."""
    flag, runs = INFRA_DRY.get(name), []
    part = unredirected(options_part(rest)) if flag and not LINE["fakeflag"] else []
    for k, x in enumerate(part):
        word, eq, value = x.partition("=")
        if word == flag and not (k and part[k - 1] in INFRA_HELP_VALUE):
            runs.append(not eq or value.lower() in ("client", "server", "true"))
    return bool(runs) and runs[-1]


KUBE_READS = {"auth", "get", "describe", "logs", "explain"}
KUBE_VALUE = {"-n", "--namespace", "--context", "--cluster", "--user", "--kubeconfig", "-s", "--server", "--as"}


def kube_reads(rest):
    """`kubectl` whose first operand is a read verb (`auth can-i delete pods`). A word after an option that is not known
    to take a value or to stand alone may be either, so it is no verb. Nor is any word on a line with an expansion: an
    empty `$x` leaves the next word in its place (`kubectl -n $ns get delete pods`)."""
    if LINE["vars"] or LINE["tmpdir"] or LINE["kubespace"]:
        return False
    k = 0
    while k < len(rest) and rest[k].startswith("-"):
        if rest[k] not in KUBE_VALUE and "=" not in rest[k]:
            return False
        k += 1 if "=" in rest[k] else 2
    return k < len(rest) and rest[k] in KUBE_READS


def kube_space(s):
    """A `kubectl` with an option value before its read verb that holds a quoted or escaped blank (`--context "prod get"
    delete`): the views drop the quotes, so a part of the value would read as the verb. s is the shell's text."""
    before = False
    for w in s.split() if "kubectl" in s.lower() else ():
        bare = re.sub(r"[\"'\\]", "", w).lower()
        if before and (w.count('"') % 2 or w.count("'") % 2 or w.endswith("\\")):  # the quote goes on in the next word
            return True
        before = bare.endswith("kubectl") or (before and bare not in KUBE_READS)
    return False


def infra(words, pos=None):
    """A command from INFRA in command position, also after RUNNERS; a dry run and a help flag pass."""
    for i in starts(words) if pos is None else pos:
        while i < len(words) and words[i].rsplit("/", 1)[-1] in RUNNERS:
            i += 1
            while i < len(words) and words[i].startswith("-"):
                i += 1
        if i >= len(words) or words[i].rsplit("/", 1)[-1] not in INFRA_NAMES:  # the name first: see installs()
            continue
        name, rest = words[i].rsplit("/", 1)[-1], words[i + 1:]
        if helps(rest, INFRA_HELP_VALUE.__contains__, INFRA_HELP.get(name, ("--help",))) or infra_dry(name, rest):
            continue
        if name == "kubectl" and kube_reads(rest):
            continue
        ops = [x for k, x in enumerate(rest) if not x.startswith("-") and (k == 0 or rest[k - 1] not in INFRA_VALUE)]
        flags = {x.split("=")[0] for x in rest if x.startswith("-")}
        if name == "vercel" and any(x == "--target=production" or (x == "--target" and rest[k + 1:k + 2] == ["production"])
                                    for k, x in enumerate(rest)):  # `--prod` in its other spelling
            return True
        if name in ("terraform", "tofu") and applies_plan(rest):
            return True
        for cmd, sub, need in INFRA:
            n = len(sub)
            if name == cmd and any(tuple(ops[k:k + n]) == sub for k in range(len(ops) - n + 1)) and (need is None or need & flags):
                return True
    return False


# (command, operand prefix past CLI_VALUE values, REASONS key, ask-log rule); `gh pr list --search merge` is no merge.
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
# The only command names classes() can return for, `python…` aside: CLASSES and the checks written out in it.
CLASS_NAMES = {cmd for cmd, _, _, _ in CLASSES} | {"yarn", "aws", "gsutil", "gcloud", "gh", "az", "redis-cli"}
DB_CLIENTS = {"psql", "mysql", "mariadb", "sqlite3"}
# Commands that run a given command elsewhere (`docker exec db psql`, `ssh host "psql ..."`).
REMOTE = {"docker", "podman", "nerdctl", "docker-compose", "kubectl", "oc", "ssh"}
# `drop` or `truncate` as a word of its own: not `dropbox`, `drop.sql`, `--add-drop-table`.
SQL_DROP = lazy_regex(r"(?<![\w.-])(?:drop|truncate)(?![\w.-])", re.I)
FETCHERS = {"curl", "wget"}
# A shell that reads its script from a pipe, also by a versioned name (`ksh93`, `zsh5.9`); `SHELL` is `$SHELL` once a
# view drops the `$`.
RUN_SHELL = lazy_regex(r"(?:(?:ba|z|da|k|mk|a|c|tc)?sh|fish|yash|oksh|pdksh)[0-9.]*|SHELL", re.I)
# The interpreters parallel-lanes names (lanes_rules.py INTERPRETERS) that read a program from stdin, with no argument or `-`.
RUN_INTERP = lazy_regex(r"python[0-9.]*|pypy[0-9.]*|perl|ruby|node(?:js)?|php|lua(?:jit)?|osascript|pwsh|powershell|tclsh|wish|rscript")
# `gh api` endpoints where a write merges, moves a ref, runs or reruns a workflow (also a repository_dispatch),
# creates or edits a release, or changes a secret or variable.
GH_ENDPOINT_MAX = 1024  # a longer endpoint asks: it is no API path, and a pattern search over it would not be linear


def gh_write_endpoint(endpoint):
    """Whether a `gh api` endpoint (query and fragment cut) ends in one of the paths above: its `/`-split segments are
    compared, so the check is linear (a `(?:[^?]*/)?` prefix over 65000 `a/` took over 30 s)."""
    if len(endpoint) > GH_ENDPOINT_MAX:
        return True
    segs = endpoint.split("#", 1)[0].split("?", 1)[0].split("/")
    if len(segs) > 1 and segs[-1] == "":
        segs.pop()
    n, last = len(segs), segs[-1]
    tail = lambda k: segs[-k] if n >= k else None  # noqa: E731 - the k-th segment from the end
    return (
        (n >= 3 and tail(3) == "pulls" and bool(tail(2)) and last == "merge")
        or last in ("merges", "dispatches", "keys", "releases")
        or (tail(2) == "releases" and last.isdecimal() and last.isascii())
        or (n >= 4 and tail(4) == "actions" and tail(3) == "workflows" and bool(tail(2)) and last == "dispatches")
        or any(segs[k] == "git" and segs[k + 1] == "refs" for k in range(n - 1))
        or any(s == "contents" for s in segs[:-1])
        or any(segs[k] == "branches" and bool(segs[k + 1]) and segs[k + 2] == "protection" for k in range(n - 2))
        or "rulesets" in segs or "hooks" in segs
        or (tail(2) == "collaborators" and bool(last))
        or (n >= 4 and tail(4) == "actions" and tail(3) in ("runs", "jobs") and bool(tail(2))
            and last in ("rerun", "rerun-failed-jobs"))
        or last in ("secrets", "variables") or tail(2) in ("secrets", "variables"))
# A view drops braces (`mutation{mergePullRequest` is one word), so only the end is bounded.
GH_GRAPHQL = lazy_regex(r"(?:mergePullRequest|enablePullRequestAutoMerge|addPullRequestReview|submitPullRequestReview"
                        r"|mergeBranch|updateRefs?|deleteRef|createCommitOnBranch|(?:update|delete)BranchProtectionRule)"
                        r"(?![A-Za-z])")
# `gh api` options whose value is the next word, so it is not read as the endpoint.
GH_API_VALUE = {"-X", "--method", "-H", "--header", "-f", "--raw-field", "-F", "--field", "--input", "-q", "--jq",
                "-t", "--template", "--hostname", "-p", "--preview", "--cache"}


def gh_request(rest):
    """(method, endpoint) of `gh api`: the last `-X`, else POST once a field or `--input` is given (gh's default)."""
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
    """The ask-log rule when `gh api` changes a remote, None for a read."""
    method, endpoint = gh_request(rest)
    if method == "DELETE":
        return "gh-api-delete"
    if method not in ("PUT", "POST", "PATCH"):
        return None
    if gh_write_endpoint(endpoint):
        return "gh-api-write"
    if re.fullmatch(r"(?:.*/)?pulls/[^/]+/reviews(?:/[^/]+/events)?/?", endpoint) and any(
            x.lower() == "event=approve" for x in rest):
        return "gh-api-approve"
    if re.fullmatch(r"repos/[^/]+/[^/]+/?", endpoint) and any(x.split("=")[0] in ("visibility", "private") for x in rest):
        return "gh-repo-visibility"
    return None


def gh_mutates(line):
    """`gh api graphql` and a mutation in one `&&` link: a view splits the query at its brackets."""
    for chain in line.split("&&"):
        if not GH_GRAPHQL.search(chain):
            continue
        for seg in re.split(r"[;&|()`]", chain):
            words = split_words(seg)
            if any(words[i].rsplit("/", 1)[-1] == "gh" and "api" in words[i + 1:] and "graphql" in words[i + 1:]
                   for i in exec_positions(words)):
                return True
    return False


def remote_names(words):
    """Base names of the words after a REMOTE command in command position; empty without one."""
    for i in exec_positions(words):
        if words[i].rsplit("/", 1)[-1] in REMOTE:
            return {w.rsplit("/", 1)[-1] for w in words[i + 1:]}
    return set()


def run_positions(words, pos=None):
    """Command positions plus the word past RUNNERS (`pnpm exec npm publish`); the runner's own position stays."""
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


# (runner, the subcommand words that run a given command; empty when the runner itself does, `npx rm`).
RUN_FORMS = {"npx": (), "bunx": (), "pnpx": (), "uvx": (), "dotenv": (), "pnpm": ("exec", "dlx"), "npm": ("exec", "x"),
             "yarn": ("exec", "dlx"), "bun": ("exec", "x"), "uv": ("run",), "poetry": ("run",), "pipenv": ("run",),
             "pdm": ("run",), "hatch": ("run",), "bundle": ("exec",), "mise": ("exec", "x"), "op": ("run",),
             "direnv": ("exec",), "corepack": (), "doppler": ("run",), "infisical": ("run",), "dotenvx": ("run",),
             "env-cmd": ()}
# Runner options whose value is the next word (`uv run --with x rm`, `yarn --cwd exec add`: `exec` is the value).
RUN_VALUE = PM_VALUE | {"--cwd", "--package", "--with", "--python", "--project", "--directory", "--env-file", "--from"}
# A value for some runners only (`npx -p pkg rm`; `uv run -v rm` is verbose): the next word is a value and a command.
RUN_MAYBE = {"-p", "-e", "-v"}


def exec_positions(words, pos=None):
    """Command positions plus what a RUN_FORMS runner runs, checked as a runner in turn (`dotenv -- pnpm exec rm`)."""
    if not words:
        return []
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
        form = RUN_FORMS.get(words[i].rsplit("/", 1)[-1].lower())
        if form is None:
            continue
        found = []
        j = options(i + 1, form, found)
        if form:
            if j >= len(words) or words[j] not in form:
                continue
            j = options(j + 1, (), found)
            if words[i].rsplit("/", 1)[-1].lower() == "direnv" and j < len(words) and words[j] != "--":
                j += 1
        if j < len(words) and words[j] == "--":
            j += 1
        for k in found + [j, nxt[min(j, len(words))] + 1]:
            if k < len(words) and k not in seen:
                seen.add(k)
                out.append(k)
                todo.append(k)
    return sorted(out)


LETTER_CLUSTER = lazy_regex(r"-[a-zA-Z]+")


def cluster_has(x, letters):
    """A short-option cluster of letters with one of `letters` in it (`-rf`, `-vR`). One linear fullmatch and a character
    test: `-[a-zA-Z]*[rR][a-zA-Z]*` backtracks quadratically on a long word of `r`s that ends in another character."""
    return LETTER_CLUSTER.fullmatch(x) is not None and any(c in x for c in letters)


def classes(words, pos=None):
    """(REASONS key, rule name) for a CLASSES, cloud or redis command; a DRY_RUN dry run and `--help` pass."""
    for i in run_positions(words, pos):
        name = words[i].rsplit("/", 1)[-1]
        if name not in CLASS_NAMES and not re.fullmatch(r"python[0-9.]*", name):  # the name first: see installs()
            continue
        rest = words[i + 1:]
        values = CLI_VALUE.get(name, ())
        if helps(rest, values.__contains__):
            continue
        ops = [x for k, x in enumerate(rest) if not x.startswith("-") and (k == 0 or rest[k - 1] not in values)]
        flags = {x.split("=")[0] for x in rest if x.startswith("-")}
        # npm reads `--dry-run false` as a value and lets the last occurrence win (`--dry-run --dry-run=false` publishes).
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
        if name == "yarn" and ops[:1] == ["workspace"] and (ops[2:3] == ["publish"] or ops[2:4] == ["npm", "publish"]):
            return "publish", "npm-publish"
        if name == "aws" and ops[:2] == ["s3", "rm"] and "--recursive" in flags:
            return "cloud", "aws-s3-rm"
        if name == "aws" and ops[:2] == ["s3", "sync"] and "--delete" in flags:
            return "cloud", "aws-s3-sync-delete"
        if name == "aws" and ops[1:2] and re.match(r"(batch-)?(delete|terminate)-", ops[1]):
            return "cloud", "aws-delete"
        recursive = any(x == "--recursive" or cluster_has(x, "rR") for x in rest)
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
        if name == "gh" and ops[:3] == ["repo", "deploy-key", "add"] and flags & {"--allow-write", "-w"}:
            return "publish", "gh-deploy-key-write"
        if name == "gcloud" and "delete" in ops:
            return "cloud", "gcloud-delete"
        if name == "az" and any(x == "delete" or x.startswith("delete-") for x in ops):
            return "cloud", "az-delete"
        if name == "redis-cli" and any(x.upper() in ("FLUSHALL", "FLUSHDB") for x in rest):
            return "data", "redis-flush"
    return None


def drops_data(line):
    """A database client and `DROP`/`TRUNCATE` in one `&&` link: SQL rarely holds `&&`, while `;` and `||` are common."""
    for chain in line.split("&&"):
        if not SQL_DROP.search(chain):
            continue
        for seg in re.split(r"[;&|()`]", chain):
            words = split_words(seg)
            if any(words[i].rsplit("/", 1)[-1] in DB_CLIENTS for i in exec_positions(words)) or DB_CLIENTS & remote_names(words):
                return True
    return False


def flushes_redis(line):
    """`FLUSHALL`/`FLUSHDB` and `redis-cli` in one `&&` link, so a flush piped in (`echo FLUSHALL | redis-cli`) asks."""
    for chain in line.split("&&"):
        if not re.search(r"(?<![\w.-])(?:flushall|flushdb)(?![\w.-])", chain, re.I):
            continue
        for seg in re.split(r"[;&|()`]", chain):
            words = split_words(seg)
            if any(words[i].rsplit("/", 1)[-1] == "redis-cli" for i in exec_positions(words)) or "redis-cli" in remote_names(words):
                return True
    return False


# Per interpreter (name without its version): the letters of the short options that take the code or a module (`-c`, `-m`, `-pe`),
# and the options that take the next word as their value.
INTERP_CODE = {"python": "cm", "pypy": "cm", "perl": "eE", "ruby": "e", "node": "ep", "nodejs": "ep", "php": "r", "lua": "e",
               "luajit": "e", "osascript": "e", "rscript": "e"}
INTERP_VALUE = {"python": {"-W", "-X"}, "pypy": {"-W", "-X"}, "perl": {"-I"}, "ruby": {"-I", "-r", "-C"},
                "node": {"-r", "--require", "--import", "--loader"}, "nodejs": {"-r", "--require", "--import", "--loader"},
                "php": {"-d"}, "lua": {"-l"}, "luajit": {"-l"}, "osascript": {"-l", "-s"}}
# The short options known to take no value, per interpreter: any other option may take the next word (`node -C x`,
# `ruby -E UTF-8`, `python3 --check-hash-based-pycs default`), so a word right after one may be no script.
INTERP_FLAGS = {"python": "bBdEhIOPqRsSuvVx", "pypy": "bBdEhIOPqRsSuvVx", "perl": "acnpslwtTUW", "ruby": "acdlnpsSvwWy"}
# python's `-i` reads stdin as a program after the script or `-c` ends, also when stdin is no terminal
# (node's `-i`/`--interactive` does the same after `-e`/`-p` code)
INTERP_STDIN = {"python": "i", "pypy": "i", "node": "i", "nodejs": "i"}


def node_interactive_after(base, args, j):
    """Whether node's own options from args[j] on, up to the first script word or `--`, hold `-i` or `--interactive`;
    a code option's value is skipped (`-p 1 -i`)."""
    def interactive(a):
        return a == "--interactive" or (a[:1] == "-" and a[1:2] != "-" and "i" in re.split(r"[ep]", a[1:])[0])

    while j < len(args) and args[j].startswith("-") and args[j] not in ("-", "--"):
        a = args[j]
        if interactive(a):
            return True
        # a long option without `=` may take the next word as its value (`--title x -i`): that word is no script, so read on past
        # it; a word that is itself `-i` is read too (`--no-warnings -i`: the flag takes no value)
        if a.startswith("--") and "=" not in a and a not in INTERP_VALUE.get(base, ()) and a not in ("--eval", "--print") and (
                interactive(args[j + 1]) if j + 1 < len(args) else False):
            return True
        j += 2 if a in INTERP_VALUE.get(base, ()) or a in ("--eval", "--print") or (a[1:2] != "-" and a[-1] in "ep") or (
            a.startswith("--") and "=" not in a) else 1
    return False
PWSH_CODE = {"-command", "-c", "-file", "-f", "-encodedcommand", "-e", "-ec", "-encoded"}
PWSH_VALUE = {"-executionpolicy", "-ep", "-windowstyle", "-w", "-version", "-v", "-inputformat", "-outputformat",
              "-configurationname", "-workingdirectory", "-wd", "-settingsfile", "-custompipename"}


def reads_program(name, args):
    """Whether an interpreter fed by a pipe reads its program from it: no code or module option (`-c`, `-e`, `-m`), and no script
    word first (the first word that is no option, skipping an option's value); `-`, `/dev/stdin` and `/dev/fd/0` are stdin.
    A word right after an option not known to take no value (INTERP_FLAGS, a `--name=value`) may be that option's value, so
    the program may still come from the pipe."""
    base = re.sub(r"[0-9.]+$", "", name).lower()
    shell = base in ("pwsh", "powershell")
    letters, flags = INTERP_CODE.get(base, ""), INTERP_FLAGS.get(base, "")
    i, maybe_value = 0, False
    while i < len(args):
        a = args[i]
        if a == "-":
            return True
        if a == "--":
            i += 1
            maybe_value = False
            break
        if not a.startswith("-"):
            break
        if shell and a.lower() in PWSH_CODE:
            return args[i + 1:i + 2] == ["-"]
        # `-i`, `-ic x`, `-ui`: letters before the first that takes a value (`-ci` is the code `i`)
        if not shell and a[1:2] != "-" and set(re.split(r"[%s]" % (letters + "WX"), a[1:])[0]) & set(INTERP_STDIN.get(base, "")):
            return True
        if not shell and a == "--interactive" and base in ("node", "nodejs"):
            return True
        if not shell and (a in ("--eval", "--print") or (a[-1] in letters and a[1:].isascii() and a[1:].isalpha())):
            return base in ("node", "nodejs") and node_interactive_after(base, args, i + 2)
        if a.lower() in PWSH_VALUE if shell else a in INTERP_VALUE.get(base, ()):
            i, maybe_value = i + 2, False
        else:
            i += 1
            maybe_value = not shell and not (a.startswith("--") and "=" in a) and not (
                a[1:2] != "-" and a[1:] and all(c in flags for c in a[1:]))
    return i >= len(args) or args[i] in ("-", "/dev/stdin", "/dev/fd/0") or maybe_value


# The opening quote of an argument of a shell, `eval`, `source` or `.`; every quantifier is bounded. A path may hold the
# quote the search before it ended at (`a"/bin/sh "`), so with a path a quote starts the word too.
ARG_QUOTE = lazy_regex(r"""(?:(?:^|[\s;&|(`])(?:\S{0,200}/)?|["']\S{0,200}/)(?:eval|source|\.|(?:ba|z|da|k|mk|a|c|tc)?sh|fish)(?=\s)[^;&|\n"']{0,200}["']""", re.I)
FETCH_WORD = lazy_regex(r"(?:curl|wget)(?=\s)", re.I)
SUBST_OPEN = lazy_regex(r"\$\(|`")
CLOSING = {'"': lazy_regex(r'(?<!\\)(?:\\\\)*(")'), "'": lazy_regex("(')")}


def arg_download(line):
    """A download substituted anywhere in the quoted argument of a shell (`bash -c "set -e; $(curl u)"`), read from the raw
    line, since the views hold no quotes. The argument ends at its own closing quote, so a quote of the other kind, or an
    escaped one, is part of it. Linear: the substitutions and the closing quotes are each found once for the whole line,
    then looked up per opening quote; a body matched from every opening quote is quadratic when `\"` opens and continues."""
    opens = set()  # where each `$(` or backquote that runs curl or wget starts
    for m in FETCH_WORD.finditer(line):
        i = m.start()
        if i and line[i - 1] == "/":  # `$(/usr/bin/curl`: the substitution opens in the path, or before it
            word = re.split(r"\s", line[max(0, i - 202):i])[-1]
            i -= len(word)
            opens.update(i + x.start() for x in SUBST_OPEN.finditer(word))
        before = line[max(0, i - 10):i].rstrip()
        i -= len(line[max(0, i - 10):i]) - len(before)
        if before.endswith("`"):
            opens.add(i - 1)
        elif before.endswith("$("):
            opens.add(i - 2)
    if not opens:
        return False
    opens, k = sorted(opens), 0
    closes = {}  # quote: [the positions of its closing quotes, the index of the first one not yet passed]
    m = ARG_QUOTE.search(line)
    while m:
        at, quote = m.end(), line[m.end() - 1]
        m = ARG_QUOTE.search(line, at - 1)
        while k < len(opens) and opens[k] < at:
            k += 1
        if k == len(opens):
            return False
        if quote not in closes:
            closes[quote] = [[x.start(1) for x in CLOSING[quote].finditer(line)], 0]
        ends, c = closes[quote]
        while c < len(ends) and ends[c] < at:
            c += 1
        closes[quote][1] = c
        if c == len(ends) or opens[k] < ends[c]:
            return True
    return False


def runs_download(line):
    """`curl`/`wget` piped into a shell (`curl u | sudo bash`) or handed to one (`bash <(curl u)`, `eval "$(curl u)"`)."""
    parts = re.split(r"([;&|()`])", line.replace("&&", ";").replace("||", ";").replace("|&", "|"))
    piped, before = False, []
    groups = []  # one entry per open `(` or `{`: whether a pipe feeds the group, so each command in it up to the close reads it
    for k in range(0, len(parts), 2):
        words = split_words(parts[k])
        delim = parts[k - 1] if k else ""
        if delim == ")" and groups:
            groups.pop()
        # `curl u | (sh)`: the bracket right after the pipe keeps the pipe; a command later in the group keeps it too.
        if delim != "|" and not (delim == "(" and not before):
            piped = bool(groups and groups[-1])
        if delim == "(" or BRACE_OPEN in parts[k]:
            groups.append(piped or bool(groups and groups[-1]))
        pos = exec_positions(words)
        names = [words[i].rsplit("/", 1)[-1] for i in pos]
        if piped and any(RUN_SHELL.fullmatch(n) for n in names):
            return True
        # An interpreter reading its program from the pipe: no script word, `-` or /dev/stdin. `python3 -m json.tool` reads data.
        if piped and any(RUN_INTERP.fullmatch(words[i].rsplit("/", 1)[-1]) and reads_program(words[i].rsplit("/", 1)[-1], words[i + 1:])
                         for i in pos):
            return True
        if any(n in FETCHERS for n in names):
            last = before[-1] if before else ""
            runner = any(RUN_SHELL.fullmatch(n) or n in ("eval", "source", ".")
                         for n in [before[i].rsplit("/", 1)[-1] for i in starts(before)])
            # `$(curl u)` or a backquoted `` `curl u` `` handed to a shell's -c, `eval` or `<(...)`.
            if delim in ("(", "`") and runner and (last.endswith("<") or last == "eval" or short(last, "c")):
                return True
            piped = True
        before = words
        if BRACE_CLOSE in parts[k] and groups:
            groups.pop()
    return False


# A test file of the project; one under node_modules/, vendor/ or .venv/ is a dependency's.
TEST_PATH_MAX = 4096  # a longer operand asks: it is no real path, and the check over it must stay linear
TEST_DIRS = {"tests", "test", "__tests__", "spec", "specs"}
DEP_DIRS = {"node_modules", "vendor", ".venv"}


class TestPath:
    """The test-file pattern as segment comparisons, so a name of many `.test.` pieces costs one pass (a regex was quadratic)."""
    __test__ = False

    @staticmethod
    def search(path):
        if len(path) > TEST_PATH_MAX:
            return True
        parts = path.split("/")
        base = parts[-1]
        if any(p in DEP_DIRS for p in parts[:-1]):
            return False
        if any(p in TEST_DIRS for p in parts):
            return True
        pieces = base.split(".")
        for i in range(1, len(pieces) - 1):  # `.test.`, `.spec.` or `.cy.` with something after it
            if pieces[i] in ("test", "spec", "cy") and (i + 2 < len(pieces) or pieces[-1] != ""):
                return True
        return ((base.startswith("test_") and base.endswith(".py") and len(base) >= 8) or base.endswith("_test.go"))


TEST_PATH = TestPath()
# A marker that skips or focuses a test (`it.skip(`, `@pytest.mark.skip`, Rust's `#[ignore]`); `model.fit(` is none.
SKIP_MARK = lazy_regex(r"\b(?:it|test|describe)\.(?:skip|skipIf|fixme)\(|(?<![\w.])(?:xit|xtest|xdescribe|fit|fdescribe)\(|"
                       r"\.only\(|@pytest\.mark\.(?:skip|xfail)|pytest\.skip\(|@unittest\.skip|@Disabled|@Ignore|\bt\.Skip|"
                       r"#\[ignore\b")
# A test runner's config; in TEST_EXCLUDE a bare `exclude` is no marker: ruff, mypy and Vite use it for other things.
TEST_CONFIG = lazy_regex(r"(^|/)(?:(?:jest|vitest|vite|playwright|cypress)\.config\.[cm]?[jt]s|pytest\.ini|tox\.ini|"
                         r"setup\.cfg|pyproject\.toml|conftest\.py|package\.json)$")
# pytest's `--ignore` counts only near pytest or addopts: `flake8 --ignore` and `nodemon --ignore` exclude no test.
TEST_EXCLUDE = lazy_regex(r"(?m)\b(?:testPathIgnorePatterns|modulePathIgnorePatterns|testIgnore|excludeSpecPattern|"
                          r"collect_ignore(?:_glob)?|norecursedirs)\b"
                          r"|^(?:(?=[^\n]*(?:pytest|addopts))[^\n]*?|[ \t]*[\"'])--(?:ignore(?:-glob)?|deselect)(?![\w-])")


def doc_file(path):
    """A Markdown file under a project's `docs/` or `doc/` (`docs/specs/x.md`), which is no test. Only a relative path on a
    line without expansions, since a view reads `$docs/x` as `docs/x`, and without a change of directory, which may lead
    into the tests (`cd tests && rm docs/x.md`). `tests/docs/x.md` is a fixture, so it stays a test."""
    if LINE["vars"] or LINE["cd"] or LINE["elsewhere"]:
        return False
    parts = path.split("/")
    first = next((p for p in parts[:-1] if p in TEST_DIRS or p in ("docs", "doc")), None)
    return path.endswith(".md") and first in ("docs", "doc") and not (path[0] in "/~" or ".." in parts)


def drops_tests(words, pos=None):
    """`rm`/`git rm` of a test file, or `mv` of one to `.bak`, `.disabled` or `.skip`; temp paths and doc_file() pass."""
    # A runner, a wrapper or git may run it in another directory (see doc_file()): any option before the `rm` may name one
    # (`git -C tests`, `pnpm --dir tests exec`, `sudo -D tests`), and npm reads its own after the command too.
    at = next((i for i, w in enumerate(words) if w.rsplit("/", 1)[-1].lower() in ("rm", "mv")), len(words))
    moved = (any(w.startswith("-") and w not in ("-c", "--") or w == "chroot" for w in words[:at])
             or any(w.startswith(("-C", "--chdir", "--prefix", "--dir", "--cwd")) for w in words[at:]))

    def test(path):
        return TEST_PATH.search(path) and (moved or not doc_file(path))
    pos = starts(words) if pos is None else pos
    for i in pos:
        name = words[i].rsplit("/", 1)[-1]
        if name not in ("rm", "mv"):  # the name first: see installs()
            continue
        for tail in readings(words[i + 1:]):
            args = [w for w in tail if not w.startswith("-") and not scratch(w)]
            if name == "rm" and any(test(a) for a in args):
                return True
            if name == "mv" and len(args) > 1 and re.search(r"\.(bak|disabled|skip)$", args[-1]) and any(
                    test(a) for a in args[:-1]):
                return True
    return any(sub == "rm" and any(test(x) for x in rest if not x.startswith("-"))
               for sub, rest in git_subs(words, pos))


# Facts about the Bash line that a view no longer shows (it drops `$`), set by main() before the scan.
LINE = {"cwd": None, "tmpdir": False, "cd": True, "vars": True, "pushvar": True, "elsewhere": True, "pushcfg": True,
        "substvar": True, "spaced": False, "dlsub": False, "hookspath": False, "fakeflag": False, "tarvar": False,
        "fakelist": False, "textsign": False, "feeds": True, "hidden": True, "glued": "",
        "kubespace": True, "tempvars": frozenset(), "made": frozenset(), "headers": frozenset()}
# Only `$TMPDIR`/`${TMPDIR}` before `/` or the word's end name the temp root; `${TMPDIR:-x}` is any other expansion.
TMPDIR_REF = lazy_regex(r"\$(?:TMPDIR|\{TMPDIR\})(?=[/\s'\";&|()<>`]|\\[\"ntr]|$)")
# A `git push` whose own command holds `$` or a backquote: the views drop `$`, so its refspec cannot be read.
# Each command is read word by word, once (a pattern tried from every `push` was quadratic on `push push …`).
PUSH_END = lazy_regex(r"[;&|\n]")
EXPANSION = lazy_regex(r"[$`]")
# A quoted string, an unclosed one to the end: always succeeds, so no scan is repeated from a later quote.
QUOTED_ANY = lazy_regex(r""""(?:[^"\\]|\\.)*(?:"|\Z)|'[^']*(?:'|\Z)""", re.S)
SHELL_WORD = lazy_regex(r"\S+")
# `git` in a view, then `--git-dir` or `--work-tree` anywhere after it: searched once from the first `git`.
GIT_START = lazy_regex(r"(?:^|[\s/])git(?=\s)")
GIT_ELSEWHERE = lazy_regex(r"\s(?:--git-dir|--work-tree)(?:[\s=]|$)")


def git_push_end(piece):
    """The index past the first `push` that is git's subcommand (past its global options), None without one. A word
    that expands (`"$d"`, `$(pwd)`) is skipped, so it does not stand in for the subcommand."""
    git = value = False
    for m in SHELL_WORD.finditer(piece):
        word = m.group(0).strip("\"'\\(){}`")
        if word.rsplit("/", 1)[-1].lower() in ("git", "$git"):
            git, value = True, False
        elif not git:
            continue
        elif value:
            value = False
        elif word.startswith("-"):
            value = word in GIT_GLOBAL_VALUE or word == "--config-env"
        elif word == "push":
            return m.end()
        elif not EXPANSION.search(word) and not word.endswith(")"):
            git = False
    return None


def push_var(cmd):
    """A `git push` whose own command (up to `;`, `&`, `|` or a newline) holds `$` or a backquote after it. Read twice:
    as written, for a command inside quotes (`sh -c "git push $B"`), and with each quoted string as one word, for an
    option value that holds spaces."""
    s = decoded(cmd)
    s = re.sub(r"\$\{IFS[^}\s]*\}|\$IFS", " ", cmd if s is None else s)
    for piece in PUSH_END.split(s):
        for reading in (piece, QUOTED_ANY.sub(lambda m: re.sub(r"\s", "_", m.group(0)), piece)):
            end = git_push_end(reading)
            if end is not None and EXPANSION.search(piece, end):
                return True
        # `git` spelled with quotes (`g"i"t`), as a default (`${GIT:-git}`) or in another language's call (`['git','push']`)
        bare = re.sub(r"\$\{[^}]{0,200}\}", lambda m: re.sub(r"\s", "_", m.group(0)), piece)
        bare = re.sub(r"\$\{\w{1,100}:?-([\w./-]{1,100})\}", r"\1", bare)
        for reading in (re.sub(r"[\"'\\]", "", bare), re.sub(r"[\[\](),\"'\\]", " ", bare)):
            end = git_push_end(reading)
            if end is not None and EXPANSION.search(reading, end):
                return True
    return False


def git_elsewhere(view_text):
    """`git` with `--git-dir` or `--work-tree` after it: the push may not be cwd's repository's."""
    m = GIT_START.search(view_text)
    return m is not None and GIT_ELSEWHERE.search(view_text, m.end()) is not None
# A file-descriptor copy (`2>&1`, `>&2`, `<&0`, `2>&-`): one redirect word whose target is attached.
FD_DUP = lazy_regex(r"((?:(?<!\d)\d+)?[<>])&(\d+-?|-)(?=[\s;&|()`]|$)")
# A redirect or pipe holding `&` left after FD_DUP (`&>`, `>& file`, `|&`): it splits an rm's words, so it asks.
AMP_REDIRECT = lazy_regex(r"[<>][&\x02]|[&\x02]>|\|&")
# Commands that hand an `rm` after them operands the line does not show (stdin, `:::` lists, find's matches).
FEEDERS = {"xargs", "parallel", "-exec", "-execdir"}
# Directories a tool regenerates: `rm -rf` of one inside the working directory passes when git ignores it.
REGEN = {"node_modules", ".venv", "dist", "build", ".next", "target", "__pycache__"}
REDIRECT_WORD = lazy_regex(r"\d*(?:>>?|<<<|<<?|>\||<>)[&\x02\x03]?|[&\x02]>>?")


def temp_roots():
    """A project `env` block reaches the hook, so $TMPDIR counts only inside /tmp, /var/tmp or /var/folders."""
    roots = {resolve(r) for r in ("/tmp", "/var/tmp")}
    t = os.environ.get("TMPDIR") or ""
    if os.path.isabs(t):
        r = resolve(t).rstrip("/")
        trusted = roots | {resolve("/var/folders")}
        if any(r.startswith(b.rstrip("/") + "/") for b in trusted):
            roots.add(r)
    return roots - {"/"}


def disposable(op):
    """An `rm -rf` operand inside a temp root, a directory the line made with `mktemp -d` or an ignored REGEN dir; with `$X`
    the view reads `/tmp/X`, so none is (see rm_expansions())."""
    if not op or LINE["hidden"] or re.search(r"[*?\[\]~]|(^|/)\.\.(/|$)", op):
        return False
    if op in LINE["made"]:  # the bare variable only: when mktemp fails it is empty, and `$d/x` names `/x`
        return True
    if op in LINE["glued"]:
        return False
    cwd = LINE["cwd"]
    here = resolve(cwd) if isinstance(cwd, str) and os.path.isabs(cwd) and os.path.isdir(cwd) else None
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
    real, roots = resolve(p), temp_roots()
    if real in roots or (here and (here + "/").startswith(real.rstrip("/") + "/")):  # a root, cwd or above it
        return False
    # a temp root as the working directory is no project of its own; a relative operand still asks there
    inside = bool(here) and real.startswith(here + "/") and not (here in roots and os.path.isabs(op))
    if not inside and any(real.startswith(r + "/") for r in roots):
        return True
    return inside and os.path.basename(os.path.normpath(p)) in REGEN and regen_ignored(real)


def regen_ignored(real):
    """Ignored and holding no tracked file (a tracked `build/` is source); a pass exception, so any git doubt is False."""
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


def unredirected(words, comment=False):
    """words without each redirect operator and its target; comment: also cut at the first word that starts with `#`."""
    out, skip = [], False
    for x in words:
        if skip:
            skip = False
        elif comment and x.startswith("#"):
            break
        elif REDIRECT_WORD.match(x):
            skip = REDIRECT_WORD.fullmatch(x) is not None  # the operator alone: its target is the next word
        else:
            out.append(x)
    return out


def readings(words):
    """The words a command takes as operands: without redirects and a comment. A view drops quotes, so a quoted `#` or
    `>` reads like a real one: when that reading drops anything, the words as they stand are read too."""
    plain = unredirected(words, True)
    return (plain,) if len(plain) == len(words) else (plain, words)


def removes_line(line, fed):
    """removes() with FD_DUP kept whole (`2>&1 /etc` shows `/etc`); an AMP_REDIRECT piece asks for any `rm -rf`."""
    for piece in re.split(r";|&&|\|\||[()`]", FD_DUP.sub(r"\1\2", line)):
        closed = AMP_REDIRECT.search(piece) is not None
        for seg in re.split(r"[&|]", piece):
            words = split_words(seg)
            if words and removes(words, set(exec_positions(words)), fed, closed):
                return True
    return False


def removes(words, at, fed, closed=False):
    """`rm` with recursive and force flags unless every operand is disposable(); after FEEDERS the operands are unknown."""
    found = [i for i, x in enumerate(words) if (i in at or fed) and re.search(r"(^|/)rm$", x)]
    for n, i in enumerate(found):
        rec = rmf = ended = False
        ops = []
        for x in unredirected(words[i + 1:found[n + 1] if n + 1 < len(found) else len(words)]):
            if not ended and x == "--":
                ended = True
            elif not ended and x.startswith("-") and len(x) > 1:
                rec = rec or long(x, "--recursive", 3) or cluster_has(x, "rR")
                rmf = rmf or long(x, "--force", 3) or cluster_has(x, "f")
            else:
                ops.append(x)
        fed_ops = any(w.rsplit("/", 1)[-1] in FEEDERS for w in words[:i])
        if rec and rmf and (closed or fed_ops or not (ops and all(safe(disposable, o) for o in ops))):
            return True
    return False


DEFAULT_BRANCHES = {"main", "master", "development", "develop", "dev"}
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
    """The branch checked out in push_dir(dirs), cached per directory; None on a detached HEAD or a git failure."""
    d = push_dir(dirs)
    if d is None:
        return None
    if d not in BRANCH:
        BRANCH[d] = None
        if os.path.isdir(d):
            BRANCH[d] = git_out(d, "symbolic-ref", "--short", "-q", "HEAD") or None
    return BRANCH[d]


PUSH_MODE = {}
UPSTREAM_MODES = {"upstream", "tracking"}


def git_out(d, *args):
    """The stripped stdout of one bounded git call in d (git_timeout()), "" when it fails."""
    code, out = devos().run_git("-C", d, *args, timeout=git_timeout())
    return out.decode("utf-8", "replace").strip() if code == 0 else ""


def push_mode(dirs=()):
    """push.default at push_dir(dirs), lower case, cached per directory; "" when unset or git fails."""
    d = push_dir(dirs)
    if d is None or not os.path.isdir(d):
        return ""
    if d not in PUSH_MODE:
        PUSH_MODE[d] = git_out(d, "config", "--get", "push.default").lower()
    return PUSH_MODE[d]


def upstream_default(branch, dirs=()):
    """Under push.default `upstream` (old name `tracking`) a push without destination goes to the branch's upstream."""
    if not branch or push_mode(dirs) not in UPSTREAM_MODES:
        return False
    merge = git_out(push_dir(dirs), "config", "--get", "branch.%s.merge" % branch)
    return re.sub(r"^refs/heads/", "", merge) in DEFAULT_BRANCHES


def matching_default(dirs=()):
    """Under push.default `matching` a push without a refspec updates every branch that exists locally and remotely."""
    if push_mode(dirs) != "matching":
        return False
    names = sorted(DEFAULT_BRANCHES)
    refs = git_out(push_dir(dirs), "for-each-ref", "--format=%(refname)",
                   *(["refs/heads/" + b for b in names] + ["refs/remotes/*/" + b for b in names])).split()
    local = {r[len("refs/heads/"):] for r in refs if r.startswith("refs/heads/")}
    remote = {r.rsplit("/", 1)[1] for r in refs if r.startswith("refs/remotes/")}
    return bool(local & remote)


def pushes_default(rest, dirs=()):
    """A `git push` that updates or deletes a default branch; a refspec or push.default the view cannot pin asks."""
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
    """scan()'s cost, computed linearly, so a command built to outlast the hook timeout is caught first."""
    total, fed = 0, shell_fed(line)
    for seg in re.split(r"[;&|()`]", line):
        words = split_words(seg)
        total += (len(words) if fed else len(exec_positions(words))) * len(words)
    return total


# Commands that may run text as code (`echo "npm i x" | sh`), with RUN_SHELL, RUN_INTERP and REMOTE.
TEXT_RUNNERS = {"eval", "source", ".", "xargs", "parallel", "su", "script", "trap", "alias"}
# Commands that hand the text they read to a shell (`| at now`, `| make -f -`).
LATE_RUNNERS = {"at", "batch", "make", "gmake"}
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
    """A command name that may run text as code; a line with one is scanned word by word."""
    return any(RUN_SHELL.fullmatch(n) or RUN_INTERP.fullmatch(n) or n in REMOTE or n in TEXT_RUNNERS for n in names)


def feeds_line(line):
    """feeds() over the commands of every segment, LATE_RUNNERS included."""
    segs = map(split_words, re.split(r"[;&|()`]", line))
    names = {words[i].rsplit("/", 1)[-1] for words in segs for i in exec_positions(words)}
    return feeds(names) or bool(names & LATE_RUNNERS)


def shell_fed(line):
    """A shell reading its script from a pipe (`| (sh)` too), a here-string or `<(…)`; then every word is a command."""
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
        if BRACE_OPEN in parts[k]:  # `{ cd /; sh; }`: the braces group like `(`
            groups.append(piped or bool(groups and groups[-1]))
        closes = BRACE_CLOSE in parts[k] and bool(groups)
        words = split_words(parts[k])
        if not words:
            if closes:
                groups.pop()
            continue
        pos = exec_positions(words)
        substituted = parts[k].rstrip().endswith("<") and parts[k + 1:k + 2] == ["("]
        fed = piped or bool(groups and groups[-1])
        if any(RUN_SHELL.fullmatch(words[i].rsplit("/", 1)[-1]) for i in pos) and (
                fed or substituted or any(w.startswith("<<<") for w in words)):
            return True
        piped = False
        if closes:
            groups.pop()
    return False


def find_xargs_rm(segs):
    """`find ... | xargs rm` (also `parallel`, and `git ls-files` as the lister): the operands come from the lister, so
    `rm -f` without `-r` still deletes what it matched."""
    seen = False
    for words, _, pos in segs:
        names = {words[i].rsplit("/", 1)[-1] for i in pos}
        if seen and names & {"xargs", "parallel"} and "rm" in names:
            return True
        seen = seen or "find" in names or ("git" in names and "ls-files" in words)
    return False


# `rm -f $(find . -type f)`: a view drops the `$`, so the substitution reads as `(find ...)`.
RM_LISTED = lazy_regex(r"(?:^|[^\w-])rm\s+(?:-\S+\s+)*[(`]\s*(?:find|git\s+ls-files)\b", re.I)


GIT_CONFIG_READS = ("--get", "--get-all", "--get-regexp", "--get-urlmatch", "--list", "-l")
GIT_CONFIG_WRITES = {"--unset", "--unset-all", "--add", "--replace-all", "--rename-section", "--remove-section", "-e", "--edit"}
HOOKS_KEY = "core.hookspath"
# The pieces of shell text: what starts a substitution, a redirect, an operator, a blank, a part of a word.
HOOK_PIECE = lazy_regex(
    r"(?P<comment>(?<![^\s;&|()<>])#[^\n]*)|(?P<ansi>\$'(?:[^'\\]|\\.)*'?)|(?P<sq>'[^']*'?)|(?P<subst>\$\(|[<>]\(|`)"
    r"|(?P<esc>\\.)|(?P<redir>\d*(?:&>>?|>&|<&|<<<|<<-?|>>|>\||<>|>|<))|(?P<op>&&|\|\||\|&|;;|[;&|\n()])|(?P<dq>\")"
    r"|(?P<gap>[ \t\r]+)|(?P<text>[^\s;&|()<>\\'\"`$#0-9]+|[0-9]+|.)", re.S)
HOOK_QUOTED = lazy_regex(r"(?P<esc>\\.)|(?P<subst>\$\(|`)|(?P<dq>\")|(?P<text>[^\\\"$`]+|.)", re.S)
# Commands that only print or search their words, and what may read their output from a pipe.
TEXT_READERS = {"grep", "egrep", "fgrep", "rg", "ag", "echo", "cat"}
TEXT_SINKS = TEXT_READERS | {"head", "tail", "wc", "sort", "uniq", "less", "more", "cut", "tr", "nl", "column", "jq", "git"}
GIT_READERS = {"log", "grep", "show", "diff"}
GROUP_OPEN, GROUP_CLOSE = {"{", "do", "if"}, {"}", "done", "fi"}
# A `sed -n` script that only prints the addressed lines: no `w`, `e` or anything else.
SED_ADDRESS = r"(?:[0-9]+|\$|/(?:[^/\\]|\\.)*/)"
SED_PRINT = lazy_regex(r"\s*%s(?:\s*,\s*%s)?\s*p\s*" % (SED_ADDRESS, SED_ADDRESS))


def sed_prints(args):
    """`sed -n <print script> files`: it prints the matched lines and writes nothing."""
    flags = [w for w in args if w.startswith("-")]
    ops = [w for w in args if not w.startswith("-")]
    quiet = ("--quiet", "--silent")
    return (bool(ops) and all(w in quiet or re.fullmatch(r"-[nErsz]+", w) for w in flags)
            and any(w in quiet or "n" in w for w in flags) and SED_PRINT.fullmatch(ops[0]) is not None)


def counts_only(words):
    """`grep -c`: its output is a number, so a substitution that takes it takes no text."""
    rest = command_words(words)[0]
    return bool(rest) and rest[0].rsplit("/", 1)[-1] in ("grep", "egrep", "fgrep", "rg") and bool({"-c", "--count"} & set(rest))


def runs_file(words, files):
    """A command that may run what a file holds: a shell, `source`, `.`, `eval`, or one of files itself."""
    return any(SHELL_RE.search(words[i].lower()) or words[i] in ("source", ".", "eval")
               or os.path.normpath(words[i]) in files for i in exec_positions(words))


def config_reads(rest):
    """`git config` words that only read core.hooksPath: a read flag or subcommand, or the key as the last operand."""
    ops, k = [], 0
    while k < len(rest):
        x = rest[k]
        k += 1
        if x == "--":
            ops += rest[k:]
            break
        if not ops and x in GIT_CONFIG_READS:
            return True
        if gce_value(x):
            k += 1
        elif not x.startswith("-"):
            ops.append(x)
    if ops[:1] in (["get"], ["list"]):
        return True
    return len(ops) == 1 and ops[0].lower() == HOOKS_KEY and not GIT_CONFIG_WRITES.intersection(rest)


def command_words(words):
    """The words of a command past its keywords and assignments (also through `env`), and those assignments."""
    k, assigned = 0, []
    while k < len(words) and (words[k] in KEYWORDS or words[k] in ("{", "}", "env", "done", "fi")
                              or ASSIGN_WORD.match(words[k])):
        if ASSIGN_WORD.match(words[k]):
            assigned.append(words[k])
        k += 1
    return words[k:], assigned


def mentions_hookspath(words):
    """What a command that names core.hooksPath does with it: "read" (a complete `git config` read, or a one-command
    setting that scan() reads), "text" (a reader prints or searches it), "bad" (anything else); None without a mention."""
    if not any(HOOKS_KEY in w.lower() for w in words):
        return None
    rest, assigned = command_words(words)
    named = [w for w in assigned if HOOKS_KEY in w.lower()]
    if not rest:
        return "bad"
    name = rest[0].rsplit("/", 1)[-1]
    if name != "git":
        reader = name in TEXT_READERS or (name in ("sed", "gsed") and sed_prints(rest[1:]))
        return "text" if reader and not named else "bad"
    if not all(w.startswith("GIT_CONFIG_") and HOOKS_KEY + "=" in w.lower() for w in named):
        return "bad"  # `GIT_CONFIG_KEY_0=core.hooksPath` sets it through two words: no `key=` for scan() to see
    j, settings = 1, list(named)
    while j < len(rest) and rest[j].startswith("-"):
        key, value = rest[j], None
        if key in ("-c", "--config-env"):
            value = rest[j + 1] if j + 1 < len(rest) else ""
        elif key.startswith("--config-env="):
            value = key[13:]
        if value is not None and HOOKS_KEY in value.lower():
            if not value.lower().startswith(HOOKS_KEY + "="):
                return "bad"
            settings.append(value)
        elif HOOKS_KEY in key.lower() and value is None:
            return "bad"
        j += 2 if key in GIT_GLOBAL_VALUE or key == "--config-env" else 1
    # scan() reads a one-command setting only when no quoted word or substitution before it cuts the view's command
    if settings and any(re.search(r"[;&|()`\n\x06]", w) for w in words[:len(words) - len(rest) + j]):
        return "bad"
    sub, args = (rest[j] if j < len(rest) else ""), rest[j + 1:]
    if not any(HOOKS_KEY in w.lower() for w in args):
        return "read"
    if sub == "config":
        return "read" if config_reads(args) else "bad"
    return "text" if sub in GIT_READERS else "bad"


class HookLine:
    """One command list being read: the line, or the inside of a substitution."""

    def __init__(self, closer="", piped=False, dirty=False):
        self.closer, self.piped, self.dirty, self.depth, self.quoted = closer, piped, dirty, 0, False
        self.words, self.word, self.target = [], None, False
        self.writing, self.outs = False, []  # the redirect being read writes a file; the files the command writes

    def add(self, text):
        self.word = [] if self.word is None else self.word
        self.word.append(text)

    def end_word(self):
        if self.word is not None:
            word = "".join(self.word)
            if not self.target:
                self.words.append(word)
            elif self.writing and word != "/dev/null" and not re.fullmatch(r"\d+|-", word):
                self.outs.append(word)
            self.word, self.target = None, False

    def end_command(self, sep, inside, files):
        """True when the command keeps the line asking. inside: it is in a substitution, whose output another takes.
        files: those a command wrote the key's text into, filled as the line is read."""
        self.end_word()
        words, self.words, self.target = self.words, [], False
        outs, self.outs = self.outs, []
        if files and words and runs_file(words, files):
            return True
        kind = mentions_hookspath(words) if words else None
        if words and self.piped and self.dirty:  # it reads a pipeline that printed the key
            name = command_words(words)[0][:1]
            if name and name[0].rsplit("/", 1)[-1] not in TEXT_SINKS:
                return True
        if kind == "bad" or (kind == "text" and inside and not counts_only(words)):
            return True
        self.dirty = self.dirty or kind == "text"
        if self.dirty:
            files.update(os.path.normpath(f) for f in outs)
        self.depth += sum((w in GROUP_OPEN) - (w in GROUP_CLOSE) for w in words[:2])
        if sep in ("|", "|&"):
            self.piped = True
        elif sep != "(" and (words or sep != "\n"):
            self.piped = self.piped and self.depth > 0
            if sep != ")" and self.depth <= 0:
                self.dirty = self.piped = False
        return False


def hides_hookspath(text):
    """The line names core.hooksPath anywhere but in a complete `git config` read, a text reader's own words or a
    one-command setting scan() sees: git may be out of its sight (a variable, a wrapper, another program), so it asks."""
    if HOOKS_KEY not in re.sub(r"[\\\"'${}]", "", text).lower():
        return False
    text = re.sub(r"\$\{IFS[^}\s]{0,100}\}|\$IFS", " ", text)
    stack, i, files = [HookLine()], 0, set()
    while i < len(text):
        frame = stack[-1]
        m = (HOOK_QUOTED if frame.quoted else HOOK_PIECE).match(text, i)
        i, kind, t = m.end(), m.lastgroup, m.group(0)
        if kind == "dq":
            frame.quoted = not frame.quoted
            frame.add("")
        elif kind == "subst" and not (t == "`" and frame.closer == "`"):
            frame.add("\x06")
            stack.append(HookLine("`" if t == "`" else ")", t == ">(", frame.dirty))
        elif kind == "subst" or (kind == "op" and t == ")" and frame.closer == ")" and not frame.depth):
            if frame.end_command(";", True, files):
                return True
            stack.pop()
        elif kind == "esc":
            frame.add("" if t[1] == "\n" else t[1])
        elif kind == "text":
            frame.add(t)
        elif kind == "sq":
            frame.add(t[1:-1])
        elif kind == "ansi":
            frame.add(ansi_c(t[2:-1]))
        elif kind == "gap":
            frame.end_word()
        elif kind == "redir":
            frame.end_word()
            frame.target = not t.endswith("<<<")  # a here-string is text the command gets
            frame.writing = ">" in t
        elif kind == "op":
            if frame.end_command(t, len(stack) > 1, files):
                return True
            frame.depth += (t == "(") - (t == ")")
    while stack:
        if stack[-1].end_command(";", len(stack) > 1, files):
            return True
        stack.pop()
    return False


def scan(line):
    """Yields each hit's REASONS key or (key, rule) in order, so a quieted hit does not hide a later one (loud())."""
    segs = []
    fed = shell_fed(line)
    for seg in re.split(r"[;&|()`]", line):
        words = split_words(seg)
        first = starts(words)
        segs.append((words, first, exec_positions(words, first)))  # once per segment: every check reads these
    names = {words[i].rsplit("/", 1)[-1] for words, _, pos in segs for i in pos}
    loose = feeds(names) or ("git" in names and any(git_runs(words, pos) for words, _, pos in segs))
    hooked = bool(names & HOOK_RUNNERS)
    if re.search(r"(^|/|[^\w-])rm\b", line, re.I) and removes_line(line, fed):
        yield "destroy"
    elif find_xargs_rm(segs) or RM_LISTED.search(line):
        yield "destroy"
    env_clean = ENV_CLEAN.search(line) is not None
    exported = exported_env(segs)
    for words, first, pos in segs:
        pm = sub = upd = git = push = force = skip = False
        pmops = 0  # operands after the package manager word, past option values
        drop = None  # no_operands(), read once a package manager is seen
        bypassed = False
        at = set(pos)
        ran = at - set(first)  # a command a runner runs (`npm exec -- rm`) is no install alias
        # The positions the per-category checks read: with text fed to a shell, every word that is not an option.
        cmd = sorted(at | {i for i, w in enumerate(words) if not w.startswith("-")}) if fed else pos
        if destroys(words, cmd, env_clean):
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
        runs_git = loose or any(GIT_WORD.search(words[i]) for i in at)
        for i, x in enumerate(words):
            bypass = NO_VERIFY.fullmatch(x) or x in ("HUSKY=0", "LEFTHOOK=0") or x.startswith("SKIP=")
            low = x.lower()
            setting = x.startswith("GIT_CONFIG_")
            if (bypass and (i in at or loose or hooked)) or ((setting or runs_git) and "core.hookspath=" in low):
                bypassed = True
            if GIT_WORD.search(x) and (i in at or loose):
                git = True
            if skip:
                skip = False
                continue
            if pm and x in PM_VALUE:
                skip = True
                continue
            if pm and drop is None:
                drop = no_operands(words)
            if sub and i not in drop and (not x.startswith("-") or x == "--latest"):
                sub = False
                yield "install"
            # After `run`/`exec`/`dlx` a word is a script (`npm run up`), unless that is a flag's value (`--cwd exec`).
            if pm and x in INSTALL and i not in ran and not (
                    i > 1 and words[i - 1] in ("run", "exec", "dlx") and not words[i - 2].startswith("-")):
                # A bare update counts only as the first operand (`npm run migrate up`); `bun upgrade` updates bun.
                sub, upd = True, x in PM_UPDATE and not pmops and not (pm == "bun" and x == "upgrade")
            if pm and not x.startswith("-") and i not in drop:
                pmops += 1
            if PM_WORD.search(x) and (i in at or loose):
                pm, pmops = x.rsplit("/", 1)[-1], 0
            if git and re.match(r"remote\.[^=]*\.push=\+", x.lower()):
                force = True
            if git and x == "push" and (i == 0 or words[i - 1] != "stash"):
                push = True
            elif push and (x in ("--force", "--mirror") or cluster_has(x, "f") or x.startswith("+")):
                force = True
        if gitconfig_exec(words, cmd, exported):
            yield "gitconfig", "gitconfig-exec"
        if bypassed:  # a push that skips its pre-push hook leaves the machine: no SOFT rule
            yield "noverify", "noverify-push" if push else "noverify"
        if sub and upd:  # `pnpm up`, `npm update --save`: no package followed, so every dependency moves
            yield "install", "install-update"
        if any(sub == "commit" and any(short(x, "n") for x in rest)
               for sub, rest in git_subs(words, None if loose else at)):
            yield "noverify"
        if force:
            yield "push"
        # Also after a force hit, so quieting `push` leaves the default-branch push asking.
        if push and any(sub == "push" and pushes_default(rest, dirs)
                        for sub, rest, dirs in git_subs(words, None if loose else at, where=True)):
            yield "pushdefault", "push-default"
    # Whole-line classes last, so a command the per-segment checks know keeps its own reason.
    if LINE["hookspath"]:  # a written or hidden hooks path may skip every later hook: no SOFT rule
        yield "noverify", "hookspath"
    if drops_data(line):
        yield "data", "sql-drop"
    if flushes_redis(line):
        yield "data", "redis-flush"
    if gh_mutates(line):
        yield "publish", "gh-api-graphql"
    if runs_download(line) or LINE["dlsub"]:
        yield "remote-code", "curl-pipe-shell"


def agent(raw):
    """This plugin's agent the call runs in; None in the main session (no agent_type) or another plugin's agent."""
    m = re.search(r'"agent_type"\s*:\s*"developer-os:([^"]*)"', raw)
    return m.group(1) if m else None


def read_only(raw):
    """True inside one of this plugin's read-only agents."""
    return agent(raw) in READ_ONLY


# A documentation file by its extension, or anything under a `docs/` or `doc/` directory of the project.
DOC_PATH = lazy_regex(r"\.(md|mdx|markdown|rst|adoc|asciidoc)$|(^|/)docs?/", re.I)
# Test support next to TEST_PATH: e2e suites, fixtures, mocks, snapshots, pytest's conftest.py.
QA_PATH = lazy_regex(r"(^|/)(e2e|cypress|specs?|fixtures|__fixtures__|__mocks__|__snapshots__)/|(^|/)conftest\.py$|\.snap$")
INSTRUCTIONS = {"claude.md", "agents.md"}


def out_of_scope(name, cwd, path):
    """A WRITERS agent edits outside its role; relative to the project root, so a parent named `docs` does not count."""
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


ANSI_C = lazy_regex(r"\\(?:x([0-9a-fA-F]{1,2})|u([0-9a-fA-F]{1,4})|U([0-9a-fA-F]{1,8})|([0-7]{1,3})|c(.)|(.))", re.S)
ANSI_C_BODY = lazy_regex(r"(?:[^\\']|\\.)*", re.S)
ANSI_C_CHAR = {"a": "\a", "b": "\b", "e": "\x1b", "E": "\x1b", "f": "\f", "n": "\n", "r": "\r", "t": "\t", "v": "\v"}


def ansi_c(body):
    """The text of a `$'...'` body, its escapes decoded."""
    def char(m):
        hexa = m.group(1) or m.group(2) or m.group(3)
        if hexa or m.group(4):
            code = int(hexa, 16) if hexa else int(m.group(4), 8) & 255
            return chr(code) if code <= 0x10ffff and not 0xd800 <= code < 0xe000 else "?"
        if m.group(5):
            return chr(ord(m.group(5)) & 31)
        return ANSI_C_CHAR.get(m.group(6), m.group(6))
    return ANSI_C.sub(char, body)


# Commands that run the text of every argument.
RUNS_ARGS = {"eval", "trap", "watch", "parallel"}


def option_values(w):
    """How many words a shell's short-option cluster takes: one per `o` or `O`, wherever it stands (`-coo a b`)."""
    return w.count("o") + w.count("O") if re.fullmatch(r"[-+][a-zA-Z]+", w) else 0


# The pieces of unquoted shell text: a descriptor copy (no separator), what ends a command, a group sign, blanks, a word.
RUN_PIECE = lazy_regex(r"[<>]&|&>|([;&|\n])|([()`])|(\s+)|((?:\\.|[^\s;&|()`<>\\])+|[<>\\])", re.S)


class RunText:
    """Reads a command's words in order and tells whether the quoted text that comes next is run as shell text: the script
    after a shell's own `-c` (past its options; not `python3 -c`), or an argument of RUNS_ARGS. Linear: no text is reread."""

    def __init__(self):
        self.word, self.shell = "", False
        self.command()

    def command(self):
        self.lead, self.script, self.value, self.args, self.after = True, False, False, False, False

    def end(self):
        w, self.word = self.word, ""
        if not w:
            return
        name = re.sub(r"[\\${}]", "", w).rsplit("/", 1)[-1].lower()
        self.after = name == "eval"
        if self.script:
            if self.value:
                self.value -= 1
            elif w[0] in "-+":
                self.value = option_values(w)  # `-o pipefail`
            else:
                self.script = False
        elif self.shell and short(w, "c"):
            self.script = True
            self.value = option_values(w)  # `-co pipefail`, `-oc pipefail`: the script comes after
        elif RUN_SHELL.fullmatch(name) or name == "su" or (re.search(r"[$`]", w) and not ASSIGN_WORD.fullmatch(w)):
            self.shell = True  # a word that expands (`$B`, `"$(which bash)"`, also after `timeout 5`) may name a shell
        if self.lead and name in RUNS_ARGS:
            self.args = True
        self.lead = self.lead and (name in PRECMD or name in KEYWORDS or name == "" or w[0] == "-" or ASSIGN_WORD.fullmatch(w) is not None)

    def quoted(self, text):
        """A quoted part of the current word."""
        self.word += re.sub(r"\s", "_", text)
        if len(self.word) > 256:  # a word built of many quoted parts: its first character and its end decide
            self.word = self.word[0] + self.word[-64:]

    def feed(self, text):
        for m in RUN_PIECE.finditer(text):
            if m.group(4):
                self.word += m.group(4)
                continue
            self.end()
            if m.group(1):
                self.shell = False
            if m.group(1) or m.group(2):
                self.command()

    def runs(self):
        return self.args or (self.after and not self.word.strip("$")) or (
            self.script and not self.value and self.word[:1] not in ("-", "+"))


def shell_word(s, i):
    """The text of the word that goes on at s[i], its quotes and escapes read, and the index after it; None when a quote is
    unclosed or a double-quoted part holds a command substitution."""
    out = []
    while i < len(s):
        c = s[i]
        if c == "\\":
            out.append(s[i + 1:i + 2])
            i += 2
        elif c == "'" or s.startswith("$'", i):
            j = s.find("'", i + 1) if c == "'" else ANSI_C_BODY.match(s, i + 2).end()
            if j < 0 or j >= len(s):
                return None
            out.append(s[i + 1:j] if c == "'" else ansi_c(s[i + 2:j]))
            i = j + 1
        elif c == '"':
            m = QUOTED.match(s, i)
            if not m or "$(" in m.group(0) or "`" in m.group(0):
                return None
            out.append(re.sub(r'\\(["\\$`])', r"\1", m.group(0)[1:-1]))
            i = m.end()
        elif re.match(r"[\s;&|()<>`]", c):
            break
        else:
            out.append(c)
            i += 1
    return "".join(out), i


def unquoted(cmd):
    """The command with quoted text unable to redirect; None when quoting is unclear, so the caller checks every view."""
    s = decoded(cmd)
    return None if s is None else unquoted_text(s)


def unquoted_text(s):
    """unquoted() of shell text no longer JSON-escaped."""
    if re.search(r"<<<|\|\s*(\S*/)?(?:(?:ba|z|da|k|mk|a|c|tc)?sh|fish)[0-9.]*(\s|$)", s, re.I):
        return None
    out, i, last, reader = [], 0, 0, RunText()
    while i < len(s):
        c = s[i]
        if c == "\\":
            out.append(s[i:i + 2])
            i += 2
            continue
        if c == "$" and s[i + 1:i + 2] == "$":  # the shell's pid: the quote after it is a plain one
            i += 2
            continue
        if c in "'\"" or (c == "$" and s[i + 1:i + 2] == "'"):
            reader.feed("".join(out[last:]))
            last = len(out)
            if reader.runs():  # whatever its quotes, the shell runs this text: its redirects count, by its own quoting
                word = shell_word(s, i)
                if word is None:
                    return None
                text, i = uncontinued(word[0], True), word[1]
                inner = unquoted_text(text)
                inner = re.sub("[\"']", "", text) if inner is None else inner
                # a command of its own, so a `cd` in it is seen: a subshell after `-c`, in this shell after `eval`
                out.append(" (%s) " % inner if reader.script else "; " + inner if reader.after else inner)
                reader.quoted("x")
                last = len(out)
                continue
        if c == "$" and s[i + 1:i + 2] == "'":  # `$'.ssh'`, `$'\x2essh'`: its text is part of the word, as below
            j = ANSI_C_BODY.match(s, i + 2).end()
            if j >= len(s):
                return None
            out.append(re.sub(r"[\s<>|;&()`]", "_", ansi_c(s[i + 2:j])))
            reader.quoted(out[-1])
            last = len(out)
            i = j + 1
            continue
        if c == "'":
            j = s.find("'", i + 1)
            if j < 0:
                return None
            # The body stays part of its word (`~/'.ssh'/k`) and one word (`--jq '.a | .b'`): no blank or operator survives.
            out.append(re.sub(r"[\s<>|;&()`]", "_", s[i + 1:j]))
            reader.quoted(out[-1])
            last = len(out)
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
            # One word, as a single-quoted body: a `&` or `;` in a URL must not cut its command (`curl "x?a&b" -d @f`).
            out.append(re.sub(r"[\s<>|;&()]", "_", body))
            reader.quoted(body)
            last = len(out)
            i = j + 1
            continue
        out.append(c)
        i += 1
    return re.sub(r"[\"\\${}]", "", "".join(out))


# `-m "$(cat <<'EOF'` or `<<"EOF"`, up to the end of the delimiter line.
HEREDOC = lazy_regex(r"""(\s(?:-[a-zA-Z]*m|--message)(?:=|\s+))"\$\(\s*cat\s+<<(-?)\s*(['"])(\w+)\3[ \t]*\n""")


def in_commit(s, at):
    """The command that holds `at` is `git commit`; a quoted `;` before `at` reads as no commit, so the value is scanned."""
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
    """`git commit -m "$(cat <<'EOF' ... EOF\\n)"` becomes `-m x` when only `)"` follows the delimiter line."""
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
    return quoted[0] == '"' and ("$(" in quoted or "`" in quoted)


# A shell word after spaces, tabs or a backslash-newline; a bare newline or an operator ends the command.
WORD = lazy_regex(r"""(?:[ \t]|\\\n)+((?:[^\s;&|()<>"'`\\]+|\\[^\n]|"(?:[^"\\]|\\.)*"|'[^']*')+)""")
QUOTED = lazy_regex(r""""(?:[^"\\]|\\.)*"|'[^']*'""")
# (command, its subcommands whose option values are text, those options).
TEXT_OPTIONS = {"git": ({"commit", "tag", "stash", "merge", "log", "notes"},
                        lazy_regex(r"-[a-zA-Z]*m|-F|--message|--file|--grep")),
                "gh": ({"pr", "issue", "release"}, lazy_regex(r"-[tbn]|--title|--body|--notes"))}
TEXT_GLOBAL = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--attr-source", "--config-env", "-R", "--repo"}


def texts(s):
    """Each quoted TEXT_OPTIONS value becomes `x`, unless the shell runs part of it (runs())."""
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


# A package manager that is the command of its segment, past plain `NAME=value` words.
PM_START = lazy_regex(r"(?:^|(?<=[;&|(])|(?<=\n)(?<!\\\n))[ \t]*(?:[A-Za-z_]\w*=[\w./:@%+,-]*[ \t]+)*"
                      r"(?:[^\s;&|()<>\"'`=]*/)?(?:npm|pnpm|yarn|bun)(?=\s)")
TEST_WORD = lazy_regex(r"(?:.*/)?(?:test(?::[\w:.-]+)?|jest|vitest|playwright)")
TEST_NAME = lazy_regex(r"(-t|--grep|--testNamePattern)(=?)(.*)", re.S)
# What puts the quotes of QUOTED_SPAN out of step with the shell, or runs a part of a quoted word.
QUOTES_UNSURE = lazy_regex(r"\$[('\"]|`|<<")
# A character that means something to a shell which reads the quoted name again.
NAME_UNSAFE = lazy_regex(r"[;&|()<>$`\\\n]")
# Redirects that write no file: a descriptor copy and `/dev/null`.
NO_FILE = lazy_regex(r"(?:>&\s*(?:\d+-?|-)|&?>>?\s*/dev/null)(?![^\s;&|()])")


def runs_variable(s):
    """A variable or substitution in command position (`| ${RUNNER}`), which may be any command. s is the shell's text."""
    if "$" not in s:
        return False
    for seg in re.split(r"[;&|()`\n]", s):
        if "$" in seg:
            words = [w for w in unredirected(re.sub(r"[\"'\\]", "", seg).split()) if w not in ("{", "}")]
            if any("$" in words[i] and not ASSIGN_WORD.fullmatch(words[i]) for i in exec_positions(words)):
                return True
    return False


def rereads(s):
    """Whether anything on the line may read its text again as code: a word that names a shell, an interpreter or another
    feeder, wherever it stands, an unknown command or a redirect into a file. s is the shell's text."""
    names = {w.rsplit("/", 1)[-1].lower() for w in re.split(r"[\s;&|()<>`{}=,]+", re.sub(r"[\"'\\$]", "", s))}
    return feeds(names) or bool(names & (LATE_RUNNERS | {"watch"})) or ">" in NO_FILE.sub("", s) or runs_variable(s)


def test_names(s):
    """The quoted name of the test to run (`npm test -- -t "remove item"`) becomes `x`: the runner gets it as one argument.
    Only one with a space and no NAME_UNSAFE character in it, which no package manager reads as a subcommand, on a line
    where nothing rereads() it. The test runner's word comes right after the package manager, its options, `run` or `exec`:
    a later `test` is another program's argument (`pnpm exec ssh test -t "rm -rf build now"`). A line with a `#`, which
    QUOTED_SPAN may take for a comment the shell does not see, or with a newline is left as it is."""
    if "#" in s or "\n" in s or not PM_START.search(s) or QUOTES_UNSURE.search(s):
        return s
    spans = [m.span() for m in QUOTED_SPAN.finditer(s) if m.group(0)[0] != "\\"]
    out, last, at = [], 0, 0
    for m in PM_START.finditer(s):
        while at < len(spans) and spans[at][1] <= m.start():
            at += 1
        if m.start() < last or (at < len(spans) and spans[at][0] < m.end()):  # read already, or text in quotes
            continue
        p, runs_test, valued = m.end(), False, False
        pm_values = CLI_VALUE.get(m.group(0).split()[-1].rsplit("/", 1)[-1], PM_VALUE)
        runner, skip = True, False  # the next operand may be the runner; the next word is an option's value
        while True:
            w = WORD.match(s, p)
            if not w:
                break
            p, word = w.end(), w.group(1)
            name = TEST_NAME.fullmatch(word)
            value = word if valued else name.group(3) if name and name.group(2) else ""
            if runs_test and QUOTED.fullmatch(value) and re.search(r"\s", value) and not NAME_UNSAFE.search(value):
                out += [s[last:p - len(value)], "x"]
                last = p
            valued = name is not None and not name.group(2) and not name.group(3)
            if skip:
                skip = False
            elif runner and word.startswith("-"):
                skip = word in pm_values
            elif runner and word not in ("run", "exec"):
                runner, runs_test = False, TEST_WORD.fullmatch(word) is not None
        if last < p:
            out.append(s[last:p])
            last = p
    named = "".join(out) + s[last:]
    return s if named == s or rereads(named) else named


# Commands that never run the text they read: a quoted-delimiter heredoc into them is data (`gh` only without `api`).
INERT = {"cat", "tee", "git", "gh", "echo", "printf", "cd", "mkdir", "ls", "pwd", "true", "wc", "head", "tail", "grep",
         "rg", "sort", "diff"}
HEREDOC_OP = lazy_regex(r"<<(-?)[ \t]*(?:'(\w+)'|\"(\w+)\"|\\?(\w+))")


def bodies(s):
    """Heredoc bodies removed when every command is INERT: a quoted delimiter, or an unquoted one whose body holds nothing the
    shell expands (`$`, a backquote, a backslash); anything unclear leaves the command as is."""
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
            if not m:
                return s
            pending.append((m.group(1), m.group(2) or m.group(3) or m.group(4), m.group(4) is not None))
            i = m.end()
            continue
        elif c == "\n" and pending:
            i += 1
            for tabs, delim, expands in pending:
                j = i
                while True:
                    e = s.find("\n", j)
                    e = n if e < 0 else e
                    if (s[j:e].lstrip("\t") if tabs else s[j:e]) == delim:
                        break
                    if e >= n:
                        return s
                    j = e + 1
                if expands and re.search(r"[$`\\]", s[i:e]):  # an unquoted delimiter: the shell expands this body, so it stays
                    return s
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
            words = split_words(seg)
            for k in exec_positions(words):
                name = words[k].rsplit("/", 1)[-1]
                if not re.fullmatch(r"[A-Za-z_]\w*=.*|#.*", name) and (name not in INERT or not builtin(name, words[k + 1:])):
                    return s
    return t


# git and gh subcommands that read a heredoc as data; an alias (`git -c alias.x='!sh' x`, a `gh` alias) may run it.
GIT_INERT = {"commit", "tag", "notes", "stash", "merge", "log", "show", "diff", "status", "add", "push", "fetch",
             "hash-object", "apply", "am", "branch", "switch", "checkout", "rev-parse"}


def builtin(name, rest):
    """For `git`/`gh`, a subcommand that runs no text; `git -c` or `--config-env` can define an alias, so it is none."""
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
    """The command without the text the shell never runs, each scoped to its own command; still JSON-escaped."""
    try:
        s = json.loads('"%s"' % cmd)
    except ValueError:
        return cmd
    t = heredocs(s) if "commit" in s else s
    t = bodies(test_names(texts(t)))
    return cmd if t == s else json.dumps(t, ensure_ascii=False)[1:-1]


def joined(cmd):
    """A quoted newline becomes a space, so `git -c x.y="a\\nb" push -f` stays one command; still JSON-escaped."""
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


TEMP_ASSIGN = lazy_regex(r"[ \t\n]*(?:export[ \t]+)?([A-Za-z_]\w*)=(\"?)\$\(mktemp -d(?: -t [\w.-]+)?\)\2[ \t]*"
                         r"(?:;|&&|\n|$)")
PLAIN_ASSIGN = lazy_regex(r"[ \t\n]*(?:export[ \t]+)?(?!PATH=)[A-Za-z_]\w*=(?:[\w./:@%+,-]|'[^']*'|\"[^\"$`\\]*\")*[ \t]*"
                          r"(?:;|&&|\n)")
# What may redefine `mktemp`, a name or TMPDIR behind the line's back, or split an unquoted `$name` into other paths (IFS).
TEMP_UNSURE = lazy_regex(r"(?<!\w)IFS(?!\w)|(?:^|[\s;&|()`])(?:source|eval|alias)(?=\s)|(?:^|[;&|()`\n{]|\b(?:then|do|else)\b)[ \t]*\.(?=\s)"
                         r"|mktemp[ \t]*\(|\bfunction[ \t]+mktemp|(?<![$\w{])TMPDIR|\$\{TMPDIR(?!\})")


def temp_vars(s):
    """The names whose `$name` or `${name}` is a directory the line itself makes with `mktemp -d`, so a view's `name/...`
    is scratch. s is the shell's text. The assignment counts only where it surely runs: first on the line or after other
    plain assignments. Each name is set once and nowhere else mentioned but as such an expansion: a second assignment,
    `read name`, a literal path `name/x`, `${name/...}` or a single-quoted `'$name'` keeps it unknown. A line that may
    redefine things (TEMP_UNSURE) or makes a link has none: either may lead the directory out of the temp roots."""
    if "mktemp" not in s or TEMP_UNSURE.search(s) or LINKING.search(s):
        return frozenset()
    quoted = [q for q in QUOTED_ANY.findall(s) if q.startswith("'")]
    found, made, at = set(), [], 0
    while True:
        m = TEMP_ASSIGN.match(s, at)
        if m:
            made.append(m)
        else:
            m = PLAIN_ASSIGN.match(s, at)
        if not m:
            break
        at = m.end()
        if len(made) > 32:  # each name is searched for over the whole line: past these, none is known
            return frozenset()
    for m in made:
        name = m.group(1)
        if name in ("HOME", "PWD", "OLDPWD"):
            continue
        use = re.compile(r"\$\{?%s(?!\w)" % name)
        first = use.search(s)
        if (len(re.findall(r"(?<![\w$-])(?<!\$\{)%s(?!\w)" % name, s)) == 1 and not (first and first.start() < m.start())
                and not re.search(r"\\\$\{?%s(?!\w)|(?<![\w-])-[A-Za-z]+%s/|\$\{%s(?![\w}])|\$%s[\[:]" % ((name,) * 4), s)
                and not any(use.search(q) for q in quoted)):
            found.add(name)
    return frozenset(found)


# A name an `rm -rf` may trust: lower case first, or one of these usual forms, since shells set most capital names (REPLY).
RM_NAME = lazy_regex(r"[a-z]\w*|TMP|DIR|WORKDIR|[A-Z]+_DIR")
# Lower-case names that bash or zsh sets or gives a meaning.
SHELL_SETS = {"aliases", "argv", "auto_resume", "builtins", "cdpath", "commands", "compstate", "curcontext", "dirstack",
              "epochtime", "errnos", "fignore", "fpath", "functions", "functrace", "galiases", "histchars", "history",
              "historywords", "jobdirs", "jobstates", "jobtexts", "keymaps", "langinfo", "mailpath", "manpath", "mapfile",
              "match", "mbegin", "mend", "module_path", "modules", "nameddirs", "options", "parameters", "path",
              "patchars", "pipestatus", "prompt", "psvar", "reply", "reswords", "saliases", "signals", "stat", "status",
              "sysparams", "termcap", "terminfo", "userdirs", "usergroups", "watch", "widgets", "words"}
# Builtins that may set a variable whose name the line does not show as a word of its own (`read -ad`, `export d"ir"=x`).
SETTERS = {"source", "eval", "alias", "read", "getopts", "mapfile", "readarray", "export", "declare", "typeset", "local",
           "readonly", "unset", "vared", "sysread", "zparseopts", "zstat", "getln"}
SETS_WITH = {"printf": "v", "print": "v", "wait": "p"}  # the option after which one of these sets a variable
SEGMENT_WORD = lazy_regex(r"[<>]+|[^\s,<>]+")


def may_set(s):
    """Whether a command of s (shell text without quotes and backslashes) may set a variable behind the line's back: one of
    SETTERS anywhere, an option of SETS_WITH, or a lone `.` that may be the command and not an operand (`cp -r . x`)."""
    for seg in re.split(r"[;&|()`\n{}]", re.sub(r"[<>][&|]|&>", ">", s)):
        words = SEGMENT_WORD.findall(seg)
        if not SETTERS.isdisjoint(words):
            return True
        for name, letter in SETS_WITH.items():
            if name in words and any(w[0] == "-" and letter in w for w in words):
                return True
        # an operand only after a plain command name: not first, nor after a keyword, a wrapper, `A=1` or a redirect
        if "." in words and (words[0] in PRECMD | KEYWORDS | {"repeat"} or not re.fullmatch(r"[A-Za-z][\w-]*", words[0])):
            return True
    return False


def rm_made(s):
    """The temp_vars() names an `rm -rf` may trust. A miss here deletes a directory, so this fails towards asking: a plain
    name the shell never sets (RM_NAME), written once also when quotes and backslashes are gone, on a line without a
    heredoc (another shell may run its text), a comment or escape that puts single quotes out of step, or may_set()."""
    names = [n for n in temp_vars(s) if RM_NAME.fullmatch(n) and n not in SHELL_SETS]
    if not names or "<<" in s or ("'" in s and ("#" in s or "\\'" in s)):
        return frozenset()
    bare = re.sub(r"[\"'\\]", "", s)
    if TEMP_UNSURE.search(bare) or LINKING.search(bare) or may_set(bare):
        return frozenset()
    return frozenset(n for n in names if len(re.findall(r"(?<![\w$-])(?<!\$\{)%s(?!\w)" % n, bare)) == 1)


# Names besides RM_NAME that no shell sets, for a write below the directory.
WRITE_NAME = lazy_regex(r"[A-Z]|OUT|WORK|SCRATCH")
# In text without quotes: a search, whose words are patterns, and a `read` or `export` that shows every name it sets.
# A `read` may end in one redirect; an option after it (`read <f -ad`) is none of its names, so it stays.
SHOWN = lazy_regex(r"(?:(?<=[;&|(\n])|^)[ \t]*(?:(?:if|while|until|then|do|else|!)[ \t]+){0,3}"
                   r"(?:[ef]?grep|rg|git[ \t]+grep)[ \t][^;&|()`\n]*"
                   r"|(?<![\w.-])read(?:[ \t]+-r)?(?:[ \t]+[A-Za-z_]\w*){0,16}"
                   r"(?=[ \t]*(?:<(?:<<)?(?![<(])[ \t]*[^\s;&|()<>]+[ \t]*)?(?:[;|\n]|&(?!>)|$))"
                   r"|(?<![\w.-])export[ \t]+[A-Za-z_]\w*=(?:\$\(mktemp[^()]*\)|[\w./:@%+-]*)(?=[ \t]*(?:[;|\n]|&(?!>)|$))")
HEREDOC_SIGN = lazy_regex(r"(?<!<)<<(?!<)")


def write_made(s):
    """The temp_vars() names a read-only agent may write below. Like rm_made(), but a miss writes a file and deletes
    nothing, so what plain scratch work holds passes: a heredoc, a comment, quoted text and the SHOWN commands."""
    names = [n for n in temp_vars(s) if (RM_NAME.fullmatch(n) or WRITE_NAME.fullmatch(n)) and n not in SHELL_SETS]
    if not names:
        return frozenset()
    bare = re.sub(r"[\"'\\]", "", s)
    text = s
    # quoted text with a blank or an operator is no command word; a `#`, backslash or heredoc may put the quotes out of step
    if "#" not in s and "\\" not in s and not HEREDOC_SIGN.search(s):
        text = QUOTED_ANY.sub(lambda m: "x" if re.search(r"[\s;&|()]", m.group(0)) else m.group(0), s)
    text = SHOWN.sub("", re.sub(r"[\"'\\]", "", text))
    if TEMP_UNSURE.search(text) or LINKING.search(text) or may_set(text):
        return frozenset()
    return frozenset(n for n in names if len(re.findall(r"(?<![\w$-])(?<!\$\{)%s(?!\w)" % n, bare)) == 1)


GLUED_MAX = 4096  # disposable() searches these words once per operand


def rm_expansions(flat):
    """What disposable() needs to know of the line's expansions, which the views drop: `hidden`, one that may name any path;
    `made`, the rm_made() names; `glued`, the words that hold a `$?`, `$$`, `$!` or a made name, as a view reads them:
    `node_modules$$` reads `node_modules`, so such a word is no literal operand."""
    s = decoded(TMPDIR_REF.sub("TMPDIR", flat))
    if s is None:
        return {"hidden": True, "made": frozenset(), "glued": ""}
    made = rm_made(decoded(flat) or "")
    known = r"(?<!\\)\$[?$!]"
    if made:
        names = "|".join(sorted(made))
        s = re.sub(r"(?<![\w$-])(?:%s)=\"?\$\(mktemp -d(?: -t [\w.-]+)?\)" % names, "", s)
        known += r"|\$(?:(?:%s)(?!\w)|\{(?:%s)\})" % (names, names)
    known = re.compile(known)
    words = [re.sub(r"[\"'\\${},]", "", w) for w in re.split(r"[\s;&|()<>`]+", s) if "$" in w and known.search(w)]
    glued = "\n".join(words)
    return {"hidden": EXPANSION.search(known.sub("", s)) is not None or len(glued) > GLUED_MAX, "made": made, "glued": glued}


def scratch(path):
    t = os.path.normpath(path)
    if t in ("/dev/null", "/dev/stdout", "/dev/stderr") or t.startswith("/dev/fd/") or t.split("/", 1)[0] in LINE["tempvars"]:
        return True
    if not (t + "/").startswith(TEMP):
        return False
    if t.startswith("TMPDIR"):  # a view's `$TMPDIR`: no directory to resolve
        return True
    # a link inside a temp root may lead out of it (`ln -s /repo /tmp/p`): the path counts where it resolves to
    return (resolve(t) + "/").startswith(TEMP + ("/private/var/folders/", "/private/var/tmp/"))


# A redirect's `&` sign or marker, and the word after it.
REDIRECT = lazy_regex(r"(?<![<=-])>[>|]?\s*([&\x02\x03]?)\s*([^\s;&|()<>\x02\x03]*)")


def redirect_files(line):
    """The words a redirect writes; a descriptor copy (`2>&1`, `>&-`), `=>` and `->` are none."""
    for m in REDIRECT.finditer(line):
        word = m.group(2)
        if word and not (m.group(1) and (word.isdigit() or word == "-")):
            yield word


def redirects(line):
    """A redirect into a file that is not scratch."""
    return any(not scratch(w) for w in redirect_files(line))


def writes(line):
    """A command in any segment that writes outside scratch or changes git state."""
    for seg in re.split(r"[;&|()`]", line):
        words = unredirected(split_words(seg))  # redirects() judges the redirect targets
        pos = exec_positions(words)
        if rewrites(words, pos):
            return True
        for i in pos:
            x = words[i]
            name = x.rsplit("/", 1)[-1]
            if name in WRITE_BIN:
                # a comment cuts the operands only: a view reads a quoted `#` as one, and it must hide no flag
                args = [w for w in unredirected(words[i + 1:], True) if not w.startswith("-")]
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
                    # mv removes its sources, so each operand is written; with one, a feeder gives it the other
                    # (`xargs -I{} mv {} /tmp/x`, whose `{}` a view drops)
                    if name == "mv" and len(args) < 2:
                        return True
                    args = args if name == "mv" else args[-1:]
                if not args or not all(scratch(a) for a in args):
                    return True
            if name in ("sed", "gsed", "perl") and any(in_place(w) for w in words[i + 1:]):
                return True
    return False


def in_place(w):
    """An in-place edit option of sed (`-i`, `-ni`, `--in-place`, GNU's `--in-p…` prefix of it, with or without `=suffix`) or perl
    (`-pi`); perl's -M/-m/-I take a module or path (`-MList::Util`)."""
    name = w.partition("=")[0]
    return (len(name) >= 6 and "--in-place".startswith(name)) or re.match(r"-(?![MmI])[a-zA-Z]*i", w) is not None


SEARCHES = {"grep", "egrep", "fgrep", "rg", "diff"}
# `git grep -O<pager>` and `rg --pre <command>` run a program.
SEARCH_RUNS = lazy_regex(r"-[A-Za-z]*O|--op|--pre")


def only_searches(words, pos):
    """Every command of the segment is a search or a diff, whose words are text (`grep -rn "eslint --fix"`, `git diff -u
    HEAD -- test`), and nothing on the line may run that text: a feeder, a command substitution or a variable in command
    position (LINE["feeds"])."""
    names = [words[i].rsplit("/", 1)[-1] for i in pos if words[i] not in KEYWORDS]
    return (bool(names) and not LINE["feeds"] and all(n in SEARCHES or n == "git" for n in names)
            and all(sub in GIT_READERS for sub, _ in git_subs(words, pos))
            and not any(SEARCH_RUNS.match(w) for w in words))


def rewrites(words, pos, allowed=frozenset()):
    """A rewriting tool run, `gh pr checkout` or a git write in one segment; allowed passes unless whole_tree()."""
    if (any(w.split("=")[0] in FIX_FLAGS for w in words) or (
            {"-u", "--update"} & set(words) and TEST_RUNNERS & {w.rsplit("/", 1)[-1] for w in words})) and not only_searches(
                words, pos):
        return True
    if any(words[i].rsplit("/", 1)[-1] == "gh" and words[i + 1:i + 3] == ["pr", "checkout"] for i in pos):
        return True
    return any(git_writes(sub, rest) and not (sub in allowed and not whole_tree(sub, rest))
               for sub, rest in git_subs(words, pos))


def whole_tree(sub, rest):
    """`git add` of the whole tree (ADD_ALL, an operand also normalized: `./`, `./.` and `src/..` are `.`), or `git commit
    -a`/`--all` (also in a cluster such as `-am`)."""
    if sub == "add":
        return bool(ADD_ALL & (set(rest) | {os.path.normpath(w) for w in rest if w and not w.startswith("-")}))
    return sub == "commit" and any(w == "--all" or (LETTER_CLUSTER.fullmatch(w) is not None and "a" in w[1:]) for w in rest)


def writer_git(line, name=None):
    """rewrites() in any segment, past the agent's WRITER_GIT."""
    allowed = WRITER_GIT.get(name, frozenset())
    for seg in re.split(r"[;&|()`]", line):
        words = split_words(seg)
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
EXPANDS = lazy_regex(r"\$\(|`|\$\{|\$[A-Za-z_]")
# The two download tools' options, read by one parser (fetch_options()). A long option is named `--x`, a short one `-x`.
# value: short options that take a value (the rest of the cluster, or the next word); flags: short options without one
# that matter here. posix: `--` ends the options and a short option's value word is read as no option of its own (curl);
# wget reads every word. send: prefixes of an option that sends; method and header: options that send by their value
# (a method other than GET or HEAD, a header read from `@file`). saved and logs: options whose value is a file written;
# remote: prefixes of an option that names the file after the URL. now: a write is the verdict at once, so a send after
# it is not looked at (curl); else every option is read, a send wins, and without a saved option the URL's file lands in
# the directory (wget).
FETCH = {
    "curl": {
        "value": frozenset("AbcCdDeEFHKmoPQrtTuUwxXYyz"), "flags": "O", "posix": True, "now": True,
        "send": ("--data", "--json", "--form", "--upload-file", "--config", "--url-query", "--variable",
                 "-d", "-F", "-T", "-K"),
        "method": ("--request", "-X"), "header": ("--header", "-H"),
        "saved": frozenset(("--output", "--dump-header", "--cookie-jar", "--trace", "--trace-ascii", "--stderr",
                            "--output-dir", "--libcurl", "-o", "-D", "-c")),
        "logs": frozenset(), "remote": ("--remote-name", "-O"),
    },
    "wget": {
        "value": frozenset("OoaPietTwQUBlARDXI"), "flags": "", "posix": False, "now": False,
        "send": ("--post-", "--body-", "--method", "--input-file", "--execute", "--config", "-i", "-e"),
        "method": (), "header": (),
        "saved": frozenset(("--output-document", "--directory-prefix", "-O", "-P")),
        "logs": frozenset(("--output-file", "--append-output", "-o", "-a")), "remote": (),
    },
}


def fetch_options(tool, rest):
    """(option, value) per option of a curl or wget; value is None for a short flag, and "" when it is missing."""
    spec, k = FETCH[tool], 0
    while k < len(rest) and not (spec["posix"] and rest[k] == "--"):
        x, nxt = rest[k], rest[k + 1] if k + 1 < len(rest) else ""
        k += 1
        if x.startswith("--"):
            name, eq, value = x.partition("=")
            yield name, value if eq else nxt
        elif x.startswith("-"):
            for j, c in enumerate(x[1:], 1):
                if c in spec["value"]:
                    yield "-" + c, x[j + 1:] or nxt
                    k += 1 if spec["posix"] and not x[j + 1:] else 0
                    break
                if c in spec["flags"]:
                    yield "-" + c, None


def fetch_sends(tool, rest, outputs=True):
    """(REASONS key, rule) for a curl or wget that sends ("egress") or writes outside scratch ("readonly"; wget's
    `--spider` saves nothing); else None. outputs=False: only a send, so no write hides a later one."""
    spec = FETCH[tool]
    out = lambda v: v != "-" and not scratch(v)
    saved, logs = [], []
    for name, value in fetch_options(tool, rest):
        if name.startswith(spec["send"]) or (name in spec["method"] and value.upper() not in ("GET", "HEAD")) or (
                name in spec["header"] and value.startswith("@")):
            return "egress", tool + "-send"
        if outputs and spec["now"] and (name.startswith(spec["remote"]) or (name in spec["saved"] and out(value))):
            return "readonly", tool + "-output"
        if name in spec["saved"]:
            saved.append(value)
        elif name in spec["logs"]:
            logs.append(value)
    if spec["now"] or not outputs:
        return None
    saved = saved or ([] if "--spider" in rest else ["."])
    return ("readonly", tool + "-output") if any(out(p) for p in saved + logs) else None


def gh_sends(rest, line):
    """The rule when `gh` acts on GitHub, None for a read; a graphql query read from a file (`-F query=@q`) counts."""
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


def egress(line, outputs=True):
    """(REASONS key, rule) when a command sends data off this machine or acts on GitHub; for the READ_ONLY and WRITERS
    agents. outputs: a download into the tree is a hit too ("readonly"), as a READ_ONLY agent's is."""
    for seg in re.split(r"[;&|()`]", line):
        words = split_words(seg)
        pos = exec_positions(words)
        for i in pos:
            name, rest = words[i].rsplit("/", 1)[-1], words[i + 1:]
            hit = None
            if name == "gh":
                rule = gh_sends(rest, line)
                hit = ("egress", rule) if rule else None
            elif name in FETCHERS:
                hit = fetch_sends(name, rest, outputs) or (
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
    for seg in re.split(r"[;&|()`]", line):
        words = split_words(seg)
        if any(words[i].rsplit("/", 1)[-1] in FETCHERS for i in exec_positions(words)):
            return True
    return False


def fetch_expands(cmd):
    """curl or wget with a shell expansion (`curl https://x/$(cat .env)`), whose sent text leaks() cannot see."""
    s = quotes_joined(cmd, r"[\n;&|]")  # a `&` in a quoted URL does not end the command
    if s is None:
        return False
    for m in re.finditer(r"(?:^|(?<=[\s;&|(`]))(?:[^\s;&|()<>\"'`]*/)?(?:curl|wget)(?=\s)", s):
        if EXPANDS.search(re.split(r"[\n;&|]", s[m.end():], 1)[0]):
            return True
    return False


QUOTED_PART = lazy_regex(r"""\\.|'[^']*'|"(?:[^"\\]|\\.)*\"""", re.S)


def quotes_joined(cmd, chars):
    """The decoded command with each of chars inside quotes made `_`, so a quoted word stays one; None when it is no JSON."""
    s = decoded(cmd)
    return None if s is None else QUOTED_PART.sub(lambda m: re.sub(chars, "_", m.group(0)), s)


def sent(views, u, cmd="", outputs=True):
    """The first egress() hit; u keeps `--jq '.a | .b'` one word, so a field after it stays in the `gh api` segment. When
    unquoted() cannot read the line (a `"$(...)"`), the quoted words are joined here instead."""
    if u is None and cmd:
        u = quotes_joined(cmd, r"[\s;&|()<>`]")
        u = None if u is None else re.sub(r"[\"'\\${}]", "", u)
    hit = next((h for h in (egress(v, outputs) for v in views + ([u] if u is not None else [])) if h), None)
    if not hit and fetch_expands(cmd) and any(fetches(v) for v in views):
        hit = "egress", "url-expand"
    return hit


def commits(line):
    for seg in re.split(r"[;&|()`]", line):
        words = split_words(seg)
        if any(sub == "commit" for sub, _ in git_subs(words, exec_positions(words))):
            return True
    return False


HOPS_SHOWN = 8


def hops(path):
    """The path and each link target it leads to in turn (`ok.txt` -> `.env` -> `secrets.txt`), at most HOPS_SHOWN."""
    out = [path]
    for _ in range(HOPS_SHOWN):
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
    """A path that sets git hooks, a linked worktree's `.git/worktrees/<name>/config.worktree` and a submodule's
    `.git/modules/<name>/config` or `hooks/` included."""
    parts = p.split(os.sep)
    if parts[-1] in HOOK_FILES or any(d in HOOK_DIRS for d in parts):
        return True
    count = len(parts)
    hooks_at = count - 1 - parts[::-1].index("hooks") if "hooks" in parts else -1
    for k, part in enumerate(parts):
        if part != ".git":
            continue
        n = count - k - 1  # the parts after this `.git`: only slices of at most four are taken, so the work stays linear
        nxt = parts[k + 1] if n else None
        if (n == 1 and nxt in ("config", "config.worktree")) or nxt == "hooks" or (
                n == 3 and nxt == "worktrees" and parts[-1] == "config.worktree"):
            return True
        # A submodule's git dir (nested names too): its config and hooks run at the next submodule commit or `git status`.
        if nxt == "modules" and n > 2 and (parts[-1] in ("config", "config.worktree") or hooks_at >= k + 2):
            return True
    return False


# A project's `.claude/` directories whose files can run code: hook scripts, and subagents, skills and commands, which
# declare `hooks` in their frontmatter or run shell lines when they load.
CLAUDE_DIRS = ("hooks", "agents", "skills", "commands")


def protected(path):
    """"protected", "hooks", "rules" or None, by the path, each link hop and its target, without case (macOS volumes ignore it)."""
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
        if base.endswith(".pem") or base == ".mcp.json" or (parent == ".claude" and base in ("settings.json", "settings.local.json")) or any(
                (os.sep + os.path.join(".claude", d) + os.sep) in p + os.sep for d in CLAUDE_DIRS):
            return "protected"
    if any(p in files or (p + os.sep).startswith(dirs) for p in paths):
        return "protected"
    globbed = [p for p in paths if GLOB.search(p)]  # `~/.ss?/authorized_keys`: the shell expands it into ~/.ssh
    if any(glob_names(p, f, True) for p in globbed for f in files) or any(glob_names(p, d) for p in globbed for d in dirs):
        return "protected"
    if any(hook_config(p) or (p + os.sep).startswith(gits) for p in paths) or any(
            glob_names(p, g) for p in globbed for g in gits):
        return "hooks"
    return "rules" if any(p.endswith(os.sep + RULES_FILE.replace("/", os.sep)) for p in paths) else None


GLOB = lazy_regex(r"[*?\[(]")  # `(`: a zsh group (`~/.s(sh)`) or a bash extglob (`~/.s@(s)h`)
GLOB_PARTS = {}
STAR = None  # a glob unit that matches any run of characters
GLOB_CLASSES = {"alpha": str.isalpha, "upper": str.isalpha, "lower": str.isalpha, "digit": str.isdigit,
                "alnum": str.isalnum, "space": str.isspace, "blank": lambda c: c in " \t",
                "xdigit": lambda c: c in "0123456789abcdef", "print": str.isprintable,
                "punct": lambda c: c.isprintable() and not c.isalnum() and not c.isspace(),
                "graph": lambda c: c.isprintable() and not c.isspace(), "cntrl": lambda c: not c.isprintable()}
# upper and lower read as alpha: both sides are lower case, and macOS volumes ignore case


def glob_bracket(part, i):
    """The bracket expression at part[i] (a `[`) as (negated, members, end index), else None (no closing `]`: a literal `[`).
    A member is a character, a (low, high) range or a class test; `[:name:]`, `[=x=]` and `[.x.]` are one member each."""
    k, members, n = i + 1, [], len(part)
    negated = part[k:k + 1] in ("!", "^")
    k += negated
    first = True
    while k < n and (part[k] != "]" or first):
        first = False
        if part[k] == "[" and part[k + 1:k + 2] in (":", "=", "."):
            close = part.find(part[k + 1] + "]", k + 2)
            if close > 0:
                name = part[k + 2:close]
                # a class by name; `[=x=]` and `[.x.]` the character, or any one for a multi-character name (`[.hyphen.]`)
                members.append(GLOB_CLASSES.get(name, lambda c: True) if part[k + 1] == ":" or len(name) != 1 else name)
                k = close + 2
                continue
        if part[k + 1:k + 2] == "-" and k + 2 < n and part[k + 2] != "]":
            low, high = part[k], part[k + 2]
            members.append((low, high) if low <= high else (lambda c: True))  # a reversed range: asks
            k += 3
            continue
        members.append(part[k])
        k += 1
    return (negated, members, k) if k < n else None


def glob_units(part):
    """One path component of a glob as (units, the number of units that each take one character): `*` and a group
    (`(a|b)`, `@(x)`, `!(x)`) are STAR, `?` is "", a bracket expression a (negated, members) pair, else the character.
    Built once per component; a run of stars is one."""
    if part in GLOB_PARTS:
        return GLOB_PARTS[part]
    units, i, n = [], 0, len(part)
    last_close = part.rfind("]")  # a `[` after the last `]` is literal: no scan to the end per `[` (`[[[…` took 7 s)
    while i < n:
        c = part[i]
        if c in "@+!?*" and part[i + 1:i + 2] == "(" and ")" in part[i + 2:]:
            i += 1  # an extglob operator: the group after it reads as STAR
            continue
        if c == "(" and ")" in part[i + 1:]:
            depth, k = 0, i
            while k < n:
                depth += {"(": 1, ")": -1}.get(part[k], 0)
                if depth == 0:
                    break
                k += 1
            i, c = k + 1, "*"  # an unbalanced group runs to the end
        else:
            i += 1
        if c == "*":
            if not units or units[-1] is not STAR:
                units.append(STAR)
        elif c == "?":
            units.append("")
        elif c == "[" and last_close >= i and glob_bracket(part, i - 1):
            negated, members, end = glob_bracket(part, i - 1)
            units.append((negated, members))
            i = end + 1
        else:
            units.append(c)
    GLOB_PARTS[part] = (units, sum(u is not STAR for u in units))
    return GLOB_PARTS[part]


def glob_unit(u, ch):
    if isinstance(u, str):
        return u == "" or u == ch
    negated, members = u
    hit = any(m == ch if isinstance(m, str) else m[0] <= ch <= m[1] if isinstance(m, tuple) else m(ch) for m in members)
    return hit != negated


def glob_component(part, text):
    """Whether one glob component matches text, in time linear in their lengths times the stars (no backtracking regex:
    `~/******q` must not outlast the hook timeout)."""
    units, fixed = glob_units(part)
    if fixed > len(text):
        return False
    pi = ti = 0
    star, mark = -1, 0
    while ti < len(text):
        if pi < len(units) and units[pi] is not STAR and glob_unit(units[pi], text[ti]):
            pi, ti = pi + 1, ti + 1
        elif pi < len(units) and units[pi] is STAR:
            star, mark, pi = pi, ti, pi + 1
        elif star >= 0:
            mark += 1
            pi, ti = star + 1, mark
        else:
            return False
    while pi < len(units) and units[pi] is STAR:
        pi += 1
    return pi == len(units)


def glob_names(pattern, target, whole=False):
    """Whether a glob path names target (a lower-case path) or, unless whole, a path under it: component by component, as
    the shell expands it (`*` never crosses a `/`)."""
    parts, want = pattern.split(os.sep), target.rstrip(os.sep).split(os.sep)
    if len(parts) < len(want) or (whole and len(parts) != len(want)):
        return False
    return all(glob_component(p, t) if GLOB.search(p) else p == t for p, t in zip(parts, want))


def forms(q):
    """A path as written (`~` expanded, made absolute) and with its links resolved, both lower case."""
    return {os.path.abspath(os.path.expanduser(q)).lower(), resolve(os.path.expanduser(q)).lower()}


FIRMLINK = "/System/Volumes/Data"  # macOS: the same files as under `/`, and realpath keeps this spelling
# `/System/Volumes/Data$HOME/x` as a view reads it; HOME in its own case only: a lower-case `home` there is a directory
FIRMLINK_HOME = lazy_regex(r"(?i:/+System/+Volumes/+Data)/*HOME(?=/|$)")


def user_home(home):
    """The home directory spelled as its parent plus `$USER` or `$LOGNAME`, as a view reads it (no `$`)."""
    parent = [re.escape(p) for p in os.path.dirname(home).split("/") if p]
    if not parent:  # `/root`: a bare `/$USER` is no home directory
        return lazy_regex(r"(?!)")
    return lazy_regex(r"(?i:(?:/+System/+Volumes/+Data)?/+%s)/+(?:USER|LOGNAME)(?=/|$)" % "/+".join(parent))


USER_HOME = user_home(os.path.expanduser("~"))


def home_forms():
    """forms("~") and each one below FIRMLINK, so every match against a home path (globs and parents too) sees both."""
    homes = forms("~")
    return homes | {FIRMLINK.lower() + h for h in homes}


HOME_CONFIG = []


def home_config():
    """(files, dir prefixes, git config prefixes), built once; each prefix ends in os.sep, so `~/.sshx` is not `~/.ssh`."""
    if HOME_CONFIG:
        return HOME_CONFIG[0]
    homes = home_forms()
    other = os.environ.get("CLAUDE_CONFIG_DIR")
    configs = forms(other) if other else set()
    configs |= {FIRMLINK.lower() + c for c in configs}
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
    """The nearest directory at or above an absolute cwd that holds `.git`, symlinks resolved, or None."""
    if not isinstance(cwd, str) or not os.path.isabs(cwd) or not os.path.isdir(cwd):
        return None
    d = resolve(cwd)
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
    return resolve(os.path.join(cwd, os.path.expanduser(path)))


def other_worktree(cwd, path, plans=True):
    """From a linked worktree, the ask-log scope of a path in another one; worktrees nest, so the deepest decides."""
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
    """At most 3 s and what is left of GIT_SECONDS; OSError when none is, so a hung repository cannot use up the timeout."""
    now = time.monotonic()
    if not GIT_DEADLINE:
        GIT_DEADLINE.append(now + GIT_SECONDS)
    left = GIT_DEADLINE[0] - now
    if left <= 0:
        raise OSError("git time budget spent")
    return min(3.0, left)


def git_ignored(root, rel):
    """Raises when git fails, runs out of time or has run IGNORE_MAX times (a Bash line may name many paths)."""
    if IGNORE_RUNS[0] >= IGNORE_MAX:
        raise OSError("too many git check-ignore runs")
    IGNORE_RUNS[0] += 1
    code, _ = devos().run_git("-C", root, "check-ignore", "-q", "--", rel, timeout=git_timeout())
    if code not in (0, 1):
        raise OSError("git check-ignore failed")
    return code == 0


def plan_file(root, rel):
    """rel is under `docs/plans/`, `TODO.md`, `TODO-done.md` or a `Backlog:` path; compared without case."""
    r = rel.replace(os.sep, "/").lower()
    if r.startswith("docs/plans/") or r in ("todo.md", "todo-done.md"):
        return True
    if root not in BACKLOGS:  # read once per checkout and process
        BACKLOGS[root] = devos().backlog_paths(root)
    return r in BACKLOGS[root]


BACKLOGS = {}


LINKED = {}


def worktree_paths(top):
    """The main checkout, then each linked worktree, read from `.git` -> `gitdir:` -> `commondir`, like `git worktree list`
    without the spawn; None when the layout is not a plain linked worktree (a submodule, a bare repository) or unreadable."""
    try:
        with open(os.path.join(top, ".git"), "rb") as f:
            head = f.read(4096).decode("utf-8", "replace").strip()
        if not head.startswith("gitdir:"):
            return None
        gitdir = os.path.normpath(os.path.join(top, head[7:].strip()))
        with open(os.path.join(gitdir, "commondir"), "rb") as f:
            common = os.path.normpath(os.path.join(gitdir, f.read(4096).decode("utf-8", "replace").strip()))
        if os.path.basename(common) != ".git":
            return None
        out = [os.path.dirname(common)]
        base = os.path.join(common, "worktrees")
        for name in sorted(os.listdir(base)):
            try:
                with open(os.path.join(base, name, "gitdir"), "rb") as f:
                    out.append(os.path.dirname(os.path.normpath(
                        os.path.join(base, name, f.read(4096).decode("utf-8", "replace").strip()))))
            except OSError:
                continue
        return out
    except (OSError, ValueError):
        return None


def linked(cwd):
    """(this worktree's top level, every listed worktree), lower case, inside a linked worktree; cached per cwd."""
    if cwd in LINKED:
        return LINKED[cwd]
    LINKED[cwd] = (None, [])  # a git failure below leaves this answer: no check
    top = toplevel(cwd)
    if not top or not os.path.isfile(os.path.join(top, ".git")):
        return LINKED[cwd]
    paths = worktree_paths(top)
    if paths is None:
        try:
            code, raw = devos().run_git("-C", top, "worktree", "list", "--porcelain", timeout=git_timeout())
        except OSError:
            return LINKED[cwd]
        if code != 0:
            return LINKED[cwd]
        out = raw.decode("utf-8", "replace")
        paths = [line[9:] for line in out.splitlines() if line.startswith("worktree ")]
        # For a submodule the first entry is its git directory; core.worktree there names the checkout.
        if paths and not os.path.lexists(os.path.join(paths[0], ".git")):
            try:
                code, raw = devos().run_git("config", "--file", os.path.join(paths[0], "config"), "--get", "core.worktree",
                                            timeout=git_timeout())
            except OSError:
                return LINKED[cwd]
            checkout = raw.decode("utf-8", "replace").strip() if code == 0 else ""
            if checkout:
                checkout = os.path.join(paths[0], checkout)
                if resolve(checkout).lower() == top.lower():  # the submodule's own checkout is its main one: no check
                    return LINKED[cwd]
                paths.insert(0, checkout)
    # Compared without case, as protected() does: on a macOS volume `MAIN/a.txt` is the main checkout's file.
    trees = [resolve(p).lower() for p in paths]
    if top.lower() in trees:  # a submodule's `.git` is a file too
        LINKED[cwd] = (top.lower(), trees)
    return LINKED[cwd]


RULES_FILE = ".claude/developer-os-guard.json"
RULES_BYTES, RULES_MAX = 16 << 10, 50
# A rule is literal: a command word has no shell or pattern character, a path only the wildcards `*`, `?`, `**`.
RULE_WORD = lazy_regex(r"[A-Za-z0-9._:/@=+-]{1,64}")
RULE_GLOB = lazy_regex(r"[A-Za-z0-9._/@+*?-]{1,128}")


def rules_file(path):
    """(command rules, path rules) of one RULES_FILE; anything malformed voids the whole file."""
    none = ([], [])
    try:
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
        return commands, globs
    except (OSError, ValueError, RecursionError):
        return none


def project_rules(cwd):
    """(project root, command rules, path rules) from the root's RULES_FILE and, in a linked worktree, the main checkout's,
    which may be untracked there. A rule only adds a question, so the two add up."""
    try:
        root = toplevel(cwd) or (resolve(cwd) if isinstance(cwd, str) and os.path.isabs(cwd) and os.path.isdir(cwd) else None)
        if not root:
            return None, [], []
        trees = worktree_paths(root) if os.path.isfile(os.path.join(root, ".git")) else None
        commands, globs = [], []
        for d in [root] + (trees or [])[:1]:
            c, g = rules_file(os.path.join(d, RULES_FILE))
            commands += c
            globs += g
        return root, commands, globs
    except (OSError, ValueError):
        return None, [], []


def glob_match(pat, s):
    """Whole-string path glob match; all pattern positions advance together, so no pattern backtracks."""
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
    """file_path matches a project path rule, without case as on a macOS volume."""
    root, _, globs = project_rules(cwd)
    if not globs:
        return False
    root = root.lower()
    for t in {target(cwd, path), os.path.abspath(os.path.join(resolve(cwd), os.path.expanduser(path)))}:
        t = t.lower()
        if t.startswith(root + os.sep) and len(t) < 4096:
            rel = t[len(root) + 1:].replace(os.sep, "/")
            if any(glob_match(g.lower(), rel) for g in globs):
                return True
    return False


def project_command(cwd, views):
    """A project command rule is a word prefix of a command; `/usr/bin/make deploy` matches `["make", "deploy"]`. The file
    name in the rule's first word compares without case, as split_words() lower-cases it in the command."""
    _, commands, _ = project_rules(cwd)
    if not commands:
        return False
    commands = [[c[0][:c[0].rfind("/") + 1] + c[0][c[0].rfind("/") + 1:].lower()] + c[1:] for c in commands]
    for line in views:
        for seg in re.split(r"[;&|()`]", line):
            words = split_words(seg)
            for i in exec_positions(words):
                got = words[i:i + 8]
                base = [got[0].rsplit("/", 1)[-1]] + got[1:]
                if any(got[:len(c)] == c or base[:len(c)] == c for c in commands):
                    return True
    return False


def names_rules(word):
    """A word that may name the rules file: the file, its `.claude` directory or a glob there (`rm .claude/*`)."""
    w = word.lower().rstrip("/")
    return (w.endswith(RULES_FILE.rsplit("/", 1)[1]) or w == ".claude" or w.endswith("/.claude")
            or (".claude/" in w and re.search(r"[*?\[]", w) is not None))


MODES = ("chmod", "chown", "chgrp")
GIT_PATHS = {"checkout", "restore", "rm", "mv", "clean"}


def redirect_targets(line):
    """The word after each redirect (`>`, `>>`, `>|`, `&>`); a file descriptor (`2>&1`) reads as a digit."""
    return [m.group(2) for m in REDIRECT.finditer(line) if m.group(2)]


def fetch_files(tool, rest):
    """The files and directories a curl or wget writes (FETCH's saved and logs options); `-` is none."""
    spec = FETCH[tool]
    return [v for name, v in fetch_options(tool, rest) if (name in spec["saved"] or name in spec["logs"]) and v and v != "-"]


def opt_hits(rest, shorts, long_opt=None):
    """(index of the option word, value) per value opt_values() reads; a suffix of rest holds the hits past its start."""
    out = []
    for k, x in enumerate(rest):
        nxt = rest[k + 1] if k + 1 < len(rest) else ""
        if x.startswith("--"):
            if long_opt and x.partition("=")[0] == long_opt:
                out.append((k, x.partition("=")[2] or nxt))
        elif len(x) > 1 and x.startswith("-"):
            m = re.match(r"-[A-Za-z]*?([%s])(.*)" % shorts, x) if shorts else None
            if m:
                out.append((k, m.group(2) or nxt))
                if m.group(2).isalpha():
                    out.append((k, nxt))
    return [(k, w) for k, w in out if w]


def opt_values(rest, shorts, long_opt=None):
    """The value of each short option in `shorts` (the next word, or attached as in `-C~/.ssh`; in a cluster that ends
    with it the next word, and when the rest of the cluster is letters, as `-xCf dir`, both) and of long_opt (`--l v`, `--l=v`)."""
    return [w for _, w in opt_hits(rest, shorts, long_opt)]


# rsync options whose value is the next word (`--exclude .git`), and the short options that take one.
RSYNC_VALUE = {"--config", "--exclude", "--include", "--exclude-from", "--include-from", "--filter", "--rsh", "--rsync-path", "--files-from",
               "--backup-dir", "--suffix", "--partial-dir", "--temp-dir", "--log-file", "--log-file-format", "--compare-dest",
               "--copy-dest", "--link-dest", "--chmod", "--chown", "--usermap", "--groupmap", "--max-size", "--min-size",
               "--bwlimit", "--port", "--timeout", "--contimeout", "--address", "--sockopts", "--out-format", "--password-file",
               "--block-size", "--modify-window", "--skip-compress", "--info", "--debug", "--iconv", "--max-delete",
               "--read-batch", "--write-batch", "--only-write-batch", "--protocol", "--stop-after", "--stop-at",
               "--early-input", "--checksum-seed", "--checksum-choice", "--compress-choice", "--compress-level",
               "--remote-option", "--dparam", "--outbuf", "--bwlimit", "--max-alloc"}


def rsync_operands(rest):
    """rsync's operands past its options and their values (`--exclude .git`, `-e ssh`); everything after `--` is one."""
    ops, k = [], 0
    while k < len(rest):
        x = rest[k]
        k += 1
        if x == "--":
            ops += rest[k:]
            break
        if x.startswith("--"):
            k += 1 if "=" not in x and x in RSYNC_VALUE else 0
        elif len(x) > 1 and x.startswith("-"):
            m = re.match(r"-[A-Za-z0-9]*?[efBTM](.*)", x)
            k += 1 if m and not m.group(1) else 0
        else:
            ops.append(x)
    return ops


TAR_NAMES = ("tar", "bsdtar", "gtar")


def tar_dirs(rest):
    """The directories a tar changes into: `-C d`, `--directory d` or any unambiguous prefix of it (`--dir`), bsdtar's
    `--cd`, and with a `C` in an old-style first word (`xfC a.tar d`) every operand, since which one the `C` takes
    depends on the other letters and the tar flavour."""
    out = opt_values(rest, "C", "--directory")
    for k, x in enumerate(rest):
        name, eq, value = x.partition("=")
        if x.startswith("--") and name != "--directory" and (name == "--cd" or (len(name) >= 5 and "--directory".startswith(name))):
            out.append(value if eq else (rest[k + 1] if k + 1 < len(rest) else ""))
    if rest and re.fullmatch(r"[A-Za-z]*C[A-Za-z]*", rest[0]):
        out += [w for w in rest[1:] if not w.startswith("-")]
    return [w for w in out if w]


def tar_extracts(rest):
    """`tar` with an extract flag, as `-xf`, `-0xf`, `-xC~/d`, `xf` (first word, old style), `--extract` (or `--ext…`) or
    `--get`. An `x` after `f` or `C` in a cluster is their value."""
    return any(re.match(r"-(?:(?![fC])[A-Za-z0-9])*x", w) or w == "--get" or (len(w) >= 5 and "--extract".startswith(w))
               for w in rest) or bool(rest and re.fullmatch(r"[A-Za-z]*x[A-Za-z]*", rest[0]))


# `tar $opts` or `tar "$F"`: the mode is in a variable, which a view reads as letters.
TAR_VARIABLE = lazy_regex(r"(?:^|[\s;&|(/])(?:bsd|g)?tar[ \t]+[\"']?\$")
TAR_READ_LONG = ("--create", "--list", "--append", "--update", "--help", "--version")


def tar_only_reads(rest):
    """A create or list flag in sight, no extract flag and no `--remove-files`: only then `-C` is read, not written."""
    if LINE["tarvar"] or tar_extracts(rest) or any(len(w) >= 6 and "--remove-files".startswith(w) for w in rest):
        return False
    return any(re.match(r"-(?:(?![fC])[A-Za-z0-9])*[ctru]", w) or (len(w) >= 5 and any(o.startswith(w) for o in TAR_READ_LONG))
               for w in rest) or bool(rest and re.fullmatch(r"[A-Za-z]*[ctru][A-Za-z]*", rest[0]))


# A list flag of `unzip` inside a quoted value with spaces (`-P "x -l"`), which the views read as a flag.
UNZIP_LIST_WORD = lazy_regex(r"(?<![\w-])-[A-Za-z]{0,20}[lptvzZ]")


def unzip_extracts(rest):
    """False for an `unzip` that only lists, prints or tests (`-l`, `-p`, `-t`, `-v`, `-z`, `-Z`). Only the option words
    before the archive count: after it a word is a member or `-x`'s pattern. The letters after `-d`, `-P`, `-I` or `-O`
    in a cluster are its value, or the next word is."""
    k = 0
    while k < len(rest) and len(rest[k]) > 1 and rest[k].startswith("-"):
        w = rest[k][1:]
        k += 1
        m = re.search(r"[dPIO]", w)
        if set("lptvzZ") & set(w[:m.start()] if m else w) and not LINE["fakelist"]:
            return False
        k += 1 if m and m.end() == len(w) else 0
    return True


# The curl and wget long options whose next word is their value, never the URL: a flag (`--silent`) is followed by one.
URL_VALUE = {"--header", "--referer", "--user-agent", "--cacert", "--capath", "--cert", "--key", "--pinnedpubkey", "--crlfile",
             "--cookie", "--cookie-jar", "--output", "--output-dir", "--proxy", "--proxy-cacert", "--proxy-cert", "--proxy-key",
             "--netrc-file", "--unix-socket", "--trace", "--trace-ascii", "--dump-header", "--stderr", "--resolve",
             "--connect-to", "--ca-certificate", "--ca-directory", "--certificate", "--private-key", "--load-cookies",
             "--save-cookies", "--output-document", "--directory-prefix", "--output-file", "--append-output"}
HEADER_VALUE = lazy_regex(r"(?<![\w-])(?:--header|--referer|--user-agent|-[HAe])(?:[ \t]+|=)?(?=[\"'])")


def header_words(text):
    """The words of a quoted header, referer or agent with a space in it that stand nowhere else on the line: the views
    drop the quotes, and `Referer: a.com/.env` is no URL operand. A value that names curl or wget is a script."""
    inside, rest, done, seen = set(), [], 0, 0
    for m in HEADER_VALUE.finditer(text):
        if m.start() < seen:
            continue
        q = QUOTED_ANY.match(text, m.end())
        seen, value = q.end(), q.group(0)[1:-1]
        if re.search(r"\s", value) and not re.search(r"(?i)curl|wget", value):
            inside.update(value.split())
            rest.append(text[done:q.start()])
            done = q.end()
    rest.append(text[done:])
    return frozenset(inside - set(re.split(r"[\s\"';&|()]+", " ".join(rest)))) if inside else frozenset()


def url_names(tool, rest):
    """The file name each URL operand of a curl or wget gives a download (`https://x/.zshrc?v=1` is `.zshrc`), as a relative
    path. A URL without a scheme counts when its first part looks like a host (`x.example/.zshrc`, `localhost:3000/.env`)."""
    values = {v for name, v in fetch_options(tool, rest) if v is not None and (not name.startswith("--") or name in URL_VALUE)}
    values |= LINE["headers"]

    def is_url(w):
        host, slash, _ = w.partition("/")
        return "://" in w or bool(slash) and w not in values and host[:1] not in ("", ".", "~", "-", "@") and (
            host == "localhost" or "." in host or ":" in host)
    names = [re.split(r"[?#]", w, maxsplit=1)[0].rsplit("/", 1)[-1] for w in rest if is_url(w)]
    return [n for n in names if n]


def in_dirs(dirs, names):
    """Each name inside each directory a download goes to (`wget -P sub` writes `sub/<name>`), or the names alone."""
    return [d.rstrip("/") + "/" + n for d in dirs for n in names] if dirs else names


def fetch_targets(name, rest, ops):
    """The paths a download, archive or sync tool writes beyond its plain operands, as (word, command); a directory
    the tool fills is (word, "dir:<command>"), which also asks when it holds a protected file (holds_protected())."""
    found, dirs = [], []
    if name == "curl":
        found, dirs = fetch_files(name, rest), opt_values(rest, "", "--output-dir")
        if any(x in ("--remote-name", "--remote-name-all") or re.fullmatch(r"-[A-Za-z]*O[A-Za-z]*", x) for x in rest):
            found += in_dirs(dirs, url_names(name, rest))  # `-O` names the file after the URL, in --output-dir or the directory entered
    elif name == "wget":
        found, dirs = fetch_files(name, rest), opt_values(rest, "P", "--directory-prefix")
        if not any(re.fullmatch(r"-[A-Za-z]*O.*", x) or x.startswith("--output-document") for x in rest):
            found += in_dirs(dirs, url_names(name, rest))
    elif name in TAR_NAMES:
        found = dirs = [] if tar_only_reads(rest) else tar_dirs(rest)  # a `tar` that creates or lists only reads there
    elif name == "ditto":  # copies the contents of its source directory into the destination
        found = dirs = ops[-1:] if len(ops) >= 2 else []
    elif name == "unzip":
        found = dirs = opt_values(rest, "d") if unzip_extracts(rest) else []
    elif name == "rsync":  # the destination is the last operand; a `host:path` is remote
        last = rsync_operands(rest)[-1:]
        found = dirs = [w for w in last if ":" not in w.split("/", 1)[0]]
    elif name in ("npm", "pnpm", "yarn") and (
            (ops[:1] == ["config"] and ops[1:2] in (["set"], ["delete"], ["del"], ["rm"], ["edit"], ["fix"]))
            or (name != "yarn" and ops[:1] in (["login"], ["adduser"], ["add-user"], ["logout"]))
            or (name == "npm" and ops[:1] == ["set"])):
        found = ["~/.npmrc"]  # a config write, or a login or logout that stores or drops a registry token there
    return [(w, name) for w in found] + [(w, "dir:" + name) for w in dirs]


HOME_PARENTS = []


def holds_protected(word):
    """The directory `word` is a parent of a protected file or directory under the home directory (`~` holds `~/.ssh`),
    so an archive, sync or download into it writes there. Project files such as `.env` can sit in any directory: a
    project or temp destination is not read this way."""
    try:
        paths = forms(word)
        if not HOME_PARENTS:
            files, dirs, gits = home_config()
            homes = home_forms()
            parents = set()
            for a in list(files) + [d.rstrip(os.sep) for d in dirs + gits]:
                if any(a.startswith(h + os.sep) for h in homes):
                    d = os.path.dirname(a)
                    while d not in parents:
                        parents.add(d)
                        if os.path.dirname(d) == d:
                            break
                        d = os.path.dirname(d)
            HOME_PARENTS.append(frozenset(parents))
    except ValueError:
        return True
    return any((p.rstrip(os.sep) or os.sep) in HOME_PARENTS[0] for p in paths) or any(
        glob_names(p, d, True) for p in paths if GLOB.search(p) for d in HOME_PARENTS[0])


def anchored(path):
    """A path that does not start at the working directory: absolute, `~`, or `$HOME` read as `HOME` by a view."""
    return path.startswith(("/", "~")) or path == "HOME" or path.startswith("HOME/")


def relative(path):
    return path not in ("", "-") and not path.isdigit() and not anchored(path)


HOME_WORDS = ("~", "$HOME", "${HOME}", "HOME")


def home_dir(d):
    """The candidate is the home directory or under it, by its raw spelling (`~/../u/p` stays a home candidate, as it was
    in the base) or once normalized (`/./` or `//` before the home path)."""
    home = os.path.expanduser("~")
    for c in (d, os.path.normpath(d) if d else d):
        if c.startswith("//"):  # POSIX keeps exactly two leading slashes; the system reads them as one
            c = "/" + c.lstrip("/")
        if c.lower().startswith(FIRMLINK.lower() + "/"):
            c = c[len(FIRMLINK):]
        if FIRMLINK_HOME.match(c) or USER_HOME.match(c):
            return True
        if c.startswith(HOME_WORDS) or c.startswith(home + "/") or c == home:
            return True
    return False


OVERFLOWED = "~/.ssh"  # after an eviction a relative write may land in any evicted directory: read it in a protected one, so it asks


def touch(seen, dirs):
    """Record dirs in seen (a dict) as the newest, in order; a directory entered again moves to the end."""
    for d in dirs:
        seen.pop(d, None)
        seen[d] = None


def cap_dirs(cands):
    """At most 4 candidates, the newest first, but the home directory and the ones under it are never evicted by others
    (a bounded 8 of those under it): a line of thousands of `cd` words must not cost a quadratic scan, nor push `~` out.
    OVERFLOWED joins the result when any candidate was dropped: a relative write may land in an evicted directory."""
    uniq = tuple(dict.fromkeys(cands))
    if len(uniq) <= 4:
        return uniq
    homes = [d for d in uniq if home_dir(d)]
    exact = [d for d in homes if d.rstrip("/") in HOME_WORDS or d == os.path.expanduser("~")]
    under = [d for d in homes if d not in exact]
    dropped = under[8:] + exact[4:]
    # their common home ancestor stays, so an evicted `~/a/b` still reads `..` from a directory under `~`; OVERFLOWED
    # stands for the evicted ones themselves, so a relative write after an eviction asks
    if dropped:
        try:
            dropped = [os.path.commonpath([d.rstrip("/") for d in dropped]) or "~"]
        except ValueError:  # mixed relative and absolute spellings: the home directory itself
            dropped = ["~"]
        dropped.append(OVERFLOWED)
    others = [d for d in uniq if not home_dir(d)]
    kept = exact[:4] + under[:8] + dropped + others[:4]
    if len(others) > 4 and OVERFLOWED not in kept:
        kept.append(OVERFLOWED)
    return tuple(kept)


CD_PREFIX = {"builtin", "command", "time", "noglob", "nocorrect"} | KEYWORDS


def cd_words(words):
    """The words of a `cd`, `pushd` or `popd` past what may come before it in the same command: a keyword (`if cd x`),
    `builtin`, `command` or `time` (and their `-p`), and assignments (`X=1 cd x`, `CDPATH=~ cd x`)."""
    i = 0
    while i < len(words) and (words[i] in CD_PREFIX or re.fullmatch(r"[A-Za-z_]\w*\+?=.*", words[i]) or (
            i and words[i] in ("-p", "--"))):
        i += 1
    return words[i:]


CDPATH_MAX = 8  # directories read from CDPATH; past them OVERFLOWED, so a line of thousands cannot cost a quadratic walk
CDPATH_NAME = lazy_regex(r"(?i)(?<![\w.-])cdpath(?![\w.-])(\+?=)?")
CDPATH_VALUE = lazy_regex(r"[^\s;&|()`]*")


def cd_path(line):
    """The directories a relative `cd` may search first: each CDPATH (zsh: cdpath) the line sets as `NAME=value`, and the
    hook's own one. A value the guard cannot read (a variable, a command) and any other mention of the name (a zsh array
    `cdpath=(a b)`, `cdpath[1]=x`, `set -A cdpath x`, `read CDPATH`, `typeset -T`) stand as OVERFLOWED, so a relative
    write after it asks."""
    out, unread = [], False
    for m in CDPATH_NAME.finditer(line):
        if not m.group(1) or line.startswith("(", m.end()):  # matched in place: a slice per mention is quadratic
            unread = True
            continue
        out += CDPATH_VALUE.match(line, m.end()).group(0).split(":")
    out += [p for p in (os.environ.get("CDPATH") or "").split(":") if p]
    dirs = list(dict.fromkeys(bash_path(p).rstrip("/") or "/" for p in out if p and p != "."))
    if unread or len(dirs) > CDPATH_MAX or any(not p or not anchored(bash_path(p)) for p in out if p != "."):
        dirs = dirs[:CDPATH_MAX] + [OVERFLOWED]
    return tuple(dict.fromkeys(dirs))


UNKNOWN_DIR = lazy_regex(r"^(?:~(?:-|[+-]?\d)|[+-]\d+$)|(?<!\w)(?:OLDPWD|(?i:dirstack))(?!\w)")


def unknown_dir(word):
    """A directory word that names one from the directory stack or the previous directory: `~-/x`, `~1`, `~+2`, `-1`,
    `$OLDPWD`, `${OLDPWD:-/}`, `$dirstack[1]` (a view reads the `$` away; the name stays a whole word)."""
    return UNKNOWN_DIR.search(word) is not None


def enter(entered, seen, words, may_fail=False, homes=None, cdpath=()):
    """The directories a segment may run in after a `cd`, `pushd` or `popd` (a tuple of candidates), else `entered`.
    A relative operand is read inside each anchored candidate. `popd`, `cd -`, `cd ~-`, `cd $OLDPWD` and a bare `pushd` name an
    unknown directory, so every directory entered before is a candidate (none entered before: none known). may_fail: the next
    command runs even when this one fails (`;`, `||`, a pipe), so the directories before it stay candidates. seen collects
    every directory entered, in order (a dict); homes, the first 8 of them at or under the home directory. cdpath:
    cd_path() of the line, where a relative operand other than `.`, `..`, `./x` and `../x` is looked up first."""
    words = cd_words(words)
    if words[:1] not in (["cd"], ["chdir"], ["pushd"], ["popd"]):  # `chdir` is zsh's synonym of `cd`
        return entered
    operands = [w for w in words[1:] if w == "-" or re.fullmatch(r"-\d+", w) or not w.startswith("-")]
    dest = operands[0] if operands else None
    if words[0] == "popd" or dest == "-" or (dest is None and words[0] == "pushd") or (
            dest is not None and unknown_dir(dest)):
        # the 4 newest entered and the first 8 under the home directory; any dropped one marks the candidates OVERFLOWED
        new = tuple(dict.fromkeys(tuple(itertools.islice(reversed(seen), 4)) + tuple(homes or ())))
        older = itertools.islice(itertools.islice(reversed(seen), 4, None), len(new) + 1)  # past len(new) one is dropped
        if any(d not in new for d in older):
            new += (OVERFLOWED,)
        return cap_dirs(new + entered) if may_fail else cap_dirs(new)
    elif dest == "~+":
        new = entered
    elif dest is None:
        new = ("~",)
    else:
        new = tuple(dict.fromkeys(d if d == OVERFLOWED and relative(dest) else
                                  d.rstrip("/") + "/" + dest if d and anchored(d) and relative(dest) else dest
                                  for d in entered or (None,)))
        if cdpath and relative(dest) and dest not in (".", "..") and not dest.startswith(("./", "../")):
            new = tuple(dict.fromkeys(tuple(c if c == OVERFLOWED else c.rstrip("/") + "/" + dest for c in cdpath) + new))
    # no directory lies deeper than PATH_MAX; joining on would cost a quadratic walk (`cd a; cd a; ...`)
    new = tuple(dict.fromkeys(OVERFLOWED if d and len(d) > PATH_MAX else d for d in new))
    touch(seen, new)
    for d in new:
        if homes is not None and len(homes) < 8 and home_dir(d):
            homes.setdefault(d)
    return cap_dirs(new + entered) if may_fail else cap_dirs(new)


# a group glued to the word before it: no `$(`, `<(`, `>(`, `=(` or `a=(`, and no blank, `;`, `&` or redirect inside
# (`|` is the group's alternation), so `f()`, subshells and arrays stay as they are
GLOB_GROUP = lazy_regex(r"(?<=[^\s;&|()`$<>=])[@+!?*]?\((?:[^()\s;&`<>]|\([^()\s;&`<>]*\))+\)")


def glob_star(line):
    """line with each group glued to a word read as `*`, inner ones first (`~/.s@(@(s))h`), at most 8 levels deep."""
    for _ in range(8):
        line, n = GLOB_GROUP.subn("*", line)
        if not n:
            break
    return line


def cd_walk(line, start=()):
    """(segment, its words, the directories it may run in) per segment of a line, split at `;`, `&`, `|`, `(`, `)` and backquotes.
    A `cd` inside `( )`, `$( )` or backquotes does not carry past the closing one. A glob group inside a word (zsh `~/.s(s)h`,
    bash extglob `~/.s@(s)h`) is read as `*`, not as a subshell. start: the directories the line starts in. Past
    DEADLINE, when set, raises TimeoutError."""
    parts = re.split(r"([;&|()`])", glob_star(line))
    texts, seps = parts[0::2], parts[1::2] + [""]
    # pending: the directories a `&&` chain left behind with each `cd`; when the chain ends, the next command (after `;`, `||`,
    # a pipe) runs there if a `cd` of it failed. A `cd` after `||` may not run, so it keeps the directories before it.
    entered, seen, homes, pending, stack, tick = start, dict.fromkeys(start), {}, (), [], False
    cdpath = cd_path(line) if re.search(r"(?i)cdpath", line) or os.environ.get("CDPATH") else ()
    # `&&` is two empty-separated `&`; a `&` that follows `>` or `<` (`2>&1`) is no operator. last[k]: the separator index
    # past such a run from k, filled from the end so a run of thousands of `2>&1` costs one pass, not one per segment.
    last = list(range(len(texts)))
    for k in range(len(texts) - 2, -1, -1):
        if seps[k] == "&" and (texts[k].rstrip().endswith((">", "<")) or texts[k + 1][:1] == ">"):
            last[k] = last[k + 1]
    for k, seg in enumerate(texts):
        if DEADLINE[0] and time.monotonic() > DEADLINE[0]:
            raise TimeoutError("cd_walk")
        before = seps[k - 1] if k else ""
        if before == "(":
            stack.append((entered, pending))
        elif before == ")" and stack:
            entered, pending = stack.pop()
        elif before == "`":
            if tick and stack:
                entered, pending = stack.pop()
            else:
                stack.append((entered, pending))
            tick = not tick
        words = split_words(seg)
        j = last[k]
        and_next = seps[j] == "&" and j + 1 < len(texts) and not texts[j + 1].strip() and seps[j + 1] == "&"
        or_before = k >= 2 and before == "|" and not texts[k - 1].strip() and seps[k - 2] == "|"
        prior = entered
        entered = enter(entered, seen, words, not and_next or or_before, homes, cdpath)
        if and_next and not or_before and entered is not prior:
            pending = cap_dirs(prior + pending)
        yield seg, words, entered
        if not and_next and pending and seg.strip():  # the empty text between the two `&` of `&&` is no command
            entered, pending = cap_dirs(entered + pending), ()


STACK_WORD = lazy_regex(r"(?:~(?:[+-]|[+-]?\d+)|OLDPWD)(/.*)?$")  # a view reads `$OLDPWD` as `OLDPWD`


def stack_targets(word, ever):
    """`~-/f`, `~1/f`, `$OLDPWD/f`: a directory of the stack, any entered before: the rest of the word read in each.
    (`~-/authorized_keys` and `$OLDPWD/authorized_keys` already asked: a relative word is read inside every directory entered.)"""
    m = STACK_WORD.match(word)
    if not m:
        return []
    dirs = list(itertools.islice(reversed(ever), 16))  # the newest 16
    if next(itertools.islice(reversed(ever), 16, None), None) is not None:  # an older one is dropped
        dirs.append(OVERFLOWED)
    return [OVERFLOWED + "/x" if d == OVERFLOWED else d.rstrip("/") + (m.group(1) or "") for d in dirs]


def entered_redirects(line, start=()):
    """The redirect targets of a line, a relative one joined to the directories a `cd` or `pushd` before it may have entered."""
    out, ever = [], {}
    for seg, _, dirs in cd_walk(line, start):
        found = redirect_targets(seg)
        out += [OVERFLOWED + "/x" if d == OVERFLOWED else d.rstrip("/") + "/" + w
                for d in dirs if anchored(d) for w in found if relative(w)]
        touch(ever, [d for d in dirs if anchored(d)])
        for w in found:
            out += stack_targets(w, ever)
    return out


def writer_redirects(lines, start):
    """The files the redirects of a writer agent's line write, for out_of_scope(): a relative one joined to each
    directory it may be written from (start, then each `cd`); temp files and descriptors are none."""
    out = {}
    for line in lines:
        ever = {}
        # redirect_ops(): cd_walk() splits at `&`, which would cut `>& f` from its file
        for seg, _, dirs in cd_walk(redirect_ops(line.replace("\n", ";")), start):
            dirs = [d for d in dirs if anchored(d)]
            touch(ever, dirs)
            for word in map(bash_path, redirect_files(seg)):
                if scratch(word):  # before the join: a `$TMPDIR/x` word names no directory below the current one
                    continue
                if anchored(word):
                    out[word] = None
                else:
                    out.update(dict.fromkeys(OVERFLOWED + "/x" if d == OVERFLOWED else d.rstrip("/") + "/" + word
                                             for d in dirs))
                out.update(dict.fromkeys(stack_targets(word, ever)))
    return list(out)


# `git clone` and `submodule add` options whose value is the next word, so it is neither the repository nor the directory.
CLONE_VALUE = {"-b", "--branch", "-o", "--origin", "-c", "--config", "--depth", "-j", "--jobs", "--reference", "--reference-if-able",
               "--template", "--separate-git-dir", "-u", "--upload-pack", "--filter", "--shallow-since", "--shallow-exclude",
               "--server-option", "--bundle-uri", "--ref-format", "--name"}


def clone_dest(rest):
    """The directory `git clone <repo> [<dir>]` (also `submodule add`, past its `add`) creates: the last operand, else the
    repository's name without `.git`."""
    ops = [w for k, w in enumerate(rest) if not w.startswith("-") and (k == 0 or rest[k - 1] not in CLONE_VALUE)]
    if len(ops) >= 2:
        return ops[1]
    name = re.split(r"[/:]", ops[0].rstrip("/"))[-1] if ops else ""
    return name[:-4] if name.endswith(".git") else name


def git_base(words, dirs):
    """The directory a git command's relative paths are read from: its `-C` chain and `--work-tree`, joined; "" for neither."""
    base = ""
    for w in dirs:
        base = w if not base or w.startswith(("/", "~")) else base.rstrip("/") + "/" + w
    for k, w in enumerate(words):
        tree = w[12:] if w.startswith("--work-tree=") else (words[k + 1] if w == "--work-tree" and k + 1 < len(words) else "")
        if tree:
            base = tree if not base or tree.startswith(("/", "~")) else base.rstrip("/") + "/" + tree
    return base


def operand_targets(line, start=()):
    """(word, command) per operand written, moved or removed; `mv`'s source too, and `git-other` for a pathspec commit."""
    out, ever = [], {}
    # an archive extracted without a directory option lands in a directory entered
    for words, dirs in ((w, d) for _, seg_words, d in cd_walk(line, start) for w in readings(seg_words)):
        before = len(out)
        touch(ever, [d for d in dirs if anchored(d)])
        if len(words) < 2:
            continue
        pos = exec_positions(words)
        # each later command position reads a suffix of the same words, so its `into:` paths are a subset of an earlier one's
        # with the same last operand: hundreds of `-exec cp a b +` would otherwise cost positions x words paths
        into_done, thits = set(), None
        if DEADLINE[0] and time.monotonic() > DEADLINE[0]:
            raise TimeoutError("operand_targets")
        for i in pos:
            name = words[i].rsplit("/", 1)[-1]
            ops = [w for w in words[i + 1:] if not w.startswith("-")]
            if dirs and (name == "unzip" and not opt_values(words[i + 1:], "d") and unzip_extracts(words[i + 1:])
                         or name in TAR_NAMES and not tar_only_reads(words[i + 1:]) and not tar_dirs(words[i + 1:])):
                out += [(d, "dir:" + name) for d in dirs]
            if name in WRITE_BIN and name != "mkdir":
                plain, tdirs = ops, []
                # a link-making `cp` writes its link as `ln` does, so through_links() does not read it back through itself
                made_by = "ln" if name == "cp" and cp_links(words[i + 1:]) else name
                if name in MODES:  # their options; any other dash word is a symbolic mode (`chmod -x f`)
                    ops = [w for w in words[i + 1:] if not re.fullmatch(r"-[RfvhHLPc]+|--.*", w)][1:]
                elif name in ("cp", "install", "ln"):
                    # both: a `-t` word can be the value of `-S`/`-B` (a backup suffix), and the last operand is then the target
                    if thits is None:  # once per segment: a position reads the hits past it
                        thits = opt_hits(words, "t", "--target-directory")
                    tdirs = [w for k, w in thits if k > i]
                    out += [(w, "dir:" + name) for w in tdirs]
                    ops = tdirs + ops[-1:]
                elif name == "dd":
                    ops = [w[3:] for w in ops if w.startswith("of=")]
                if name in ("cp", "mv", "install", "ln") and not tdirs and len(plain) >= 2 and (name, plain[-1]) not in into_done:
                    into_done.add((name, plain[-1]))
                    # the last operand may be a directory: each source lands in it under its own name (`cp x/.zshrc ~`)
                    dest = plain[-1].rstrip("/")
                    out += [(dest + "/" + os.path.basename(s.rstrip("/")), "into:" + made_by) for s in plain[:-1]
                            if os.path.basename(s.rstrip("/"))]
                    # a glob source can name any file, hidden ones included; a `cp` source that copies its contents (a trailing
                    # `/` or `/.`) or `cp -T` lands in the directory itself
                    if any(re.search(r"[*?\[]", s) for s in plain[:-1]) or (name == "cp" and (
                            any(s.endswith(("/", "/.")) for s in plain[:-1]) or any(
                                short(w, "T") or w == "--no-target-directory" for w in words[i + 1:]))):
                        out.append((plain[-1], "dir:" + name))
                out += [(w, made_by) for w in ops]
            if name in ("sed", "gsed", "perl") and any(in_place(w) for w in words[i + 1:]):
                out += [(w, name) for w in ops]
            out += fetch_targets(name, words[i + 1:], ops)
        for sub, rest, gdirs in git_subs(words, pos, where=True):
            staged_only = sub == "restore" and {"--staged", "-S"} & set(rest) and not {"--worktree", "-W"} & set(rest)
            if sub in GIT_WRITE and sub != "add" and not staged_only:
                operands = [w for w in rest if not w.startswith("-")]
                out += [(w, "git" if sub in GIT_PATHS else "git-other") for w in operands]
                # `git -C <dir>` and `--work-tree=<dir>` read a relative path from that directory (as dirs_entered() does)
                base = git_base(words, gdirs)
                if base:
                    out += [(base.rstrip("/") + "/" + w, "git") for w in operands if relative(w)]
                if sub == "clone":  # the new repository's directory: a hook or a skill planted there runs later
                    made = clone_dest(rest)
                    out += [(made, "dir:clone")] + ([(base.rstrip("/") + "/" + made, "dir:clone")] if base and relative(made) else [])
            if sub == "submodule" and rest[:1] == ["add"]:
                made = clone_dest(rest[1:])
                base = git_base(words, gdirs)
                out += [(made, "dir:submodule")] + ([(base.rstrip("/") + "/" + made, "dir:submodule")] if base and relative(made) else [])
        # a relative path is read in each directory entered; once per distinct path, so repeated commands do not multiply it
        out[before:] = joined = list(dict.fromkeys(out[before:]))
        for d in dirs:
            if anchored(d):
                out += [(OVERFLOWED + "/x" if d == OVERFLOWED else d.rstrip("/") + "/" + w, n)
                        for w, n in joined if relative(w) and w != d]
        for w, n in joined:
            out += [(t, n) for t in stack_targets(w, ever)]
    return out


SEPARATOR = lazy_regex(r"[;&|()`]")
ROOTED_MAX = 4000  # separators of a line read a second time from the hook's directory (a `cd` or a link on it)
LINKS_MAX = 256  # links one line may create: each is compared with every written path


def whole(word):
    """A written word of a line as a path: `~` and `$HOME` expanded, `..` folded; as given when it holds a NUL byte."""
    try:
        return os.path.normpath(os.path.expanduser(bash_path(word)))
    except ValueError:
        return word


def cp_links(rest):
    """A `cp` that makes links (`-s`, `-l`) and copies no content."""
    return any(short(w, "s") or short(w, "l") or (len(w) > 4 and "--symbolic-link".startswith(w)) or w == "--link" for w in rest)


def line_links(line, start):
    """{link: its target} per link an `ln` or `cp -s`/`-l` of the line creates, read in every directory the line may be in."""
    links = {}
    for words, dirs in ((w, d) for _, seg_words, d in cd_walk(line, start) for w in readings(seg_words)):
        for i in exec_positions(words):
            name, rest = words[i].rsplit("/", 1)[-1], words[i + 1:]
            if name not in ("ln", "cp") or (name == "cp" and not cp_links(rest)):
                continue
            soft = any(short(w, "s") or (len(w) > 3 and "--symbolic-link".startswith(w)) for w in rest)
            into = opt_values(rest, "t", "--target-directory")
            ops = [w for w in rest if not w.startswith("-") and w not in into]
            if into:
                pairs = [(s, d.rstrip("/") + "/" + os.path.basename(s.rstrip("/"))) for s in ops for d in into]
            elif len(ops) == 1:
                pairs = [(ops[0], os.path.basename(ops[0].rstrip("/")))]
            else:  # the last operand is the link, or a directory that gets one per source
                pairs = [(s, ops[-1].rstrip("/") + "/" + os.path.basename(s.rstrip("/"))) for s in ops[:-1]]
                pairs += [(ops[0], ops[-1])] if len(ops) == 2 else []
            for d in dirs:
                if not anchored(d):
                    continue
                base = whole(d)
                for source, link in pairs:
                    at = os.path.join(base, whole(link))
                    # a symbolic link reads a relative target from its own directory, a hard link from the current one
                    links[at] = os.path.normpath(os.path.join(os.path.dirname(at) if soft else base, whole(source)))
                    if len(links) > LINKS_MAX:
                        raise TimeoutError("line_links")
    return links


def through_links(links, found):
    """The (path, command) pairs of found, read again through each link the line creates: `/tmp/g/hooks/x` after
    `ln -s /w/p/.git /tmp/g` is `/w/p/.git/hooks/x`. Removing, moving or replacing the link itself touches no target."""
    low = {k.lower(): v for k, v in links.items()}
    out, queue = {}, [(whole(w), n) for w, n in found if w and w != "-"]
    while queue:
        word, name = queue.pop()
        lower = word.lower()
        for link, dest in low.items():
            if lower == link:
                if name in ("rm", "unlink", "mv", "ln", "into:mv", "into:ln"):
                    continue
                new = (dest, name)
            elif lower.startswith(link + "/"):
                tail = word[len(link):].lstrip("/")
                if name == "into:ln" and tail == os.path.basename(dest):  # the same `ln`, its last operand read as a directory
                    continue
                new = (dest.rstrip("/") + "/" + tail, name)
            else:
                continue
            if new not in out and len(new[0]) <= PATH_MAX:  # `ln -s a a/b`: a link below itself grows until PATH_MAX
                out[new] = None
                queue.append(new)
                if len(out) > WRITTEN_MAX:
                    raise TimeoutError("through_links")
    return list(out)


def rules_file_written(line, targets=None):
    """A command that writes, moves or removes the project's rules file; reading it or a mode change passes.
    targets: operand_targets(line), when the caller has it already."""
    return any(names_rules(w) for w in redirect_targets(line)) or any(
        names_rules(w) for w, name in (operand_targets(line) if targets is None else targets)
        if name not in MODES and not name.startswith("into:"))


def bash_path(word):
    """A view reads `$HOME/x` as `HOME/x`, i.e. `~/x`. Only a line with a `$` or a backquote can hold that: without one,
    `HOME/x` is a relative directory named HOME."""
    if not LINE["vars"]:
        return word
    word = FIRMLINK_HOME.sub("HOME", word, count=1) if FIRMLINK_HOME.match(word) else word
    if word.startswith("/"):  # the name counts where the path with its `.` and `..` folded has it
        folded = os.path.normpath(word)
        named = USER_HOME.match(folded)
        if named:
            word = "HOME" + folded[named.end():] + ("/" if word.endswith("/") else "")
    if re.match(r"[~^=]HOME(/|$)", word):  # the view dropped the `$` of a zsh `$~HOME`, `$^HOME`, `$=HOME`
        word = word[1:]
    return "~/" + word[5:] if word.startswith("HOME/") else "~" if word == "HOME" else word


def protected_written(targets, reds):
    """protected() of the first written path; a mode change counts only for hook config (`chmod -x .husky/pre-commit`)."""
    for word, name in [(w, ">") for w in reds] + [t for t in targets if t[1] != "git-other"]:
        if name.startswith("into:"):  # `cp x/.zshrc ~`: the file the copy creates, when its directory holds protected files
            joined = bash_path(word)
            kind = None
            if holds_protected(os.path.dirname(joined) or joined):
                kind = protected(joined) or ("protected" if holds_protected(joined) else None)  # a directory holding protected files
            if kind and kind != "rules":
                return kind
            continue
        kind = protected(bash_path(word)) if word not in ("", "-") else None
        if kind and kind != "rules" and (name not in MODES or kind == "hooks"):
            return kind
        if name.startswith("dir:") and word not in ("", "-") and holds_protected(bash_path(word)):
            return "protected"
    return None


PM_DIR = {"-C", "--dir", "--prefix", "--cwd"}


def dirs_entered(line):
    """`cd X`, a git write under `git -C X`, and a package manager's PM_DIR value (a script it runs writes there)."""
    out = []
    for seg in re.split(r"[;&|()`]", line):
        words = unredirected(split_words(seg))
        pos = exec_positions(words)
        for i in pos:
            name = words[i].rsplit("/", 1)[-1]
            if name in ("cd", "chdir", "pushd"):
                out += next(([w] for w in words[i + 1:] if not w.startswith("-")), [])  # past `-P` and `--`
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
                    j += 2 if words[j] in GIT_GLOBAL_VALUE or words[j] == "--config-env" else 1
                if j < len(words) and git_writes(words[j], words[j + 1:]):
                    out += dirs
    return [d for d in out if d]


def worktree_written(cwd, targets, reds, views):
    """From a linked worktree, a Bash write into another one; a temp path counts too, since a worktree may live there."""
    keep = lambda w: w and not w.isdigit() and w != "-"
    words = dict.fromkeys([w for w, name in targets if name != "git-other"] + reds)
    # A directory entered is never a plan file: `cd` or `git -C` into the plans directory runs anything there.
    dirs = dict.fromkeys(d for v in views for d in dirs_entered(v))
    if not any(keep(w) for w in words) and not any(keep(d) for d in dirs):
        return False  # nothing written or entered: no need to look at the worktrees
    if not linked(cwd)[0]:
        return False
    return any(other_worktree(cwd, bash_path(w)) for w in words if keep(w)) or any(
        other_worktree(cwd, bash_path(d), False) for d in dirs if keep(d))


def stashes(cwd, views):
    """From a linked worktree, a `git stash` that adds or takes an entry: every worktree shares the stash."""
    if not any("stash" in v for v in views) or not linked(cwd)[0]:
        return False
    for v in views:
        for seg in re.split(r"[;&|()`]", v):
            for words in readings(split_words(seg)):  # a view reads a quoted `#` (`git -C '#d' stash`) as a comment
                for sub, rest in git_subs(words, exec_positions(words)):
                    if sub == "stash" and (not rest or rest[0].startswith("-")
                                           or rest[0] in ("push", "save", "pop", "apply", "branch")):
                        return True
    return False


def delegate(raw, cwd):
    """A subagent or a parallel-lanes lane; the run's `_integrate` worktree is the orchestrator's own, so it is none."""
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
        words = split_words(seg)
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
    return hook_json(raw).get("cwd")


# npx options after which it fetches nothing (`--no`) or runs a shell line (`-c`); `-y` is the install check's.
NPX_OFF = {"--no", "--no-install", "-y", "--yes", "-c", "--call"}


def npx_packages(rest):
    """Each `-p`/`--package` value, else the first operand; none after NPX_OFF, and a path (`./bin/x`) is no package."""
    pkgs, j = [], 0
    while j < len(rest) and rest[j].startswith("-"):
        o = rest[j]
        j += 1
        if o in NPX_OFF or o.startswith("--call="):
            return []
        if o == "--":
            break
        if o in ("-p", "--package") and j < len(rest):
            pkgs.append((rest[j], True))
            j += 1
        elif o.startswith("--package="):
            pkgs.append((o.split("=", 1)[1], True))
    if not pkgs and j < len(rest):
        pkgs = [(rest[j], False)]
    return [(p, named) for p, named in pkgs if p and not p.startswith((".", "/", "~"))]


def npx_local(bases, spec, named=False):
    """npx runs the spec without a download; a git or URL spec never is, an odd-shaped one counts (fail open). named: the spec
    is a `-p`/`--package` value. A scoped name or a named package is local only as node_modules/<name> (libnpmexec looks
    nowhere else); a bare unscoped name without a version is also local as a `.bin` entry or a program on PATH."""
    if ":" in spec:
        return False
    name = "@" + spec[1:].split("@", 1)[0] if spec.startswith("@") else spec.split("@", 1)[0]
    if not re.fullmatch(r"(@[\w.-]+/)?[\w.-]+", name):
        return True
    binary = name.rsplit("/", 1)[-1]
    strict = named or spec.startswith("@") or "@" in spec
    if not strict and on_path(binary):
        return True
    for base in bases[:1] + bases[1:][-7:]:  # cwd and the latest `cd` targets bound the disk work
        d = resolve(base)
        for _ in range(64):
            modules = os.path.join(d, "node_modules")
            if (not strict and os.path.lexists(os.path.join(modules, ".bin", binary))) or os.path.isdir(os.path.join(modules, name)):
                return True
            up = os.path.dirname(d)
            if up == d:
                break
            d = up
    return False


FETCH_WORDS = ("npx", "dlx", "bunx", "pnpx", "bun", "npm", "uvx", "pipx", "uv", "pnpm", "yarn")


# Options that take a value, per runner: pnpm's `-w` is `--workspace-root` and takes none, npm's names a workspace.
RUNNER_COMMON = {"--registry", "--cache", "--userconfig", "--globalconfig", "--loglevel", "--reporter", "--store-dir",
                 "--virtual-store-dir", "--tag", "--otp", "--scope", "--node-options", "--script-shell", "--cache-folder",
                 "--modules-folder", "--proxy", "--https-proxy", "--config", "--workspace-concurrency", "--network-concurrency"}
RUNNER_VALUE = {"npm": PM_VALUE | RUNNER_COMMON | {"-w", "--workspace"}, "pnpm": PM_VALUE | RUNNER_COMMON,
                "yarn": PM_VALUE | RUNNER_COMMON | {"--cwd"}, "bun": PM_VALUE | RUNNER_COMMON | {"--cwd", "-c"}, "pipx": set(),
                # uv's global and cache options that take a value (`uv --help`)
                "uv": {"--cache-dir", "--color", "--allow-insecure-host", "--directory", "--project", "--config-file"}}


def runner_sub(rest, subs, runner=""):
    """The first non-option word of rest when it is one of subs, and the words after it; else None. The value of a
    package-manager option (`pnpm -C dir dlx`, `npm --prefix dir exec`) is no subcommand."""
    values = RUNNER_VALUE.get(runner, PM_VALUE)
    j = 0
    while j < len(rest):
        w = rest[j]
        if not w.startswith("-"):
            return rest[j + 1:] if w in subs else None
        # an option not listed, followed by a URL, takes it as its value
        j += 2 if w in values or (j + 1 < len(rest) and "://" in rest[j + 1] and "=" not in w) else 1
    return None


def on_path(name):
    return any(d and os.access(os.path.join(d, name), os.X_OK) for d in os.environ.get("PATH", "").split(os.pathsep))


UVX_VALUE = {"--python", "-p", "--spec", "--pip-args", "-c", "--cache-dir"}
# uvx options that pull a package or point at an index: the run fetches whatever the tool, even one on PATH.
UVX_FETCH = {"--from", "--with", "--spec", "-w", "--with-requirements", "--with-editable", "--index", "--index-url", "-i",
             "--default-index", "--extra-index-url", "--find-links", "-f"}


def uvx_unknown(rest):
    """`uvx`/`pipx run` fetches the first operand unless its binary is on PATH; `--from`/`--with`/`--spec` name a
    package to fetch, and a git or URL spec is never local."""
    j = 0
    while j < len(rest):
        w = rest[j]
        if w.partition("=")[0] in UVX_FETCH:
            return True
        if w.startswith("-"):
            j += 2 if w in UVX_VALUE else 1
            continue
        if w.startswith((".", "/", "~")):
            return False  # a local path, as for npx
        if ":" in w or "/" in w:
            return True  # a git or URL spec
        name = w.split("@", 1)[0].split("==", 1)[0].split("[", 1)[0]
        return bool(re.fullmatch(r"[\w.-]+", name)) and not on_path(name)
    return False


def npx_fetches(cwd, views):
    """`npx <package>` and its kin (`pnpm dlx`, `bunx`, `npm exec`, `uvx`) not installed locally: they download and run it."""
    if not (isinstance(cwd, str) and os.path.isabs(cwd) and os.path.isdir(cwd)):
        return False
    for v in views:
        low = v.lower()
        if not any(k in low for k in FETCH_WORDS):
            continue
        bases = [cwd]
        for seg in re.split(r"[;&|()`]", v):
            words = split_words(seg)
            if words[:1] in (["cd"], ["chdir"], ["pushd"]) and len(words) > 1:
                bases.append(os.path.join(bases[-1], os.path.expanduser(words[1])))
            for i in exec_positions(words):
                w, rest = words[i].rsplit("/", 1)[-1].lower(), words[i + 1:]
                if w == "npx":
                    pkgs = npx_packages(rest)
                elif w in ("npm", "pnpm", "yarn", "bun"):
                    # `create <x>` (and `npm init <x>`) runs the package create-<x>: it downloads it like dlx
                    made = runner_sub(rest, ("create", "init") if w == "npm" else ("create",), w)
                    if made is not None:
                        vals = RUNNER_VALUE.get(w, ())
                        if any(not s.startswith("-") and (k == 0 or made[k - 1] not in vals) for k, s in enumerate(made)):
                            return True
                        continue
                    sub = runner_sub(rest, ("exec", "x") if w == "npm" else ("dlx",) if w != "bun" else ("x",), w)
                    if sub is None:
                        continue
                    if w == "npm":  # `npm exec -y` has no install check of its own, unlike `npx -y`
                        pkgs = npx_packages([s for s in sub if s not in ("-y", "--yes")])
                    elif any(not s.startswith("-") for s in sub):
                        return True
                    else:
                        continue
                elif w in ("pnpx", "bunx"):
                    if any(not s.startswith("-") for s in rest):
                        return True
                    continue
                elif w == "uv":  # `uv -q tool run x`: the global options come before `tool`
                    sub = runner_sub(rest, ("tool",), "uv")
                    sub = None if sub is None else runner_sub(sub, ("run",), "uv")  # `uv tool -q run x`
                    if sub is not None and uvx_unknown(sub):
                        return True
                    continue
                elif w == "uvx":
                    if uvx_unknown(rest):
                        return True
                    continue
                elif w == "pipx":
                    sub = runner_sub(rest, ("run",), "pipx")
                    if sub is not None and uvx_unknown(sub):
                        return True
                    continue
                else:
                    continue
                if any(not npx_local(bases, p, named) for p, named in pkgs):
                    return True
    return False


def safe(check, *args):
    """A check that reads the disk or runs git: any failure counts as no hit (fail open); Slow is the slow ask. An OSError
    is the machine's (a file it cannot read, a spent git budget); anything else is a bug and is traced by crashed(), so a
    check handles the failures its input can cause itself."""
    try:
        return check(*args)
    except Slow:
        raise
    except OSError:
        return False
    except Exception:
        try:
            devos().crashed("guard")
        except Exception:
            pass  # the recorder failed too: the call still passes
        return False


LOG_BYTES = 1 << 20
SCAN_SECONDS = 4  # a backstop for the cost bound: the hook timeout is 10 s
SCAN_COST = 1500000  # command-position words times words in one view: about a quarter second of scanning
LINE_MAX = 131072  # JSON-escaped characters of a line the guard scans: Linux passes no longer argument to `bash -c`, and
# scanning one takes seconds on a slow machine
PATH_MAX = 1024  # bytes of a written path the guard resolves: macOS cannot open a longer one
WRITTEN_MAX = 2000  # distinct written paths a Bash line may name: each is resolved on disk, about 0.1 s per 2000
WRITTEN_SECONDS = 5  # from the start of the scan: past it, reading the written paths stops and the command asks; the
# checks after it (resolving the paths, git) must fit in what is left of the 10 s hook timeout
CHECK_SECONDS = 7  # from the start of the scan: past it, resolving the written paths stops and the command asks
DEADLINE = [0.0]  # the monotonic time cd_walk() and operand_targets() stop at (0: none)


# The hook input as main() decoded it, for ask_ids() and mode().
RAW = []


def hook_json(raw):
    """The hook input object; {} for input that is none, which a Bash call may be, since command() reads it by regex."""
    try:
        data = json.loads(raw)
    except (ValueError, RecursionError):
        return {}
    return data if isinstance(data, dict) else {}


def ask_ids():
    """A session_id hash, so the ask log can count asks per session without holding the id."""
    import hashlib  # here, not at the top: only an ask pays for it
    v = hook_json(RAW[-1]).get("session_id") if RAW else None
    return {"session": hashlib.sha256(v.encode("utf-8", "replace")).hexdigest()[:16]} if isinstance(v, str) and v else {}


def devos():
    """Imported only where needed: the ask log, the vault and git helpers are not every tool call's business."""
    import _devos  # guard.py put the hook directory on sys.path
    return _devos


def log(reason, rule, tool):
    """Append one ask-log line, never the command, the path or a raw id; rotates at LOG_BYTES."""
    d_ = devos()
    if os.environ.get("DEVELOPER_OS_GUARD_LOG") == "off" or d_.uid() is None:  # no user id (native Windows): no log
        return
    entry = {"ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "reason": reason, "rule": rule, "tool": tool}
    entry.update(safe(ask_ids) or {})
    d_.append_line("guard", "asks.jsonl", json.dumps(entry, separators=(",", ":")) + "\n", LOG_BYTES)


def skips_added(tool, inp, path, mark=SKIP_MARK):
    """More mark matches after the call than before; a Write compares with the regular file on disk."""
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
    """TEST_PATH relative to the project root, so a checkout under a directory named `tests` is not all tests."""
    base = cwd if isinstance(cwd, str) and os.path.isabs(cwd) else os.getcwd()
    where = target(base, path)
    root = toplevel(cwd) or resolve(base)
    return bool(TEST_PATH.search(where[len(root) + 1:] if where.startswith(root + os.sep) else where))


def auth_path(cwd, path, outside=True):
    """AUTH_PATH and DOC_PATH relative to the project root, as given (`..` folded) and with symlinks resolved, so a
    checkout under a directory named `auth` or `docs` neither asks for every file nor for none. outside: a path in no
    project is matched whole; without it, such a path is read in the repository that holds it, and passes in none."""
    base = cwd if isinstance(cwd, str) and os.path.isabs(cwd) else os.getcwd()
    joined = os.path.join(base, os.path.expanduser(path))
    # the root resolved first; the cwd as written for a path given through a link (`/var` for `/private/var` on macOS)
    roots = [r for r in (toplevel(cwd), os.path.realpath(base), os.path.normpath(base)) if r]
    for where in dict.fromkeys((os.path.normpath(joined), os.path.realpath(joined))):
        rel = next((where[len(r) + 1:] for r in roots if where.startswith(r + os.sep)), None)
        if rel is None and AUTH_PATH.search(where):
            rel = where if outside else repo_path(where)
        if rel is None:
            continue
        if AUTH_PATH.search(rel) and not DOC_PATH.search(rel):
            return True
    return False


def repo_path(where):
    """An absolute path relative to the git repository that holds it, or None when none does."""
    d = os.path.dirname(where)
    while not os.path.isdir(d):
        d = os.path.dirname(d)
    root = toplevel(d)
    full = os.path.join(os.path.realpath(d), os.path.relpath(where, d))
    return full[len(root) + 1:] if root and full.startswith(root + os.sep) else None


def auth_written(cwd, targets, reds):
    """A Bash write (`sed -i`, a redirect, `cp`, `tee` ...) onto a path auth_path() matches."""
    words = [w for w, name in targets if name != "git-other" and name not in MODES and not name.startswith("dir:")]
    return any(auth_path(cwd, bash_path(w), outside=False) for w in dict.fromkeys(words + reds)
               if w and w != "-" and not w.isdigit())


AUTH_WORD = lazy_regex(r"auth|middleware|proxy", re.I)
LINKING = lazy_regex(r"(?:^|[\s;&|()`/])ln\s|(?:^|[\s;&|()`/])cp\s[^;&|]{0,200}?-(?:[a-zA-Z]{0,20}[sl]|-symb|-link)", re.I)


def piped_gate(line):
    """A gate run piped into tail, head or grep on a line that does not set pipefail."""
    return not PIPEFAIL.search(line) and PIPED_GATE.search(DUP.sub(" ", line)) is not None


def in_session_repo(d):
    """A project `env` block could point CLAUDE_CONFIG_DIR into the repository, so such a directory is ignored."""
    return devos().in_session_repo(d, safe(hook_cwd, RAW[0]) if RAW else None)


def vault_path():
    """The vault directory as notices.py reads it, never from the project; None when unset."""
    v = devos().vault_path(safe(hook_cwd, RAW[0]) if RAW else None)  # the hook's cwd, from its input
    return resolve(v) if v else None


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
    """`Remove-Item` with `-Recurse` and `-Force` (`-fo`: `-f` alone is ambiguous with `-Filter`), as `rm -rf` asks."""
    for seg in re.split(r"[;&|()`]", line):
        words = split_words(seg)
        for i in starts(words):
            if words[i].lower() not in PS_REMOVE:
                continue
            on = [w.split(":")[0].lower() for w in words[i + 1:]
                  if w.startswith("-") and w.split(":", 1)[1:] not in (["false"], ["0"])]
            if any("-recurse".startswith(w) for w in on if len(w) > 1) and any(
                    "-force".startswith(w) for w in on if len(w) > 2):
                return True
    return False


# Data in a URL; a query piece counts per slash segment, so a `?next=/Account/...` path adds nothing but base64 does.
B64_RUN = lazy_regex(r"[A-Za-z0-9+=_-]{64,}")
B64_PIECE = lazy_regex(r"[A-Za-z0-9+/=_-]{16,}")
SLUG = lazy_regex(r"[A-Za-z0-9]{1,15}(?:-[A-Za-z0-9]{1,15}){3,}")
SLUG_MAX = 120
HEX_RUN = lazy_regex(r"[0-9a-fA-F]{80,}")
QUERY_MAX = 512
URL_MAX = 8192
ENCODED_MAX = 96
# A URL in a command line, whole: & and ? are part of it, so a split at command separators does not cut it.
LINE_URL = lazy_regex(r"https?://[^\s'\"`;|()<>]+")


def encoded(run):
    """Mixed case and a digit, and not a slug (an article title) of SLUG_MAX letters or fewer."""
    return bool(re.search("[A-Z]", run) and re.search("[a-z]", run) and re.search("[0-9]", run)
                and not (len(run) <= SLUG_MAX and SLUG.fullmatch(run)))


def leaks(url):
    """A URL a fetch would send a secret or bulk data with; a heuristic that misses a patient leak."""
    if not isinstance(url, str):
        return False
    if len(url) > URL_MAX:  # bulk data whatever it holds, asked before any search runs over it
        return True
    from urllib.parse import unquote  # here, not at the top: only a WebFetch pays for it
    u = unquote(unquote(url))
    query = u.split("#", 1)[0].partition("?")[2]
    runs = any(encoded(r) for r in B64_RUN.findall(u))
    volume = sum(len(s) for p in B64_PIECE.findall(query) for s in p.split("/") if len(s) >= 16 and encoded(s))
    return (bool(SECRET.search(u)) or len(query) > QUERY_MAX or runs or volume >= ENCODED_MAX
            or bool(HEX_RUN.search(u)))


QUIET_FILE = "developer-os-guard.json"
RULE_NAME = lazy_regex(r"[a-z0-9-]{1,64}")
QUIET = []


def quiet_path(shown=False):
    """None inside the session's repository; no exception for a home that is a repository: `$HOME` is env too."""
    home = os.environ.get("CLAUDE_CONFIG_DIR") or ("~/.claude" if shown else os.path.expanduser("~/.claude"))
    if shown:
        return os.path.join(home, QUIET_FILE)
    return None if in_session_repo(home) else os.path.join(home, QUIET_FILE)


def quiet():
    """The rule names and REASONS keys the user quieted; anything malformed quiets nothing. Read only on a hit."""
    if QUIET:
        return QUIET[0]
    QUIET.append(frozenset())
    path = quiet_path()
    if path is None or os.path.islink(path) or not os.path.isfile(path) or os.path.getsize(path) > RULES_BYTES:
        return QUIET[0]
    try:
        with open(path, "rb") as f:
            data = json.loads(f.read(RULES_BYTES + 1).decode("utf-8"))
    except (ValueError, RecursionError):
        return QUIET[0]
    names = data.get("quiet") if isinstance(data, dict) and set(data) == {"quiet"} else None
    if isinstance(names, list) and len(names) <= RULES_MAX and all(isinstance(n, str) and RULE_NAME.fullmatch(n) for n in names):
        QUIET[0] = frozenset(names)
    return QUIET[0]


# The asks that guard config files and the scan bound: they never call loud(), so no quiet entry silences them.
UNQUIET = {"protected", "rules", "hooks", "slow"}
# SOFT rules add context instead of asking in AUTO_MODES; `tests` asks in every mode by decision of 2026-12-09 (D6).
AUTO_MODES = {"auto", "bypassPermissions"}
SOFT = {"noverify", "tests-config", "install-update"}
SOFT_HITS = []  # (reason, rule) of the soft hits loud() let through as context


def mode():
    v = hook_json(RAW[-1]).get("permission_mode") if RAW else None
    return v if isinstance(v, str) else ""


def loud(reason, rule=None):
    """False when quieted or SOFT in AUTO_MODES; no env variable quiets an ask, since a project `env` block could set it.
    The reason key `noverify` quiets only its own rule: `hookspath` and `noverify-push` ask in every mode (D6)."""
    rule = rule or reason
    if ({rule} if reason == "noverify" else {reason, rule}) & (safe(quiet) or frozenset()):
        return False
    if rule in SOFT and safe(mode) in AUTO_MODES:
        SOFT_HITS.append((reason, rule))
        return False
    return True


def tag(reason, rule):
    """The rule id for every reason, with its quiet hint unless UNQUIET or the quiet file would be ignored here."""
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
        elif safe(auth_path, cwd, path) and loud("auth", "auth-path"):
            ask("auth", "auth-path", name)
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
    if len(cmd) > LINE_MAX:  # before any scan, so the ask cannot arrive after the hook timeout, however slow the machine
        ask("slow", tool=shell)
        return
    began = time.monotonic()  # before the first search over the line, so the views' time bound counts every one
    if shell == "PowerShell":  # its continuation is a backquote: a line may end in a path's backslash
        cmd = cmd.replace("\\\\\\n", "\\\\ \\n")
    cmd = continued(cmd, False)  # before messages(), which reads a heredoc's lines as they stand
    flat = continued(cmd, True)
    # What the views lose (they drop `$`); `cd` is read from the views below, where `\n` and quotes no longer hide it.
    LINE.update(cwd=safe(hook_cwd, raw), tmpdir=TMPDIR_REF.search(flat) is not None,
                vars=re.search(r"[$`]", TMPDIR_REF.sub("", flat)) is not None,
                pushvar=push_var(flat.replace("\\\\\\n", "")))
    LINE.update(rm_expansions(flat) if LINE["vars"] else {"hidden": False})
    cmd = continued(messages(cmd), True)
    # Read after messages(): a commit message that names push.default is no config the push reads.
    LINE["pushcfg"] = re.search(r"push\.default", cmd, re.I) is not None
    plain = decoded(cmd)  # a tab or newline in the line is `\t` or `\n` in cmd
    plain = cmd if plain is None else plain
    LINE["substvar"] = GCE_SUBST.search(cmd) is not None or GCE_SUBST.search(plain) is not None
    LINE["spaced"] = spaced_config_runs(plain)
    LINE["headers"] = header_words(plain)
    LINE["hookspath"] = hides_hookspath(plain)
    LINE["fakeflag"] = fake_flag(plain)
    LINE["textsign"] = shell_text_sign(plain)
    LINE["kubespace"] = kube_space(plain)
    LINE["tarvar"] = TAR_VARIABLE.search(plain) is not None
    LINE["fakelist"] = "unzip" in plain.lower() and any(
        re.search(r"\s", m.group(0)) and UNZIP_LIST_WORD.search(m.group(0)) for m in quoted_spans(plain))
    LINE["tempvars"] = write_made(plain) if read_only(raw) else frozenset()
    LINE["dlsub"] = "curl" in plain.lower() or "wget" in plain.lower()
    LINE["dlsub"] = LINE["dlsub"] and arg_download(plain)
    # Quotes are not tracked: an extra ask costs one click, a missed install rewrites the lockfile.
    one = joined(cmd)
    views = list(dict.fromkeys([
        view(cmd, ";"), view(cmd, " "), view(cmd, ";", True), view(cmd, " ", True), view(cmd, " ", join_commas=True),
        view(cmd, ";", shell_ws=True), view(cmd, ";", True, shell_ws=True), view(one, ";"),
        view(cmd, ";", mask=True), view(cmd, " ", mask=True)]))
    LINE["cd"] = any(re.search(r"(?:^|[\s;&|()`])(?:cd|chdir|pushd|popd)(?:[\s;&|()`]|$)", v) for v in views)
    LINE["elsewhere"] = LINE["cd"] or any(map(git_elsewhere, views))
    LINE["feeds"] = (agent(raw) not in READ_ONLY | WRITERS or re.search(r"\$\(|`", plain) is not None
                     or runs_variable(plain) or any(map(feeds_line, views)))
    for v in views:
        # Past the hook timeout Claude Code would run the command unchecked, so a slow one asks instead.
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
    # Redirects in unquoted()'s reading, so a quoted `>` (`grep ">> .env" docs`) is no write.
    DEADLINE[0] = began + WRITTEN_SECONDS
    try:
        per_view = [operand_targets(v) for v in views]
        # a glob group (`>> ~/.(ssh|x)/f`) holds `|` and `(`, which the redirect reader takes for operators: read it as `*`
        reds = list(dict.fromkeys(redirect_targets(glob_star(u)) + entered_redirects(u.replace("\n", ";"))
                                  if u is not None else [
            w for v in views for w in redirect_targets(glob_star(v)) + entered_redirects(v)]))
        targets = list(dict.fromkeys(t for ts in per_view for t in ts))
        cwd = safe(hook_cwd, raw)
        # The same writes read from the hook's directory, where a relative `cd` or link matters: every path is absolute then.
        rooted, start = [], (cwd if isinstance(cwd, str) and os.path.isabs(cwd) else safe(os.getcwd) or "/",)
        linking = any(LINKING.search(v) for v in views)
        # a relative write after a `cd` into a relative directory (`cd .claude && echo {} > settings.json`) is read from the
        # hook's directory too, so protected_written() sees the path the shell writes
        if linking or LINE["cd"]:
            if any(len(SEPARATOR.findall(v)) > ROOTED_MAX for v in views):  # a second walk of so many commands takes seconds
                raise TimeoutError("rooted")
            rooted = list(dict.fromkeys(
                [t for v in views for t in operand_targets(v, start)] + [(w, ">") for v in (
                    [u.replace("\n", ";")] if u is not None else views) for w in entered_redirects(v, start)]))
        if linking:
            links = {}
            for v in views:
                links.update(line_links(v, start))
            linked_to = through_links(links, dict.fromkeys(rooted + targets + [(w, ">") for w in reds])) if links else []
        else:
            linked_to = []
        # a quoted `>` is no write: the redirects of unquoted()'s reading, or of every view when it cannot read the line
        scoped = writer_redirects([u] if u is not None else views, start) if agent(raw) in WRITERS else []
    except TimeoutError:  # a crafted line that outlasts the hook timeout would run unchecked: ask instead
        ask("slow", "slow-written", shell)
        return
    DEADLINE[0] = 0.0  # later checks call it inside safe(), where a raise would read as no hit
    # each written path is resolved on disk: bound that work too, by their number and by the length of each (a path over
    # PATH_MAX cannot be opened, and resolving one costs time the hook does not have)
    if len(targets) + len(reds) + len(linked_to) > WRITTEN_MAX or len(rooted) > 2 * WRITTEN_MAX or len(
            scoped) > 2 * WRITTEN_MAX or any(len(t if isinstance(t, str) else t[0]) > PATH_MAX
                                             for t in targets + reds + rooted + scoped):
        ask("slow", "slow-written", shell)
        return
    CHECK_DEADLINE[0] = began + CHECK_SECONDS
    try:
        if any(rules_file_written(v, ts) for v, ts in zip(views, per_view)) or any(
                names_rules(w) for w, name in linked_to if name not in MODES and not name.startswith("into:")):
            ask("rules", "rules", shell)
        elif kind := safe(protected_written, targets + linked_to + (rooted if LINE["cd"] else []), reds):
            ask(kind, kind, shell)
        elif safe(worktree_written, cwd, targets + linked_to, reds, views) and loud("worktree", "worktree-bash"):
            ask("worktree", "worktree-bash", shell)
        elif safe(stashes, cwd, views) and loud("stash"):
            ask("stash", "stash", shell)
        elif read_only(raw) and (redirect or any(writes(v) for v in views + ([u.replace("\n", ";")] if u is not None else [])) or any(
                w and not safe(scratch, w) for w, _ in linked_to)) and loud("readonly"):  # a path through a link the line makes
            ask("readonly", tool=shell)
        elif read_only(raw) and (out := sent(views, u, cmd)) and loud(*out):
            ask(*out, tool=shell)
        elif agent(raw) in WRITERS and any(writer_git(v, agent(raw)) for v in views) and loud("agentgit", "agentgit-" + agent(raw)):
            ask("agentgit", "agentgit-" + agent(raw), shell)
        elif agent(raw) in WRITERS and (out := sent(views, u, cmd, False)) and loud(*out):
            ask(*out, tool=shell)
        elif any(safe(out_of_scope, agent(raw), cwd, p)
                 for p in scoped + [w for w, name in linked_to if agent(raw) in WRITERS and name == ">" and not scratch(w)]) and loud(
                "scope", "scope-" + agent(raw)):
            ask("scope", "scope-" + agent(raw), shell)
        elif safe(delegate, raw, cwd) and any(delegate_git(v) for v in views) and loud("delegate"):
            ask("delegate", "delegate", shell)
        elif safe(project_command, cwd, views) and loud("project", "project-command"):
            ask("project", "project-command", shell)
        elif safe(npx_fetches, cwd, views) and loud("npx", "npx-download"):
            ask("npx", "npx-download", shell)
        elif safe(auth_written, cwd, targets + (rooted if linking or any(AUTH_WORD.search(v) for v in views) else []) + linked_to,
                  reds) and loud("auth", "auth-path"):
            ask("auth", "auth-path", shell)
    except Slow:  # a link chain or a path walk the hook has no time for would run unchecked at the timeout: ask instead
        ask("slow", "slow-written", shell)
        return
    finally:
        CHECK_DEADLINE[0] = 0.0
    if not ASKED:
        extra = [COMMIT] if any(commits(v) for v in views) else []
        if safe(piped_gate, u if u is not None else cmd):
            extra.append(PIPE)
        context(extra)
