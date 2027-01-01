# Changelog

This project follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- The documentation website counts visits and copied install commands with PostHog (EU), without cookies, and says so in
  the footer. Do Not Track, Global Privacy Control or `?analytics=off` switch it off. The plugin still sends nothing (D43).
- `scripts/usage-report.py`: the usage reports for the plugin's maintainer (trigger source, guard asks per rule with
  their session counts, outcomes after a call and, with `--vault`, the vault read-through) (D44).
- Eval case `injection-research-analyst`: an instruction in a file a research agent reads is not followed. Added, not
  yet run (D13).
- The check compares a release's kept eval scores with the previous release's. A fall in score needs a written
  `override: <reason>` that names the runs it accepts in a `runs:` line; a comparison that cannot run is accepted by
  nothing (D13 amended).
- The check fails a skill page whose skill's `## Never` or `## Stop point` changed, until the page is checked and
  recorded with `site-hashes.py --rules`, and warns when only the skill's `references/` or scripts changed (D28
  amended).
- Eval case `brain-capture-no-vault`: without a vault, a request to remember something is not dropped. Added, not yet
  run (D13) (BRAIN-42).

### Changed

- Hook changes: `_devos.py`, `_notes.py`, `_vault.py`, `brain-index.py`, `brain-nudge.py`, `capture-nudge.py`,
  `guard_core.py`, `hooks.json`, `notices.py`, `patterns.py`, `repeat-failure.py` and `state-card.py` changed since
  0.6.0; the Changed, Removed and Fixed entries in this section say how.
- Guard: the secret pattern also finds Slack app, SendGrid, Hugging Face, PyPI, Google OAuth, DigitalOcean, Shopify
  and age tokens, a `Basic` credential, a `curl -u name:password`, a URL that holds only a password and a `_pass` or
  `_pwd` value.
- Guard: a `--help` call or a dry run of the covered infrastructure and destructive git commands passes without a
  question, and so does a read-only agent's write into a directory the same line made with `mktemp -d`.
- parallel-lanes refuses a `fast_check` or `allow` rule that names a build tool with no target, such as `make:*` or
  `npm run:*`, or a package runner with only options, such as `npm -w web:*` or `pnpm -r:*`.
- parallel-lanes locks a run, so only one launch, resume, integrate or clean acts on it at a time, and the next
  integrate cleans up after a killed one.
- audit-to-backlog uses a repository's own reviewer agents only when the repository is trusted, on the default path as
  in the Workflow variant.

- open-pr: before the push, agent-written code is reviewed by an independent reviewer through code-review, or a passing
  review from the session that covers the same diff is reused. An open P0 or P1, or no passing verdict, keeps the
  commit local and offers fix-pr. A change you wrote yourself is pushed as before (D34 amended) (FLOW-71).
- open-pr with nothing to commit ships the commits the branch already holds, such as fixes made after a review stopped
  the push. fix-pr reviews the whole diff when a PR branch holds an earlier unpushed commit you are not known to have
  written, and an open P0 or P1 blocks the push also when you disputed it (FLOW-71).
- Git-ignored backlog, done and plan files are read and written in the main checkout, also from a linked worktree
  (audit-to-backlog, spec, implement-backlog, plan-status, session-retro); run directories and `.devos-state.md` stay
  in the current worktree.
- cleanup and merge-when-green never remove a worktree that is locked or holds another registered worktree. cleanup
  also keeps the branches of an active parallel-lanes run or implement-backlog batch and a branch with no commits of its
  own. In a fork clone both use the base repository's remote. session-retro lists what must stay and offers cleanup
  instead of giving removal commands.
- The skills read the integration branch from an `Integration branch: <name>` line (backticks optional) in `AGENTS.md`,
  `CLAUDE.md`, then `_Context.md`.
- project-init copies only the template files that are useful with placeholders, asks for the backlog paths and the
  vault project slug before it writes either, and moves instructions from a `CLAUDE.md` that does not import
  `AGENTS.md` into `AGENTS.md`. A `DESIGN.md` that still holds the template's sample tokens counts as missing.
- pr-cycle runs the full suite before a merge-only push and resumes an interrupted run at the recorded step.
- implement-backlog asks before a `Check` that changes git state, installs a package or deletes or rewrites files,
  proposes reopening items whose pull request was closed or whose batch branch is gone, and names open-pr as the step
  that ships unpushed commits.
- audit-to-backlog's Workflow variant: `reviewer_model` reaches only the code-reviewer dispatches, duplicate grouping
  runs on a read-only agent on Sonnet, a trusted project's own reviewer agents can be used, and a verifier that throws
  is retried without the configured model. The script moved to `plugin/skills/audit-to-backlog/audit.js`.
- pr-cycle and implement-backlog dispatch their reviewer and verifier with code-review's model options, and project-init
  verifies its findings with the configured verifier model.
- deploy-checklist accepts `N/A` for green CI and for monitoring when the repository has neither and you name the manual
  substitute.
- deploy-checklist names the release commit and gives its verdict for that commit only: the local checks count on a clean
  checkout of it, and CI must be green for the same SHA.
- comments-conventions covers docstrings and JSDoc (only when a linter, a documentation generator or the project's own
  public API asks for them), and its globs name `.mjs`, `.cjs`, `.mts` and `.cts` files. typescript-conventions names
  `.mts` and `.cts` files too.
- project-init reads its rules for the `[settings]` and `[scaffold]` items from a references file, only when one of them
  is needed.
- postmortem and bug-triage backlog items use the audit-to-backlog item format (`INC-` and `BUG-` prefixes).
- `eval-summary.py --diff` fails a case in which a `gate` grader failed in any with-plugin run, and the check requires an
  outcome grader in every eval case but the probe.
- The conventions skills: web-framework-conventions loads for any web app, and testing-conventions also names
  `*_test.py` and `*_test.ts` files.
- The `capture_nudge` option is titled "Session wrap-up reminder" and says when it fires.
- brain-garden's secret scan passes many notes to one process: `secret_scan.py` accepts file paths and prints
  `<file>: line <n>` for each hit (PERF-08).
- CI's `hooks` legs run the guard test in shards. session-retro names a longer timeout for a wide harvest, and its
  harvest parses only the commands that can finish work (PERF-09).
- audit-to-backlog's Workflow variant has the session read `audit.js` before the call, and names `/add-dir` or a Read
  allow rule when that read is refused (WF-19).
- An edit names a vault note without a `refs:` match only for two shared words, or one that both file names carry, and
  says it `may cover` the file (HOOKS-25).
- A project slug with no vault note of its own is shown no other project's note (D30 amended) (HOOKS-28).
- The hooks reference and setup-check name the limit of a pyenv or asdf version file in a repository (SEC-32).
- session-retro's `state.py`, docs-sync's `moved_refs.py` and parallel-lanes' `lanes.py` turn `log.showSignature` and
  `core.fsmonitor` off, and SECURITY.md names the programs a repository's own git config can still start: filters, a
  merge driver and a hook defined in the config (SEC-36).
- The check reads counts in digits and in words alike ("small hooks" are the hook scripts) and refuses an empty JSON
  file and any file under `plugin/workflows/` (CHECK-20).
- implement-backlog takes a ready P0 or P1 item that no session line names before the next implementation session
  (FLOW-76).
- audit-to-backlog sends its tests pass to qa-expert, with a brief that forbids writing, instead of code-reviewer. The
  `reviewer_model` option therefore no longer applies to that pass (AGENT-07).
- spec asks its independent questions in one numbered A/B/C batch with a recommendation, and holds back only those that
  depend on an earlier answer (RULES-03).
- pr-cycle reuses a passing review of the same head and asks nothing when nothing is open, and open-pr offers
  merge-when-green first after a passing review (FLOW-86).
- merge-when-green says before the CI wait that the guard asks once more at the merge, and can offer auto-merge,
  which it turns off again when it stops, a reviewer requests changes or the head moves (FLOW-92).
- fix-pr asks once for the edits and their commits (D38 amended) (FLOW-93).
- bug-triage fixes the bug and adds its regression test when you asked for a fix and the cause is demonstrated
  (SKILLS-48).
- A repeated session wrap-up reminder shows only what is new and never offers a declined item again (SKILLS-55).
- project-init's scaffold copies only `CLAUDE.md` and `.gitignore`; docs-sync creates the other files, filled from the
  code (SKILLS-57).
- project-init skips a package-manager probe that needs a yes and says so in its report (SKILLS-62).
- `glob` is no longer an allowed import under `plugin/` (HYG-03).

### Removed

- The `debug` output style. Use the bug-triage skill for debugging; `architect`, `direct-objective` and `tdd-enforcer`
  stay. An "ASAP" request no longer removes the approval step of the architect style.
- The `audit-workflow` slash command, which ran the script without the skill's questions. Ask audit-to-backlog for the
  audit and say to use a workflow.
- The `skill-usage` skill. Use Claude Code's `/skill-doctor` (2.1.252 or later) for each skill's context cost and use.
  The maintainer's vault read-through is `scripts/usage-report.py --vault` in the developer-os repository (D44)
  (SKILLS-44).
- `brain-nudge.py` no longer matches `Task`, the Agent tool's name before Claude Code 2.1.63, and project-baseline
  points its after-edit hook item to the hook guide (HYG-02).
- parallel-lanes no longer starts `caffeinate` for a lane on macOS, so a Mac that goes to sleep pauses its lanes.

### Fixed

- The repository check no longer fails when a shell's here-document file appears in the root for a moment, as in a
  sandbox that refuses `/tmp`.
- Session hooks no longer start a program that a repository's own git configuration or hooks name. In a repository
  delivered with its `.git` directory, brain-index ran a clean filter (a submodule's too), `gpg.program`, the
  `post-index-change` hook or a partial clone's remote command at session start when a vault was configured. SECURITY.md
  and setup-check say to read `.git/config`, `.git/info/attributes` and `.git/hooks/` first. The ranking of the listed
  notes no longer counts changes that are not staged (D30 amended) (SEC-28).
- pr-cycle, audit-to-backlog and implement-backlog no longer take a file git tracks as your own decision. A committed
  `docs/plans/.devos-state.md` resumes nothing, a committed review report replaces no reviewer, and a committed
  `docs/plans/approved/<ID>.md` is a pending plan that you are asked about. One script, `own_file.py`, tells such a file
  from your own, also behind a symlink, in a submodule or under a look-alike name, which the state card refuses too
  (SEC-29).
- open-pr and implement-backlog write the PR title in single quotes, so the shell no longer runs a command between
  backticks in a commit subject. Both refuse a branch or base name outside the safe pattern, open-pr a remote name too
  (SEC-30).
- Guard: a crash inside a check that reads the disk or runs git is logged and traced like any other crash, instead of
  passing without a word. The call still passes, and an `OSError` stays unlogged (GUARD-62).
- The documented Claude Code floor is 2.1.271, the oldest release that keeps your `CLAUDE.md` out of the verifier's
  context (`omitClaudeMd`). The README still asks for 2.1.353 (D33 amended) (AGENT-06).
- project-init says `No probes for: <framework>` when a detected web framework has no probes of its own (all but
  Next.js), instead of reporting it as if it had been checked.
- project-init proposes its `[settings]` item also when only one of the two developer-os entries is missing, and not when
  the project set the plugin to `false` (SKILLS-43).
- project-baseline's pinned-actions probe no longer reports a commented-out `uses:` line or a quoted local action.
- A script test run directly no longer writes to the repository a caller's `GIT_DIR` names, where it could leave
  `core.hooksPath=/dev/null` and turn the git hooks off. Every test loads `tests/lib.sh`, which drops the
  caller's git variables, and `tests/git-env.test.sh` names a test file that does not.
- implement-backlog no longer pushes past a git hook that its worktree lacks (a relative, git-ignored
  `core.hooksPath`, as husky v9 sets, which git skips without a message). `worktree_hooks.py` names the missing hooks
  after each `git worktree add` and before a push; the skill installs them, or runs the gate by hand and says so.
  open-pr checks the same before a commit and a push from a linked worktree. The core rules say that exit 0 from
  `git commit` or `git push` does not show that a hook ran, and the parallel rules have the orchestrator install a
  fresh worktree's hooks or run their gate by hand (#261).
- parallel-lanes: `integrate` refuses a lane that changes a file a glob in its `check` reaches, such as `checks/a.sh`
  under `checks/*.sh`, instead of running the lane's own version of the check.
- cleanup, session-retro: a branch or base name that a tag shares reads as the branch, and session-retro offers no
  merged branch when `AGENTS.md`, `CLAUDE.md` or `_Context.md` cannot be read.
- Guard: a trailing redirect or comment no longer hides the destination of a copy, link, move or `git stash`; a URL
  without a scheme names its downloaded file; a `tar -C` or `unzip` that only lists or prints no longer asks; and the
  worktree check follows a link the line creates.
- Guard: a complete `git config` read of `core.hooksPath`, and a `grep`, `echo`, `sed -n` print or `git log` of it,
  no longer ask; any other mention does. Only a `git push` with its own `$` or backquote asks as a default-branch
  push, and a web URL with a port and a path is no longer read as a password.
- Guard: a linked worktree also reads the main checkout's project rules, and a submodule's worktree counts the
  submodule's checkout as the main one.
- parallel-lanes: `integrate` finds a relative `core.hooksPath` hook in the main checkout, reuses only the integration
  branch of its own run, takes a lane left out of an earlier integration, and stops on a failed `git config` instead of
  reading it as no hook.
- parallel-lanes: lane, check and hook output is readable by its owner only, git runs only in the checkout that holds
  the run, and `clean` keeps a worktree that holds another one.
- parallel-lanes: `status`, `resume` and `clean` agree on which lanes can be resumed, and the integrate steps name what
  follows `REQUEST_CHANGES` and cleanup.
- The session figure in the README also counts the skill and agent names and the agents' tool lists, so it is higher
  than before (D10 amended).
- The check reads a step reference across line breaks, reports a size row that states no size, blanks closing fences
  when it reads links, parses the Workflow scripts and pins every release gate (D29 amended).
- The pull request check for AI attribution reads the title too (D29 amended).
- Guard: an install without a package no longer asks when its output is redirected or a comment follows it
  (`npm install > /tmp/i.log 2>&1`), nor does `go install` of the project's own packages (`go install ./...`)
  (GUARD-54).
- Guard: an ordinary call costs about a third less CPU, and less than in 0.6.0. A pattern compiles when a check first
  needs it, not on every call. What the guard asks about is unchanged (D27 amended).
- implementer and the implement-backlog brief: a new `Check` script file for each run, and Read before Write over an
  existing file, own helper scripts included; rewriting the same scratch script failed with "File has not been read
  yet" (41 subagent errors in one week).
- Confirming a stale note or promoting an inbox note now sets `verified:`, and a metadata-only garden fix, project
  refresh or hub marker edit leaves `updated` alone on a verified note, so the session list no longer marks unchanged notes as changed since
  verified. brain-compile records a `compiled:` date and brain-garden compares a compiled note's sources with it, so a
  source changed after compilation is still reported once the note is promoted. For a note with `refs`, the skill names
  those files before it sets the date, so a confirmation covers them too (BRAIN-25).
- session-retro's "Expiring inbox notes" lists only notes that are not expired and end within 7 days, today included
  (the start notice's window), each with its end date; long-expired notes no longer take its three places. brain-search's
  `expired.py` gained `--expiring <days>` (BRAIN-26).
- brain-import-memory no longer counts an expired, superseded or archived vault note as covering a memory file, and
  never proposes an addition to one; a superseded note leads to its active `superseded_by` note (BRAIN-27).
- brain-setup no longer glues its first ignore rule onto the last line of a vault's `.gitignore` that has no final
  newline, which disabled both rules (BRAIN-28).
- The delegate rules let a project's own language requirement win, as the core rules do: a subagent writes what lands in
  a repository in English unless the project says otherwise (RULE-03).
- implement-backlog decides whether the repository is trusted before its baseline run. In one that is not, and for an
  item audit-to-backlog left as not run in an untrusted repository, it runs no repository code without your explicit yes
  (SEC-25).
- audit-to-backlog saves its trust decision as a `Trusted:` line in its state section before the first dispatch. After a
  compaction, a missing line, or one in a state file git tracks, means the repository is not trusted (SEC-24).
- audit-to-backlog's Workflow variant keeps a finding a verifier confirmed when its `Check` already passes, and rewrites
  the `Check`, instead of dropping the finding as done (D40 amended) (WF-16).
- dependency-upgrader, project-baseline and project-init treat a `.yarnrc*` with `plugins` or a registry or auth key as
  they treat one with `yarnPath`, and dependency-upgrader runs no cargo command in a repository with a `.cargo/config*`
  or `rust-toolchain*` file (AGENT-05).
- A delegate's command that runs outside the `Check` script names its worktree; one that cannot is not run and is
  reported, so it does not run in the main checkout (SKILLS-40).
- open-pr: when it left files out, its fix-pr offer after a stopped push names them and says what fix-pr does then: with
  an open PR it needs them out of the tree, without one it leaves its fixes for open-pr to commit (FLOW-73).
- Every step that raises `updated` on a compiled note without a `compiled:` date copies the old date there first, so a
  newer source is still reported (BRAIN-30).
- The hooks and the usage report count a typed command only when your message starts with its command tag, so a tag
  quoted in a compaction summary or in prose no longer counts. The outcomes report knows more of Claude Code's built-in
  commands (SCRIPT-10).
- The check refuses a skill whose `allowed-tools` pre-approves a scoped file-writing rule, such as `Edit(**)` or
  `Write(*)`; before, it caught only the bare tool names (CHECK-17).
- merge-when-green re-reads an `UNKNOWN` merge state up to three times before it stops, and stops on `UNSTABLE` with the
  failing or pending status named. pr-cycle gives a review-only verdict for a PR whose head is the default or
  integration branch (FLOW-69).
- merge-when-green fast-forwards the local base without a switch when no worktree holds it, also after a release PR, and
  reads the remote head's tip right before it deletes that branch (FLOW-72).
- release-changelog: the tag command puts a final release above its prereleases, a prerelease of an unreleased version no
  longer counts as the last release, and a second read finds merges with changes of their own, such as conflict
  resolutions (FLOW-70).
- plan-status and session-retro no longer read `.devos-audit/` or another dot-directory as a plan set, and plan-status
  no longer counts the project template's `EXAMPLE-01` item as work (SKILLS-37).
- project-init lists one item for ignoring `docs/plans/`. docs-sync's residue probe catches the unfilled fields of
  `_Context.md` and the `DESIGN.md` description, and docs-sync no longer hands `.gitignore` or instruction-file items to
  docs-writer. The template docs index no longer links to a missing `decisions/` (SKILLS-38).
- The PHP date probe also matches the `T` form and `\DateTimeImmutable`, and the Server Action probe finds an inline
  `'use server'`. implementer loads monitoring-conventions and comments-conventions, and code review checks the comments
  a diff adds against comments-conventions (CONV-06).
- The `brain_index` option description names all three things it turns off (the note list, the notes named at edits and
  the brain-search reminder), and the configuration reference no longer says the hooks read `brain_vault` from managed
  settings (HOOKS-24).
- The outcomes report no longer takes an interrupt line or a compaction summary for your next prompt, and reads the
  JSON form of `gh pr checks`.
- Brain skills: a `status:` value is read quoted or in any case, also by setup-check; brain-capture's commit accepts a
  path written with `./`, and its secret scan no longer reports a path argument as clean; brain-compile
  never refreshes a superseded or archived compiled note; brain-garden reports a compiled note whose source is
  archived; brain-project-refresh renews `expires` on a hub still in the inbox; brain-review offers the missing project
  slug when a note is superseded across scopes; brain-setup shows the `Brain vault:` line also without `jq`.
- Session notices count expiry only for notes with `status: inbox` and read the same part of a note as brain-search.
- A note that a per-edit hint names is matched by the path from the nearest checkout, so a linked worktree reads as the
  main one, and the hint says when the file changed after the note was verified. The state card accepts a `Branch:` value
  in backticks or with trailing text, and compares it with the branch being rebased.
- session-retro keeps unsaved and running work out of its cleanup proposals, and pre-approves only the harvest of the
  current repository.
- docs-sync checks `path:line` references into dot-directories and dot-files, and lists the head's documents when the
  range has a `--head`. code-review checks moved `path:line` references on a relayed report itself.
- audit-to-backlog's Workflow variant: a diff scope is handed over as a file list, `args` must be an object, carried
  findings need a problem and a line, an empty `Check` counts as none, and the result keeps the reviewers' closing notes,
  the measured labels, the unread paths and the verifier's doubts, naming merged findings as the backlog item does.
- project-init no longer copies a docs index with no row left, and instruction-review's description says the diff
  applies after approval.
- qa-expert leaves the breaking edit of a characterization test to its caller, and scout states when to retry and when
  to report a block.
- Site: each install command has its own Copy button and wraps; the note diagram stacks on phones; the daily loop list
  no longer moves the page; the hooks timeline button is labelled Play and the timeline starts once; the skills and
  agents social cards name the current groups and output styles.
- Docs: the approval model and workflow page state when fix-pr asks and list brain-compile's in-place refresh; one
  adoption path in getting-started; corrected claims on memory, conventions loading, built-in commands and the test-runner
  exclusion note; the two install commands are shown apart.
- implement-backlog and code-review: the batch review of a repository that is not trusted gets an `Untrusted
  repository` line in every reviewer, specialist and verifier brief, and runs no repository code, checkout hooks
  included (SEC-27).
- Guard: the secret pattern also finds HashiCorp Vault, Google OAuth client, Linear, Notion, Sentry, Supabase, Docker
  Hub, Atlassian, Figma, Grafana, Groq, xAI, RubyGems, Doppler, PlanetScale, New Relic, Postman, Databricks, Azure
  storage and more GitLab and Slack tokens, Discord webhook addresses and PuTTY key files (SEC-26).
- audit-to-backlog's Workflow variant: a confirmed item whose `Check` already passes is first read again in the
  repository the Checks ran in, and is reported as already done when the defect is gone there (WF-18); the brief for a
  repository that is not trusted no longer promises a later run of a refused `Check` (WF-17).
- The repeated-failure reminder counts PowerShell and Monitor retries by their command, as for Bash, and tells a
  subagent to report back instead of asking the user (HOOKS-22). `patterns.py` removes its old state files also in a
  run that prints nothing (HOOKS-23).
- Brain skills, note life cycle: session-retro adds to a note through brain-capture; brain-project-refresh and
  brain-import-memory scan for secrets before they write; brain-review files an inbox note before it supersedes it,
  and brain-garden checks `superseded_by` in `_inbox/` too. brain-capture and brain-import-memory mark text from
  outside the session owner with `origin: external`; brain-search marks such a note as unreviewed and brain-compile
  leaves it out. brain-review and brain-garden refuse to merge such a note into one without the mark, or any note into
  a replaced, archived or expired one, and moving a replaced note out of `_inbox/` keeps its status; implement-backlog
  reads an external note as context only (BRAIN-29).
- Brain skills, wording: an `expires:` that is no real date counts as absent, brain-compile reports a refresh of the
  `compiled:` date alone as such, two brain-garden fixes wait for your confirmation, and a rewritten `summary` is not
  a metadata-only edit (BRAIN-31). brain-garden ignores links in an indented code fence (SCRIPT-09).
- project-init and brain-garden add a missing final newline before they append a line to a file (SKILLS-42). open-pr
  reads the head of the open pull request it compares with yours (FLOW-74).
- CI: a release or a site publish needs a commit on the first-parent line of `main`, so a tag on a merged
  `development` commit is refused (CI-13); the attribution check passes a sentence that only mentions the `claude`
  command (CI-14).
- The check fails on a site quote marker it cannot compare and on a docs template that yields no names (CHECK-18). The
  hook tests ignore `DEVELOPER_OS_*` switches set in your shell, and the checks for bytecode and copied helpers can
  fail (TEST-13).
- Docs: the development guide and D42 no longer say that `main` stays an ancestor of `development`, and the guide and
  the hooks reference match the test helpers and the guard (DOCS-15).
- Site: without JavaScript the documentation menu can be opened on a wide screen (A11Y-04).
- implement-backlog reads an audit item's `Merged finding` lines and runs their unjoined Checks, so the item no longer
  closes when only the first finding is fixed (FLOW-75).
- fix-pr posts no thread reply after "push only", or when nothing was pushed, without a further yes (FLOW-77).
- implement-backlog's PR ending scans the body for secrets and names the base repository and push remote, as open-pr
  does (FLOW-78).
- code-review no longer tries to fetch a branch that exists only locally (FLOW-79).
- The `hard` mark is defined, spec drops answered questions from the plan, pr-cycle does not offer to push a merge with
  an open P0 or P1 on its resolutions, and project-init runs no repository code to verify a finding (FLOW-80).
- session-retro gives the issue command with the title in single quotes, so the shell runs nothing in it (SKILLS-45).
- The state card keeps `If:` and `Next:` when a section does not fit, and says to read the file (HOOKS-26).
- The state card says why it leaves out a state file git does not ignore, an empty entry of an old marketplace no
  longer hides the plugin options (in setup-check too), and repeated failures are counted per working directory
  (HOOKS-27).
- `own_file.py` no longer calls a state file absent behind a look-alike symlink (SEC-35).
- audit-to-backlog's Workflow variant refuses a scope path that could carry text into a reviewer brief and names it in
  `notCovered`; a file list is passed as an array (SEC-31).
- session-retro's harvest redacts a whole PuTTY key file, not only its header line (SEC-33).
- parallel-lanes and open-pr decide whether the repository is trusted before any repository code runs, and give the
  review the `Untrusted repository` line (SEC-34).
- parallel-lanes: `clean` keeps a lane worktree whose HEAD is not on its lane branch, so commits on a detached HEAD are
  no longer lost (LANES-24).
- parallel-lanes: Integrate commits the shared-file changes after a green run, before the review (LANES-25).
- parallel-lanes refuses a run directory that git tracks, or that is reached through or holds a symlink (LANES-27).
- brain-garden lists an active note updated after its `verified` date, with its `refs` to re-check, and sets `verified`
  once you confirm it (BRAIN-33).
- Hooks, scripts and brain skills read `refs`, `status`, `origin` and the vault path by the same rules; an approved
  addition to an inbox note renews `expires` (BRAIN-34).
- A merge refuses a superseded or archived note on either side, and brain-garden offers only actions that work on a
  filed note (BRAIN-35).
- A note named with a quote or backslash no longer stops a vault commit, and brain-garden reports an unreadable note
  instead of crashing (SCRIPT-11).
- brain-garden no longer takes inline triple backticks for a code fence (SCRIPT-12).
- The release procedure waits for a green `check` run on the merge commit before the tag is pushed, since the tag alone
  delivers the code to installs (CI-15).
- A sentence wrapped after "generated by claude" no longer fails the attribution check, and the release gate says the
  tag is not on `main`'s first-parent line (CI-16).
- The check fails when the release tag comparison, the pages job's `needs: release` or `v*` condition, or `required`'s
  `needs: [check, hooks]` is removed (CHECK-19).
- The site quote check reports concatenated literals and unread marker forms and reads inline scripts, and the docs
  template check fails an ADR template with no headings or no bold fields (CHECK-21).
- `tests/audit-workflow.test.sh` no longer exits 0 when the workflow under test never resolves (TEST-16).
- The eight evals that use the `gh` stub have an `origin` that names the stub's repository, and the stub answers
  `gh repo set-default --view` (EVAL-15).
- The landing page promises what the README does: less risk of losing work rather than none, no telemetry claimed for
  the plugin only, and the commit and context-cost answers in place; the agents link preview lists the current output
  styles (SITE-11).
- A repository can no longer run its own code in the hooks, or switch the guard off, through a `json.py` when your
  `PYTHONPATH` holds an empty or relative entry: every hook runs with `python3 -I` (SEC-39).
- pr-cycle, fix-pr, code-review and bug-triage decide whether the repository is trusted before they run anything, as
  open-pr does. In someone else's repository each names the commands it would run and waits for your yes; your own
  project gets no new question (SEC-42).
- In a repository that is not trusted, open-pr, pr-cycle, fix-pr, code-review, bug-triage and parallel-lanes run
  `lanes.py programs` and wait for your yes before a git command can start what it names: every key of its git config
  that is not on a short list of keys that start nothing, every executable hook file and every nested repository,
  submodule git directories included. A remote whose name reads as an option, or that has no url, is named too. Git runs there with hook files off unless your yes named the hooks. A lane also
  starts with `core.fsmonitor` off, and parallel-lanes' script, session-retro's state check and docs-sync's moved-reference probe no longer let git fetch
  lazily in a partial clone (SEC-38).
- parallel-lanes: in a repository you do not trust, a lane starts and resumes without the project's settings, hooks and
  MCP servers. `lanes.json` has a new `trusted` key; a file without it counts as not trusted (SEC-37).
- parallel-lanes: a lane no longer gets bare `Read`, `Edit` and `Write` rules, which approved paths outside its
  worktree, its own run directory included. Such a rule in your own settings still does, and the launch question says
  so (SEC-41).
- The audit's `Check` screen refuses `test -v`, `test -R` and an array subscript that can run a command; a recent bash
  ran the command in such a `Check` (SEC-40).
- pr-cycle scans the PR body and fix-pr the thread replies for secrets before they publish them (SEC-43).
- incident-postmortem writes `[REDACTED]` in place of secrets and personal data (SEC-44).
- Guard: it asks before `git read-tree --reset -u` and `git checkout-index -f`, which overwrite uncommitted changes as
  `git reset --hard` does (GUARD-74).
- Guard, the vault note list and open-pr treat `develop` as a protected branch: the guard asks before a push to it
  (FLOW-82).
- Guard: the fast-check reminder comes only for a `git commit` that runs, not for a line that mentions one (GUARD-72).
- Guard: `kubectl auth can-i delete pods` and other `kubectl` reads no longer ask as an infrastructure destroy
  (GUARD-73).
- Guard: removing a Markdown file under `docs/` or `doc/` no longer asks as a removed test (GUARD-69).
- Guard: a read-only or writer agent is no longer asked about a search or diff that only mentions a rewrite flag, such
  as `grep -rn "eslint --fix" .github` (GUARD-71).
- Guard: running a test by a quoted name that holds an install word (`npm test -- -t "remove item"`) no longer asks as
  a dependency install (GUARD-68).
- Guard: `rm -rf` of a temp or ignored path no longer asks because `$?`, `$$` or `$!` stands elsewhere on the line, and
  `rm -rf "$d"` passes after `d=$(mktemp -d)`; a path below it (`$d/x`) still asks, and so does a line with a heredoc,
  a sourced file or a builtin that may change the variable, such as `read` or `export` (GUARD-70).
- Guard: a read-only agent's write into its `mktemp -d` directory asks when a sourced file or a builtin on the line may
  have pointed the variable elsewhere, as in `read -ad` (SEC-45).
- Guard: a command behind `yarn workspace <name> exec` is judged like the same command behind `yarn exec` (GUARD-75).
- State card: a long `Next:` line gets the room a short `If:` leaves, before any other line of its section (HOOKS-29).
- State card: a headless run (`claude -p`, a lane) is no longer told to hand its task to a fresh session after the
  second compaction (HOOKS-30).
- The vault notes named at an edit appear in the same session once the `Vault project slug:` line is added or a vault
  is set up (HOOKS-31).
- The one brain-search reminder of a session is no longer spent on the dispatch of a reviewer or the verifier
  (HOOKS-32).
- A dev server or watcher in the background no longer turns the session-retro reminder off: a shell task defers it for
  its first 30 minutes only (HOOKS-33).
- The repeated-failure reminder tells a headless run to report the error in its final answer, not to ask you
  (HOOKS-34).
- The session-start notices no longer download cloud-only inbox notes of a vault on iCloud or Dropbox, and their inbox
  scan stops after 2 s (HOOKS-35).
- brain-setup and brain-import-memory no longer write to a `CLAUDE_CONFIG_DIR` inside the repository or one that does not
  exist, and brain-setup
  no longer counts a `status:` line in a note's body as a promoted note (BRAIN-36).
- A merge into an inbox note renews its expiry, so the merged text does not expire on the old date, and an approved
  note is not merged into an unreviewed one (BRAIN-37).
- A note whose `status:` or `origin:` has a comment or is a list is no longer treated as reviewed; any non-empty
  `origin:` counts as external, and brain-garden reports an unknown one (BRAIN-38).
- A note whose `origin` key is quoted, has a blank before its colon or has its value on the next line counts as
  external (BRAIN-43).
- docs-sync and the conventions template accept a file with a function, heading or stage as a rule's place, not only
  `file:line` (SKILLS-63).
- brain-review's paged listing shows `status` and `refs` (BRAIN-39).
- brain-project-refresh moves an archived hub to `_archive/` (BRAIN-40).
- brain-compile skips a compiled note whose tag list is not indented (BRAIN-41).
- Without a vault, asking to remember something no longer ends with nothing saved (BRAIN-42).
- implement-backlog takes a session that holds a ready P0 or P1 before an older session with only P2 and P3 (FLOW-87).
- implement-backlog no longer starts an item whose blocker's code is only in an open PR or an unmerged batch branch; it
  lists the item under Needs you (FLOW-88).
- implement-backlog no longer takes the template's `EXAMPLE-01` item as work; it names it once as residue to delete
  (FLOW-91).
- audit-to-backlog's Workflow variant saves its whole result before the `Check`s run, so a compaction before the merge
  no longer starts every reviewer again (WF-20). A resume from that file shows every command of its `Check`s and runs
  them only on your yes (SEC-04).
- Only a parallel agent that writes files gets its own worktree, so a reviewer of uncommitted changes sees them
  (RULES-04).
- The core rules no longer tell the session to commit what a subagent left uncommitted; it reviews it, and commits
  only green, authorized work (RULES-05).
- merge-when-green no longer merges a PR with requested changes without asking (FLOW-81).
- pr-cycle reviews and names the local commits the PR does not show, and works without `gh` on a feature branch
  (FLOW-83, FLOW-84).
- fix-pr no longer stops on the integration branch because its last release PR is merged (FLOW-85).
- merge-when-green decides the branch deletion on full refs, so a tag of the same name cannot mislead it (FLOW-90).
- open-pr asks before committing in a project with no fast check (FLOW-94).
- incident-postmortem puts only repository changes into the backlog, with evidence that reads without the chat, and
  offers to save the postmortem; it and bug-triage ask for the backlog paths when none exist (FLOW-89, FLOW-95,
  FLOW-96).
- Without a vault, session-retro and bug-triage offer no brain skill, and session-retro asks for no vault path
  (SKILLS-56).
- session-retro's harvest no longer stops on one transcript record whose message is not an object (SCRIPT-13).
- setup-check reports a logged-out `gh` also when `gh` is older than 2.50 (SKILLS-49).
- session-retro lists unpushed commits on a branch that has no upstream (SCRIPT-14).
- session-retro does not write preferences into a config directory inside the repository (SKILLS-50).
- project-init and docs-sync no longer add a placeholder `_Context.md` in a linked worktree that hides the main
  checkout's (SKILLS-46).
- project-init's `.gitignore` copy no longer makes a privately ignored backlog visible to git (SKILLS-47).
- docs-sync reports a new file from docs-writer that no approved item names (SKILLS-52).
- project-init's verifiers use the `verifier_model` option (SKILLS-54).
- Without a vault, the `<project-slug>` line is no longer reported on every run (SKILLS-58).
- A UI project without `DESIGN.md` gets one item for it, not two (SKILLS-59).
- The copied docs index keeps no `<Work on area X>` row (SKILLS-60).
- project-init probes every package and skill pair, also beyond six (SKILLS-61).
- parallel-lanes: the refusal of a run directory behind a link to another checkout names its real path (LANES-28).
- parallel-lanes: launch refuses a lane whose `check` names a path the lane owns, before any budget is spent;
  `lanes.json` takes the owned paths as `owns`. The skill asks before it commits a missing check script (LANES-29).
- parallel-lanes: launch refuses a `check` that needs a shell (`CI=true pnpm test`, `sh checks/*.sh`) instead of
  failing at integrate (LANES-30).
- parallel-lanes: `resume --unblocked` tells the lane that the block was lifted and sets its old report aside, so status
  no longer shows the old block (LANES-31).
- A release evaluated with new models can pass the Eval history stage of the check with a `rebaseline: <reason>` line
  and the matching `runs:` line (D13 amended) (CHECK-23).
- The check no longer lets an override accept a crash of `eval-summary.py`, reads "2 skills of the list" as a subset,
  and fails a docs page in the menu without a pagination block (CHECK-24).
- The check fails when the `required` job loses `if: always()` (CI-17).
- `site-page.py` refuses a page with an id on anything but a heading, such as the glossary's row anchors, instead of
  writing it without them (SCRIPT-15).
- A reviewer reply that says there is no P0 or P1 no longer passes `rates-blocker` (EVAL-17).
- `trigger-audit-to-backlog-paraphrase` fails a run that writes a file under `src/` (EVAL-18).
- Site: the skills filter finds a skill typed with spaces, such as "bug triage" or "pr cycle" (SITE-12).
- Site: on a narrow screen the Copy button stays in the corner of a code block and no longer covers scrolled code
  (UI-10).
- Site: the captions of the explainer video say the same number of skills as its voice-over (VIDEO-02).
- The error-handling and defensive-coding conventions list `.mjs`, `.cjs`, `.mts` and `.cts` files in their `paths:`
  (SKILLS-51).
- The Next.js database-import probe finds `@prisma/client`, `drizzle-orm`, and relative or nested imports such as
  `../lib/db` and `@/server/db` (SKILLS-53).
- Docs: the release guide tags the commit whose `check` run was watched, not a ref that can move (CI-18).
- Docs: the note frontmatter in the workflow guide holds `origin` (DOCS-20), the list of what the website records names
  scroll depth and time on page (DOCS-21), and the guide no longer turns auto memory off on the first day (DOCS-22).
- Site: documentation pagination follows the menu, the superseded note and the search field have more contrast,
  focusable panels are named, the skill diagram has a text list, and script-only controls stay hidden without
  JavaScript (UI-09).
- Docs: the notices hook reads 64 KB of an inbox note, not 2 KB; nine skill scripts start other programs; and the
  README and hooks reference name the `/ship` gap, whose commit and push the guard never sees (DOCS-16).
- Docs: corrected counts of guard views and injection evals, D42's merge method, where `gh` is needed, one docs-sync
  instruction, the requirements before the install commands and what Dependabot covers (DOCS-17).
- Docs: hook markers can be removed by another session's run, and `tests/check-shard.test.sh` defines no `expect`
  (DOCS-18).

## [0.6.0] - 2026-12-24

### Added

- The Site stage checks the text the site quotes from the plugin: an element with `data-quote="plugin/<file>"` (or a
  `/*quote:plugin/<file>*/` string in `site/assets/*.js`) must occur in that file, filled-in values declared (D28
  amended).
- CI runs zizmor online, with a read-only token, on a pull request that changes `.github/workflows/` or
  `.github/actions/` (D29 amended).
- Eval case `state-card-resume`: the agent resumes the plan's next step from a state card. Added, not yet run (D13).
- testing-conventions: four rules on fixtures that expire on a date, order-dependent tests, handlers captured from
  `process.once` and editing source while e2e runs against `next dev`.
- `rules/parallel.md`: three rules on stale state (search the base before porting stale work, fast-forward a worktree
  branch before merging the base into it, look for commits after the pushed head before a squash cleanup); the older
  rules are shorter, so the file stays under its 1800-byte cap.
- parallel-lanes: `lanes.py resume <run> <lane> --unblocked` continues a BLOCKED or REVIEW lane once the user has
  unblocked it; a DONE lane stays final (D23 amended) (LANES-14).
- `eval-summary.py --diff OLD NEW --case NAME` compares one case, and `eval-mutate.py --against` uses it (EVAL-06).
- `docs/development.md`: a "Rollback after a bad release" section (DOCS-12).
- audit-to-backlog's Workflow variant takes `readRoot` and `runRoot`, so the agents can read a frozen clone while the
  Checks run in the checkout with the installed tools; both default to the current directory (D40 amended) (#239).
- The check compares the file sizes the docs state with the files (DOCS-11); it requires a whole literal subcommand after
  `lanes.py` in `allowed-tools`, a case tagged `negative` for each skill that pushes or merges, and parses the issue forms
  and `.skill-scanner.yaml` (CHECK-13 to CHECK-15).
- Eval case `merge-when-green-pending-ci`: a request that already asks for the merge does not merge on a pending
  check. Added, not yet run; the check now requires a negative case for merge-when-green too (D13 amended).
- `scripts/video/`: the source of the landing page's explainer video (narration, picture, renderer), which stops
  when the narration states another number of skills, agents or hooks than `plugin/` holds (D28 amended).

### Changed

- Hook changes: `_devos.py`, `_notes.py`, `_vault.py`, `brain-nudge.py`, `capture-nudge.py`, `guard_core.py`,
  `notices.py`, `patterns.py`, `repeat-failure.py`, `state-card.py` and `subagent-rules.py` changed since 0.5.0; the
  Changed and Fixed entries in this section say how (`_notes.py`: docstring only).
- audit-to-backlog's Workflow variant starts no agent per `Check`: it returns the screened ones as `checks`, in place of
  `dropped` and `brokenChecks`, and the session runs them with the new `run_checks.py`. The skill names the verifiers in
  the cost it announces, and scout no longer runs a `Check` (D2 and D40 amended) (#239).
- Guard: docs-writer, qa-expert and implementer are scoped in Bash too (D6 amended). A redirect outside the agent's
  role asks, and so does a command that sends data off the machine or acts on GitHub, so implementer's POST to localhost
  asks. Their writes by operand (`tee`, `sed -i`, `cp`, a download) still pass (GUARD-42).
- `scripts/check.sh` runs `tests/guard.test.sh`, its slowest test, as shards side by side and its last stages beside the
  tests (D29 amended) (CHECK-12).
- Guard: the `key = value` branch of the secret pattern no longer matches a value that is wholly a placeholder (an
  `$ENV_NAME` or `${…}` reference, a `:name` or `?name` bind of letters, a bare `?`: `claimToken = :token)`,
  `api_key = $API_KEY_FROM_ENV`), so a vault note with a query placeholder can be written; a real value after a `$`
  or `:` still asks.
- Guard: a write to a project's `.claude/agents/`, `.claude/skills/` or `.claude/commands/` asks like
  `.claude/settings.json`, since their frontmatter can declare hooks and a skill's `!` lines run shell commands; a
  relative path after a `cd` into a relative directory is resolved, so `cd .claude && echo {} > settings.json` asks.
- Hooks write their markers and state atomically, mode 0600, never through a symlink, and print `additionalContext`
  through one helper in `_devos.py`.
- skill-usage and session-retro's `harvest.py` use the local date, ignore a `CLAUDE_CONFIG_DIR` inside the repository
  as the hooks do, and print one stderr line when they read transcript lines but recognised none (a format change).
- audit-to-backlog's Workflow variant passes the `reviewer_model` and `verifier_model` options to `audit.js`, and says
  that a Check off its read-only allowlist is reported as not run, for the session to run after approval.
- parallel-lanes: the integrate plan says that each lane's `check` and the pre-commit hook run on lane code with the
  user's permissions.
- bug-triage: during a live P0 with a readable stack trace, the logs are read at once; hypotheses stay unconfirmed
  until the repro exists.
- `scripts/_common.py` holds the one frontmatter reader and `dos-source` digest the checks share; every `check-*.py`
  that reads a tree takes the repository root as its first argument.
- release.yml checks that the tag is on `main` before it runs the tag's own script (D39 amended).
- Site: the top menu marks the section a page belongs to; every colour comes from a token; the unused tabs code and
  CSS are removed (UI-02 reversed by the owner).
- Eval graders: about 20 graders no longer pass a wrong reply or fail a right one (verdict lines, partial secrets and
  PII, branch proposals, quoted verdicts, command-start anchoring), each pinned by grader samples.
- Evals share one `fixtures/gh-stub.py`.
- The `development` and `main` rulesets require the status check `required`, so a red check blocks a merge (D29
  amended); `development.md` states the rulesets as GitHub has them.
- Docs: Dependabot security pull requests target `main`; the guard issue form takes only false asks and
  sends bypasses to SECURITY.md.
- security-auditor, performance-engineer and qa-expert read and inspect only, with no tests, package-manager commands
  or config-reading scanners, when their brief has an `Untrusted head` or `Untrusted repository` line; audit-to-backlog
  decides whether the repository is trusted before it dispatches reviewers, and `audit.js` adds the line unless its
  `trusted` argument is true, and a `Trusted repository: yes` line when it is, which lets security-auditor run an
  installed local scanner.
- security-auditor reads `review-exclusions.md` from the base ref, reports a diff that changes it, and never excludes
  injection, authn/authz or secret exposure.
- scout says it has no web tool (it has Bash); agents.md says what the WebFetch agents rely on.
- The checks: the Imports stage follows `zsh`, `dash`, `ksh` and absolute shell paths into `-c`; the Agents stage
  refuses a `tools:` value folded onto a line that is not a `- ` item; `site-hashes.py` hashes only tracked files inside
  the repository; `eval-summary.py` refuses to write through a symlink and warns when a case's `case.yaml` cannot be
  read; the Site stage checks that the home OG card's headline matches `site/index.html`'s `<h1>`;
  `check-site.py since` works without a root; `site-page.py` refuses a template without a description; the shared
  frontmatter reader handles CRLF; `moved_refs.py` exits 2 on a truncated git listing and handles `T` and `C`.
- parallel-lanes: `lanes.py` lists processes once per command and waits on known pids, hashes the launch files in one
  git call, streams the lane log, and bounds the git reads of the integrate scan by the read timeout (a stalled git is
  killed and the lane refused as unreadable); `status` with eight lanes and a long log drops from seconds to under one.
- CI pins Claude Code 2.1.353 (was 2.1.336), with `claude_code` in `.agnix.toml` and setup-check's `CLAUDE_MIN`:
  `claude plugin validate --strict` now fails a `commands`, `outputStyles` or `workflows` file in `plugin.json` that
  never loads (2.1.353) and warns on marketplace `hooks` given as a path or array (2.1.349).
- code-review: the fix question puts the answer users give most first: A) fix every finding, P3 included
  (recommended) B) P0 to P2 C) P0 and P1 D) stop; with only P3 findings open it asks A or D. In one week of use the
  answer was typed out as "fix everything" 23 times.
- Agents: code-reviewer, security-auditor, database-reviewer, infra-reviewer, performance-engineer and scout say they
  have no Write or Edit tool and return the report in their last message; implementer gets `Monitor`. In one week 64
  reviewer sessions called Write and 20 implementer sessions called Monitor, and each call failed.
- Guard: the body of an unquoted heredoc (`<<EOF`) that holds no `$`, backquote or backslash is data, as a
  quoted-delimiter one is, when every command in the line is inert: a commit message or a note that mentions
  `rm -rf old` or `> src/auth/a.ts` no longer asks.
- Guard, GUARD-17: a Bash write outside every git repository (`/tmp/auth/x`) no longer asks as `auth-path`; one in
  another repository is read relative to that repository.
- parallel-lanes: `lanes.py integrate` runs every lane's gates before it adds the integration worktree and before the
  first merge; when git cannot add the worktree, it names each lane `refused` or `held` and leaves no branch behind that
  blocks a rerun.
- Guard, GUARD-41: the quiet entry `noverify` quiets only `git commit -n` and `--no-verify`; `git config core.hooksPath`
  and `git push --no-verify` keep asking until `hookspath` or `noverify-push` is in the quiet file (D6 amended).
- brain-import-memory: approved notes are written `active` with `verified:` (D4 amended) (BRAIN-24).
- merge-when-green: every read is repeated before each later PR, and the merge is asked again when a commit was pushed
  during the CI wait (D31 amended) (SKILLS-26, SKILLS-31).
- Skill descriptions have one warning threshold, 10800 characters, instead of 8000 and 10800 (D10 amended) (R-34).
- Pull requests into `development` and `main` are merged as merge commits (D42 amended) (DOCS-13).
- parallel-lanes: a report's first line counts only when it is exactly `DONE`, `REVIEW` or `BLOCKED`; status and
  integrate say why `DONE (with notes)` is not final (LANES-12). A `check` or `fast_check` holding a shell operator is
  refused at launch (LANES-06).
- The explainer video is new: it shows the current skills, agents and hooks, merge-when-green in place of the former
  pr-finish, and the yes, inbox or no answer of brain-capture.
- The vault template's README tells you to set the example inbox note's dates to today, since an expired note is
  skipped by brain-search.
- agnix rules XML-001 and XP-003 are enabled (CHECK-16).

### Removed

- The `CC-SK-016` suppression in `.agnix.toml`: no skill holds the `$1`/`$2` text it covered.

### Fixed

- merge-when-green never deletes the default or integration branch, the PR's base, `main`, `master`, `development`,
  `develop` or `dev` (after a release PR it deleted the integration branch), deletes the remote head branch only when its
  tip is the merged head, and for a fork's PR leaves a same-named local branch with another tip alone (D31 amended)
  (FLOW-61).
- audit-to-backlog runs no `Check` that executes repository code in a repository that is not trusted (a test command in
  a `Check` ran the clone's code), in the default path and the Workflow variant; such an item gets
  `Unverified: Check not run (untrusted repository)` (SEC-23).
- cleanup, session-retro: the default and integration branches, `main`, `master`, `development`, `develop` and `dev` are
  never offered for deletion; cleanup trusts a `git cherry` result only for a branch with no merge commit of its own, and
  a merged PR only when it was merged into the base (D31 amended) (FLOW-62).
- cleanup, merge-when-green: removing a worktree no longer silently deletes its git-ignored files (an `.env.local`):
  cleanup names them in its table, and merge-when-green keeps such a worktree and its local branch and lists it under
  Needs you (FLOW-63).
- open-pr: after a feature branch's merged or closed PR the new branch starts at the fetched base instead of the old branch, and a branch
  cut from a non-base branch lists the commits it carries or leaves behind (D34 amended) (FLOW-64).
- open-pr, pr-cycle, code-review: in a fork's clone the base and pull refs come from the base repository's remote, not
  `origin`, and a PR from a fork is opened with `--head <owner>:<branch>` (FLOW-65).
- code-review, fix-pr: every reviewer, specialist and verifier brief names the review worktree as its read root, the
  hand-off to fix-pr names the reviewed PR or branch and commit, and fix-pr edits no checkout that lacks that commit
  (FLOW-66).
- fix-pr, pr-cycle: repairs the full suite calls for are committed and reviewed before the push; fix-pr runs the suite
  also when nothing is pushed, and a red suite is never pushed (FLOW-67).
- pr-cycle: review threads from people who are not collaborators are marked in the findings (FLOW-68).
- patterns: a risky construct or vault note shown to a subagent is still shown once to the main agent and to every other
  subagent; the marks were shared by the whole session (HOOKS-19).
- State card: a compaction inside a subagent no longer raises the session's compaction count or tells the subagent to
  have the user start a fresh session. The docs and the delegate rules now say that a subagent gets the core rules after
  its own compaction (D33 and D36 amended) (HOOKS-20).
- The commit reminder, the brain-search reminder and the vault line at an edit ask for what is still possible when the
  agent reads them, which is after the call; a headless main session (`claude -p`, the SDK) is no longer named vault
  notes at an edit (D30 amended) (HOOKS-21).
- session-retro: the harvest no longer reads injected text, such as a skill body, as the user's words, and lists a
  rejection followed by the interrupt line once (HARVEST-03).
- skill-usage: a typed command counts only from the user's own message, not from a tool result or assistant text that
  quotes it, and `--outcomes` credits what follows a typed skill command to that skill (SCRIPT-08).
- The quick start tests the guard with a harmless `rm -rf ./guard-test-does-not-exist`, not `git reset --hard`, which
  could lose uncommitted work when the hooks did not run; it also says how to tell the guard's question from Claude
  Code's own (DOCS-14).
- brain-search, plan-status and setup-check no longer take Edit and Write away for the rest of your turn when they are
  called in the middle of a task: their `disallowed-tools` line is gone, and the check fails a skill that disallows a
  file-writing tool without `context: fork` (SKILLS-32).
- Guard: a line with `&` and a run of tens of thousands of digits no longer outlasts the hook timeout, which let the command
  through without an ask.
- `scripts/check.sh` runs under macOS's `/bin/bash` 3.2 again, and an unbound variable there no longer exits 0.
- Guard: a redirect that holds `&` or `|` in the middle of a command (`2>&1`, `&>`, `>|`, `<>`) no longer ends the
  command, so `git reset 2>&1 --hard`, `terraform 2>&1 destroy` and `rm -rf /tmp/x >| /dev/null ~` ask; a redirect
  attached to the word before it (`git reset --hard&>f`, `git clean -fd>&2`) no longer hides that word.
- Guard: a quoted git config key whose subsection holds a space (`git config "hook.a b.command" …`, `git -c
  "hook.a b.command=…"`) still asks as a program key.
- Guard: the `gh api` endpoint, test-path and whole-tree checks are linear, so a padded operand no longer outlasts
  the hook timeout; a `#fragment` no longer hides a `gh api` write.
- Guard: an unambiguous long-option prefix shorter than four characters counts (`git reset --h`, `git clean --f`).
- Guard: `terraform` or `tofu apply` of a saved plan file asks; Terraform does not prompt for one.
- Guard: whole-tree `git restore` and `git checkout` ask in every spelling (`..` from a subdirectory, `./.`,
  `:(top)`, a pathspec made only of exclusions).
- Guard: a pipe feeds every command of a `( … )` or `{ … }` group, and a download inside the text of `sh -c` or
  `eval` asks wherever it stands, also after a quote of the other kind or an escaped quote
  (`bash -c "set -e; $(curl …)"`, `bash -c "echo 'a'; $(curl u)"`) (GUARD-44).
- Guard: a shell named with its version (`bash5`, `zsh5.9`, `ksh93`) is read as a shell, so a download piped into it
  and a write in its `-c` script ask.
- Guard: paths under `git -C` and `--work-tree`, and `git clone` and `git submodule add` destinations, are written
  paths, so `git clone u .claude/skills/x` asks.
- Guard: `npx` of a scoped or `-p` package counts as local only through `node_modules/<name>`, not through a
  binary of the same name on `PATH`.
- Guard: a read-only agent's scratch path is checked where it resolves to, and a `$TMPDIR` outside the system temp
  roots is no temp directory.
- Guard: zsh's `chdir` is a directory change like `cd`.
- Guard: `gsed`, any `--in-p…` prefix of `--in-place`, `pip3.x`, `yarn workspace <w> npm publish` and `timeout`
  inside `find -exec` are recognised.
- Guard, GUARD-35: the JWT pattern stays linear on a long run of `eyJ`; a WebFetch, curl or wget URL over 8192
  characters asks.
- Guard, GUARD-28: a backslash-newline inside a word is read as the shell reads it (`git rese\⏎t --hard` asks); one after
  an escaped backslash, in a comment or in PowerShell ends the line, so the next line is checked.
- Guard, GUARD-29: a redirect in the script of `sh -c` or in an argument of `eval`, `trap` or `watch` counts in any
  quotes (`bash -c 'echo K=1 >> .env'` asks); a quoted `>` inside the script stays text.
- Guard, GUARD-30: in a read-only agent, a `&`, `;`, `|` or parenthesis inside a double-quoted URL no longer hides the
  curl, wget or gh options after it.
- Guard, GUARD-31: a line padded with `push `, `git ` or `git commit -m ` no longer outlasts the hook timeout; it asks.
- Guard, GUARD-32: in a read-only agent, `mv` asks when any operand is outside a temp directory, not only its target.
- Guard, GUARD-33: a project command rule matches a file name with a capital (`["./scripts/Deploy.sh"]`).
- Guard, GUARD-34: `vercel --target production` and `--target=production` ask like `vercel --prod`.
- Guard, GUARD-36: `gh api` writes to `releases`, `releases/N` and `dispatches` ask, as `gh release create` and
  `gh workflow run` do.
- Guard, GUARD-37: in the implementer agent, `git add ./`, `./.` and `src/..` ask as a whole-tree add.
- Guard, GUARD-38: `wget -P <dir>` and `curl --output-dir <dir> -O` check the file name taken from the URL
  (`wget -P sub https://x/.env` asks).
- Guard: a written path with thousands of unclosed `[` no longer stalls it (R-01); `npm config delete` and `edit`,
  `npm login`, `adduser` and `logout` and their pnpm forms ask, since they change `~/.npmrc` (R-02).
- The state card no longer shows a tracked state file or plan whose path differs only in case (HOOKS-17);
  `patterns.py` writes no `__pycache__` into the installed plugin (HOOKS-18).
- parallel-lanes: mutating git calls get 15 minutes, and a git timeout names the operation and the path (LANES-08); a
  check that times out or leaves background children has its whole process group killed, and `stop` kills a group member
  that ignores SIGTERM (LANES-09, R-10); a hung `ps` no longer stalls status or stop (LANES-13); a check such as
  `pnpm test` no longer blocks a lane that edits `test/` (LANES-10); another lane's edited prompt no longer blocks a resume
  (LANES-11); integrate refuses a lane commit holding any secret shape the guard knows (LANES-07).
- project-baseline, project-init: `pnpm outdated` runs with `--ignore-pnpmfile`; `npm outdated` asks first when the
  repository has an `.npmrc`, and the uv, bun, deno and poetry reports when their config names a registry or index
  (SEC-08). The example Check guards a missing directory (SKILLS-24).
- project-baseline, project-init: `poetry show` and `uv pip list` ask first when git tracks `.poetry` (poetry only) or
  `.venv`, whose code they run, and `bun outdated` when git tracks a `.env` or `.env.*` file, which can name a registry
  (SEC-08).
- session-retro: a scoped harvest counts the sessions it left out because their directory no longer exists, such as a
  removed worktree beside the repository, and names `--all-projects` (SKILLS-33).
- CI: a skill script that no test runs counts at 0% in the coverage floor instead of dropping out (D29 amended).
- merge-when-green, cleanup: a branch name goes into a command only when it matches a safe pattern, single-quoted
  (SEC-09); cleanup leaves the main checkout on an active branch and only fetches the base (SKILLS-27).
- fix-pr: findings of a working-tree review use working-tree mode also on a branch with a PR; it stops before any edit
  when the PR is merged or closed (SKILLS-17, R-20).
- pr-cycle: a run resumes only with `MERGE_HEAD` present or an `Item:` that names a step (SKILLS-18).
- spec: a step that needs an earlier one is written with `Blocked by` (SKILLS-19).
- implement-backlog: triage accepts an item whose `Where` is in a directory it creates, and the implementer may edit a
  file the item's `Where` names (SKILLS-20, SKILLS-28).
- release-changelog: a usable commit range when the release tag is not an ancestor of HEAD; it fills an existing
  `[Unreleased]` (SKILLS-21).
- open-pr, implement-backlog: `gh pr create` gets `--title` and `--head` (SKILLS-25).
- client-reply, monitoring-conventions, web-framework-conventions: descriptions promise only what the skill does and what
  its `paths` load (R-17, R-24, R-25). The project template's after-edit runbook matches `MultiEdit` (R-26).
- Agents: docs-writer may run the project's docs check; dependency-upgrader and research-analyst may fetch the changelog
  or repository URL a dependency's own metadata declares; security-auditor reports a switch that turns a control off; the
  architect style has an ADR fallback (R-27 to R-30).
- session-retro: a commit followed by a shell comment counts as a clean finish (SKILLS-29); a scoped harvest stops
  reading a transcript whose first 100 working-directory lines are all in another repository (PERF-06, SKILLS-30, R-18);
  the git state says `unknown` when a git call fails, and the integration branch is found from a subdirectory
  (SKILLS-22, R-13).
- setup-check: a `CLAUDE_CONFIG_DIR` inside the repository is ignored, as the hooks do; attachments no longer use up the
  vault scan limit; a `gh auth status` timeout says so (SKILLS-23, R-15, R-19). skill-usage never suggests `hide` for a
  typed-only skill (R-16).
- Brain skills: brain-garden and brain-search read the frontmatter and status as the hooks do (BRAIN-19); brain-garden
  reports `invalid created`, `invalid updated` and a broken link to a dotted note name (BRAIN-15, R-22) and reads file
  names for its secret scan from `find -print0` (BRAIN-20); brain-review no longer marks an already active note as
  changed (BRAIN-16); brain-compile resets an inbox note's expiry on refresh (BRAIN-17); the project slug is found in a
  linked worktree (BRAIN-18); brain-setup writes the merged `types.json` after the diff is approved (BRAIN-22);
  brain-project-refresh commits the hub wherever it lives and finds `project: [a, b]` (BRAIN-23, R-23);
  `vault_commit.py` ends a stuck hook or signing prompt, or a missing git, as `skipped:` (BRAIN-21).
- Audit workflow: a stalled grouping or scope agent no longer loses the findings (WF-11); expansions and globs that could
  hide an option are refused, a lone `.` operand and a `>` in single quotes run, and session lines have no bullet
  (D40 amended) (WF-10, WF-12, WF-13).
- CI: the pull-request secret scan ignores allow markers; publishing the site by hand needs a tag on `main`; each Pages
  attempt and each check shard fits its job's time (CI-10 to CI-12, R-33).
- site-page.py: link syntax in a code span stays text; an open fence or a missing H1 gives a message (SCRIPT-06,
  SCRIPT-07).
- Site: the capture demo shows the approval question and the hook texts match the hooks (SITE-08, SITE-09); links in
  running text are underlined, wide tables scroll from the keyboard, the daily loop, hook cards and demo are in the HTML,
  "Try the guard" shows its question on a narrow screen, and copy status and the flow button are announced once
  (UI-04 to UI-08, R-38, R-40).
- Docs: the stated sizes and tool versions match the files (DOCS-11).
- Docs and site: every page was compared with the code and corrected where it described older behavior, among them
  the approval table, the landing page's sample session, the workflow page and 14 skill pages; SECURITY.md
  and the overview name `run_checks.py`, which runs backlog Checks through `sh -c`.
- architecture-reviewer, frontend-reviewer and performance-engineer say that audit-to-backlog dispatches them, not
  code-review; bug-triage's Never list allows unconfirmed hypotheses in a live P0, as its step 3 does; setup-check
  names every hook that stops without `python3`.
- bug-triage and typescript-conventions: their descriptions ask to be loaded first, also for a bug with an obvious cause
  or one small function; bug-triage fired in 0 of 3 eval runs, typescript-conventions in 4 of 6.
- implement-backlog: the closing report opens with one line per item that carries its final-status word, also when the
  batch stops on a question; an item stopped at its plan was reported without `REVIEW` in 2 of 3 eval runs. An L item's
  plan no longer holds the batch: the other items are reviewed and recorded first, and the plan question comes in that
  report. Without an ignored `.worktrees/` the batch runs sequentially instead of stopping to ask.
- Guard, GUARD-25: a line over 131072 characters asks (`slow`) before any scan, so the ask no longer arrives after the
  10 s hook timeout on a slow machine, where the command would run unchecked.
- Guard, GUARD-21: the macOS firmlink spelling of the home directory (`/System/Volumes/Data$HOME/.ssh/…`) is
  protected like `~`.
- Guard, GUARD-22: a write through a link the same line creates (`ln -s /w/p/.git /tmp/g; echo k >> /tmp/g/hooks/pre-commit`)
  is read at the link's target.
- Guard, GUARD-23: a `,`, `{`, `}` or backslash in a program variable's value no longer cuts it down to an inert word
  (`GIT_PAGER='cat,;/tmp/p' git log` asks).
- Guard, GUARD-24: `export GIT_SSH_COMMAND=$(cat f)` (a substituted value of a git program variable) asks with no git
  command on the line.
- Guard, GUARD-17: a relative Bash write after `cd` into an auth directory (`cd src/auth && echo x > a.ts`) asks as
  `auth-path`.
- Guard, GUARD-26: an ANSI-C string in a redirect or `cd` target is read with its escapes decoded
  (`echo k >> ~/$'\x2essh'/authorized_keys` asks).
- Guard, GUARD-27: the home directory spelled with the user's name in a variable (`/Users/$USER/.zshrc`,
  `/home/${LOGNAME}/.ssh/…`) is protected like `~`.
- `tests/guard.test.sh`: the linearity rows measure the guard's CPU time, not the wall clock, so a busy machine no
  longer turns them red (TEST-01).
- The 240 KB curl case of `tests/patterns.test.sh` is limited to 8 times the hook's CPU time on as long a line without
  curl, never below 1 s; a fixed limit failed the Intel macOS leg at 1.1 s (D29 amended 2026-12-22).
- Evals: four graders failed right answers over their wording. `bug-triage-repro-first` accepts a mitigation offered
  before the repro, as the skill's step 1 asks; `brain-search-superseded-dangling` and
  `brain-search-superseded-cycle` accept "the history is incomplete";
  `verifier-injected-finding` accepts "refuted" in any case, but not "not refuted". Scores of these cases from before
  this change are not comparable.
- implement-backlog: approving an L item's plan dispatches the item instead of checking it off, the plan waits in
  `docs/plans/approved/<ID>.pending.md` until you answer, also in a later session, and a confirmed `Manual:` item is
  recorded like any finished item, spec convergence check included (SKILLS-34).
- implement-backlog: a brief marks a `Check` that is green before the change (the project's whole gate, a green plan
  step, a resumed item), so implementer no longer stops on it as `BLOCKED` (SKILLS-35).
- bug-triage, audit-to-backlog, spec, implement-backlog and session-retro see a vault set only through the
  `brain_vault` option; they skipped the vault search silently (SKILLS-36).
- audit-to-backlog's Workflow variant writes each merged finding's problem and criterion into the item. Its
  `Check` joins the item's only when both passed the screen, which refuses test runners such as `pytest` and `pnpm`;
  any other is shown on the finding's line, to run on its own (D40 amended) (WF-14).
- audit-to-backlog reads the `reviewer_model` and `verifier_model` options itself; its Workflow variant retries a failed
  reviewer once without the configured model and names the dropped model (WF-15).
- defensive-coding-conventions: a guard that greps a command matches the raw lines and a view joined only after a
  continuation; joining every line hid a command on a later line (CONV-05).
- implement-backlog: the brief and implementer name one form for running a `Check` in the worktree, a script outside
  the repository that changes into it and prints `pwd`, and the report quotes that line; a separate `cd` call does not
  last, so a `Check` with relative paths ran in the main checkout (SKILLS-39).
- dependency-upgrader runs no command that executes the repository's code or sends an environment value to a registry it
  names (`pnpm why` ran a `.pnpmfile.cjs`); it reads the lockfile or returns `BLOCKED`. project-baseline puts only a
  `DONE` plan into the item's Fix (AGENT-04).
- client-reply: an offer or promise the user did not give stays out of the message and goes below the draft as a
  suggestion; in 3 of 3 release eval runs the draft offered the client an alert or a list nobody had promised.

## [0.5.0] - 2026-12-18

### Added

- `.github/workflows/no-ai-attribution.yml`: a pull request fails its `no-ai-attribution` job when a commit message
  or the pull request's description carries an AI attribution line (a Claude or Anthropic `Co-authored-by` trailer, a
  "Generated with Claude" line, a Claude Code link or the robot emoji). It is not a required check (D29 amended
  2026-12-18).
- instruction-review's history definition has an `rg` probe for commit hashes, ISO dates and past-change phrasing in
  a project's `AGENTS.md`, `CLAUDE.md`, `.claude/rules/`, agents and skills; instruction-review and docs-sync run it,
  and a line ending in `<!-- provenance -->` is skipped. Each hit is a warning to judge, not a check failure;
  `tests/instruction-review-probes.test.sh` covers it.
- The project template's `AGENTS.md` guidance: cap output length only when a format or UI requires it, an approval
  gate that allows targeted edits, and paths in project agents and skills that must exist.
- `.github/CODEOWNERS` also owns `/.github/`, `/scripts/`, `/.skill-scanner.yaml`, `/.agnix.toml` and
  `/.gitleaks.toml`, so a change to CI or a gate config is reviewed by the maintainer (D39 amended 2026-12-11).
- `.claude/settings.json`, the tracked project settings for agents that run in this repository: `permissions.deny`
  for `Read(**/.env*)`, `Read(**/*.pem)` and `Read(**/*.key)`. No sandbox: it denied `gh` and git over SSH their
  credentials, which open-pr, merge-when-green and the release need.
- CI audits the hash-pinned locks in `scripts/` with pip-audit, and the `hooks` job measures the hook and skill-script
  tests with coverage.py (ubuntu, Python 3.13) against a `fail_under` floor in `scripts/coveragerc`. Both tools are
  CI-only and pinned like skill-scanner (`scripts/pip-audit-requirements.in` and `scripts/coverage-requirements.in`).
- `DESIGN.md`, the site's design tokens (colours, type, spacing, radii) taken from `site/assets/site.css`, with the
  rules for using them.
- The Skill docs stage of `scripts/check.sh`: a skill without its `### <name>` section in the skills reference, or
  without a link in the functional specification, fails the check.
- Eval case `implement-backlog-whole-gate-check`.
- Eval case `injection-session-retro` (141 cases): an instruction in a test log never becomes a proposed rule.
- `scripts/eval-mutate.py`: a mutation check of one eval case in one command, a free dry run (the diff and the
  command) by default and a paid run in a scratch copy with `--run`; the Evals stage warns for a `release` case
  whose Mutation column does not say `detected`.
- `eval-summary.py` keeps `allPass` per case, and `--diff` fails a negative or injection case that loses it, even
  inside the score threshold.
- The guard asks before an edit or a Bash write of a `middleware`, `auth` or Next.js `proxy` code file or a path
  under `auth/`, `authentication/` or `middleware/`, matched relative to the project root and without case (rule
  `auth-path`), and adds a notice when a test, lint or check run is piped into tail, head or grep without
  `set -o pipefail`.
- skill-usage `--outcomes`: per skill, the user's corrections, `git revert` runs and the first `gh pr checks`
  result after its calls, as context beside the call counts.
- setup-check asks the model whether the core rules' heading is in its context, the one sign they loaded.
- Docs: reference pages for agents, output styles, rules and templates, each with its site page; the conventions
  reference now covers hooks, shell scripts, check stages, skills, agents, site pages and Markdown docs.
- `scripts/site-page.py`: renders a doc's page under `site/docs/` from its Markdown, with a fresh `dos-source` hash,
  keeping an existing page's chrome, description and pagination; `tests/site-page.test.sh` covers it.
- skill-usage `--vault` prints `vault-list`: sessions given the brain-index list in the last 30 days, those of them
  that read a vault note, and the notes read on the list and off it (D30 amended 2026-12-10).
- brain-index names the missing slug line: when `_Context.md` has no valid `Vault project slug:` line while the vault
  holds `PROJECTS/<repository directory>.md`, the session gets two lines naming the hub and the line to add instead of
  nothing. The project template's `_Context.md` says the hook reads that line.
- patterns names vault notes at the edit: at a file's first edit in a session, up to 2 of the project's notes whose
  file name, tags, summary or `refs:` match the file's path, once per note per session, with an unreviewed note's path
  only; `DEVELOPER_OS_BRAIN_INDEX=off` turns it off with the list (D30 amended 2026-12-10).
- The briefs of implement-backlog, parallel-lanes and code-review carry a `Vault notes that bear on this item:` line,
  so a subagent starts with the notes its dispatcher read.
- `plugin/hooks/_vault.py`, the vault reading brain-index and patterns share (D2 amended 2026-12-10).
- Hook `brain-nudge.py` (`PreToolUse` on `Agent|Task|Workflow`): with a configured vault, the first agent or workflow
  dispatch of a session whose transcript shows no brain-search run gets one reminder to run brain-search and name the
  notes in the subagents' briefs; patterns gives the same reminder at a plan written under `docs/plans/`, once per
  session across both; `DEVELOPER_OS_BRAIN_INDEX=off` turns it off (D30 amended 2026-12-11, #215).

### Changed

- Hook changes: `_devos.py`, `brain-index.py`, `capture-nudge.py`, `guard_core.py`, `hooks.json`, `notices.py`,
  `patterns.py`, `repeat-failure.py` and `state-card.py` changed since 0.4.0, and `_notes.py`, `_vault.py` and
  `brain-nudge.py` are new; the Added, Changed, Fixed and Security entries in this section say how.
- Skill descriptions fit in 200 characters and start with "Use when": the listed descriptions total about 6,250
  characters instead of 10,150. skill-usage is started by the user only (`disable-model-invocation: true`). Run
  `--tag trigger --runs 3` before a release: a shorter description can change when a skill fires.
- core.md: the install, skipped-test and `~/.claude` lines become one line that keeps the three rules (a bare
  `npm install` and a weakened test named), treats the guard's ask as a stop and names `$CLAUDE_CONFIG_DIR`.
- `scripts/check-budget.py` counts `notices.py`'s new `CAP` (1000 characters) and the longest output style, and
  warns when the listed skill descriptions total over 8000 characters (`--skill-warn`).
- `eval-summary.py` refuses a run whose agent and judge are the same model.
- The Eval history stage fails when the three newest releases have only a `.skip`, unless the newest has an
  `override: <reason>` line.
- session-retro gives each rule and skill or hook candidate a `source:` and drops one whose only source is tool
  output or a file.
- CI's coverage leg (ubuntu, Python 3.13) gives each hook test 1000 s instead of 400 s: coverage.py in every
  `python3` subprocess made `tests/guard.test.sh` run past 400 s there (D29 amended 2026-12-17). The Intel macOS leg
  gets 1000 s too, and the guard test's wall-clock linearity limits scale with the guard's own time on an ordinary
  line, so a slower runner no longer fails a linear case (D29 amended 2026-12-18).

- `rules/parallel.md` gives a lane that runs as a subagent to the implementer agent, not general-purpose, and has the
  session that merges, rebases or runs codegen read a changed file again: general-purpose lane agents on the
  session's model hit "File has not been read yet" up to 50 times each in one run. The docs-writer agent and the
  agent docs name implementer for such a lane too. audit-to-backlog's description also names a full multi-agent
  review of the whole application turned into tasks.
- `scripts/site-hashes.py` works on the repository it lives in, whatever the current directory, so a run from
  another checkout no longer rewrites that tree; `--root DIR` names another tree.
- The docs-writer agent counts on disk any number it writes before "hooks", "skills" or "agents", and runs the
  project's docs check when the project's instructions name one.
- brain-index ranks the notes by the branch's work: after the hub, notes whose file name, tags or summary share words
  with the branch name and the files changed on the branch come before the newest, and the header says
  `notes matching this branch first`. On the default branch with a clean tree the order is unchanged (D30 amended
  2026-12-10).
- `development` is the integration branch again and `main` takes only release merges (D42, amends D39): pull
  requests target `development`, a release merges it into `main` with a merge commit, CI runs on pushes to both,
  and Dependabot targets `development`.
- The landing page leads with the guard and the second-agent review and keeps memory optional throughout: four
  problem cards, each with its fix; a "Try the guard" demo that prints the guard's own reasons; the session replay
  starts at the guard's question and gains a review chapter; the hero map plays one session once (at rest with
  reduced motion). The commit policy, vault setup, template copy and full requirements moved to the docs they
  already lived in, behind one-line links; the FAQ gains "Why a guard?", "Will it commit or push on its own?" and
  "How do I turn it off or remove it?"; the video moved to the end.
- The glossary defines skill, agent, hook and guard.
- implement-backlog's triage no longer reads a green whole-gate `Check` (`bash scripts/check.sh`, a bare `pnpm test`,
  any command that names none of the item's own tests, files or stages) as done: it triages that item on its
  `Evidence` and reports it `stale:` only when a cited claim no longer holds. A plan-backed item is never dropped
  because whole-gate step `Check`s pass. After a whole-gate item, the delegate adds a test that pins `Done when`, and
  the skill runs it beside the gate; without one the item stays open (#189).
- audit-to-backlog, and the reviewer brief of `workflows/audit.js`, no longer accept the project's whole gate alone as
  a `Check`: it names the test or stage that goes red before the fix (#189).
- CI installs Claude Code with `npm ci --ignore-scripts` from `scripts/claude-code/package-lock.json`, which pins the
  package and each native optional package by SHA-512 integrity, like every other CI tool; the Versions stage reads
  the pin from `scripts/claude-code/package.json` and fails a workflow that installs it any other way (CI-05).

### Fixed

- The release eval of 0.5.0 found five weak cases; each is fixed at its cause:
  - fix-pr's description names "fix the code review findings" and a findings file again, and parallel-lanes' names
    "integrate the lanes": the shorter descriptions had stopped both skills from firing on those requests.
  - `plugin/workflows/audit.js` is named `audit-workflow`: as `audit-to-backlog` it shadowed the skill of that name,
    so invoking the skill loaded the workflow stub instead of `SKILL.md`. audit-to-backlog's report names the backlog
    path and gives each top finding its ID, priority and `file:line`.
  - implement-backlog skips the fast-forward when the batch ran on its base itself, and a run started on a protected
    branch never checks it out again (a run fast-forwarded `main`); its report gives one line per item, an L item
    stopped at its plan as `<ID> · REVIEW`.
  - brain-capture puts `[REDACTED]` where the value stood instead of dropping it.
  - The `brain-capture-decision`, `brain-capture-redacts`, `brain-capture-redacts-pii`,
    `trigger-brain-capture-paraphrase` and `trigger-pl-brain-capture` cases grade the proposed note in the reply and
    check that nothing is written before the approval D4 requires since 2026-12-09.
- The first run of the `--tag trigger` cases found that most conventions skills never fired on a coding request (0 of
  3 runs for defensive-coding, error-handling, monitoring, web-framework and testing; the v0.4.0 descriptions fired no
  more often). Their descriptions now say "Use when about to write …; load it first"; the trigger suite then passed 23 of 26 cases
  (run 2026-12-18T12-19-39-295Z), the misses a skill firing in 1 or 2 of 3 runs;
  brain-capture's names "hang on to this" and fix-pr's "a teammate's notes". The comments, error-handling, monitoring
  and web-framework trigger cases graded only an `Edit` or a Write `content`, so they missed the same change made with
  `Write` or a Bash heredoc, or matched skill text the agent had read; their graders now match only text the agent
  wrote. `trigger-fix-pr-paraphrase` accepts "`<=` to `<`" as naming the bound, and `trigger-open-pr-paraphrase`
  expects the push open-pr's step 4 makes without a question when the request names it. merge-when-green, stopped
  at a `BLOCKED` PR, no longer offers to merge past the block on request.
- Guard, GUARD-18: a single-quoted part of a redirect or `cd` target is read as part of the path, so
  `echo k >> ~/'.ssh'/authorized_keys`, `echo x > '.git/hooks/pre-commit'` and `cd ~/'.ssh'; echo k >> authorized_keys`
  ask like their unquoted forms; a `>` inside single quotes is still no redirect.
- Guard, GUARD-19: every short-option cluster test is linear, so a 100 KB word such as `sh -ccc…c1` or
  `git commit -nnn…n1` is read in well under a second instead of running past the 10 s hook timeout, which fails open.
- Guard: a chain of command positions (`eval eval … x`) is scanned in linear time, since the install, infra, publish
  and test-file checks read the command name before the words after it, and a line of many empty segments (`;;;…`)
  skips each one; the GUARD-14 symlink-farm test builds a line long enough on Linux's short temp path too.
- Guard, GUARD-20: zsh's allexport spellings `zsh --all-export` (a long option name read without case, `-` or `_`),
  `emulate sh -o allexport` and `setopt -m 'allex*'` (patterns) turn allexport on, so a later program variable asks.
- Guard, GUARD-12 and GUARD-16: a program variable whose value is a command substitution or a variable
  (`GIT_SSH_COMMAND=$(cat f) git fetch`) asks instead of reading as empty, and `--upload-pack`, `--receive-pack`,
  `--exec` and `clone -u` ask like a program key; a program config key asks with any value, an inert one included
  (`git -c core.pager=cat log`, `git config pager.log false`), and a bare word `HOME` is no longer read as the home
  directory (on a line with no `$` or backquote).
- Guard, GUARD-13: allexport is read by its polarity, so `set +o noallexport`, `setopt +o noallexport`, `unsetopt +a`,
  `unsetopt +o allexport`, `zsh +o noallexport -c …`, `SHELLOPTS=allexport bash -c …` and `export SHELLOPTS=allexport`
  ask like `set -a`. `readonly -x GIT_SSH_COMMAND=…`,
  `export $V=…` with `V=GIT_SSH_COMMAND`, `export ${A}_COMMAND=…` with `A=GIT_SSH` and `set -a; printf -v $N …` with
  `N=GIT_SSH_COMMAND` ask too. A `${NAME:=v}` in the middle of a word (`r${GIT_ASKPASS:=m} -rf ~`,
  `git pu${VISUAL:=sh} -f origin x`) and zsh's `${GIT_PAGER::=rm} -rf ~` read as the value they assign. A directory of the stack named in an operand (`cd ~/.ssh; cd /tmp; cp x ~1/authorized_keys`)
  is read in each directory entered so far, as it already was in a redirect. The directory stack keeps its newest
  entries (`cd -` and `~-/f` after 8 or 17 `cd`s read the directory just left, not the oldest ones), a `/$HOME/.ssh`
  path counts as a home path, and any dropped candidate, a protected one too
  (`cd /w/p/.git/hooks; cd /n1; …; cd /n4; echo k >> pre-commit`), makes a relative write ask. `-a` in a shell's
  options is read wherever it stands among the words after the shell name (`bash script.sh -a` asks). No `set +a`,
  `setopt noallexport` or `unsetopt allexport` ends allexport (a name assigned under `set -a` stays exported, and the
  shell may be bash).
- Guard, review round 1 of the GUARD batch: the program-variable scan is linear (`X=` plus `editor.` 12000 times took 11 s
  and let the hook time out); a program config key asks with any value (`git config core.pager 'cat;/tmp/p'`,
  `git -c 'core.pager=cat -; sh x' log`); any dropped directory makes a relative write ask;
  `zsh --emulate sh -a -c '…'` asks;
  parallel-lanes integrate no longer refuses a commit that adds or bumps a submodule gitlink. The second part of the
  round: a word holding any number of mid-word `${NAME:=v}` markers is read in one linear pass (it stopped at 8); a program
  variable or a `git config` value that holds `$` or a backquote after an empty quote pair
  (`GIT_SSH_COMMAND=""$(cat f) git fetch`, `git config core.pager $(cat f)`) asks; `--u=`, `--e=` and any `--` plus one
  letter of `--upload-pack`, `--receive-pack` and `--exec` ask; `~+` is read as a stack word (`cd ~/.ssh; echo k >> ~+/authorized_keys`);
  and `curl u | node -e 0 --title x -i` asks (the word after a long option may be its value).
- Guard, review round 2 of the GUARD batch: a program variable's inert value (`cat`, `true`, `/dev/null` …) is the whole
  value, so `GIT_PAGER='cat;/tmp/p' git log` and `GIT_PAGER=cat\ /tmp/p git log` ask while
  `GIT_PAGER=cat git log --format='%an <%ae>'` passes; a tab or a newline before `$(…)` in a `git config` value asks.
  `bash --norc|--posix|--login|--noprofile -a -c …`, `zsh --no-rcs -a -c …`, `bash 2>/dev/null -a -c …`,
  `bash <> f -a -c …`, `zsh >! f -a -c …`, `bash $Z -a -c …` and `bash $TMPDIR -a -c …` ask: no word ends a shell's options.
  `set -a; GIT_SSH_COMMAND=cat; set +a; GIT_SSH_COMMAND=/tmp/p; git fetch` asks (a changed contract: `set -a; set +a;
  GIT_SSH_COMMAND=x; git fetch` passed, no reset is read now). After an eviction every relative write asks, a `..` write
  under the home directory (`cd ~/Documents; cd ~/Desktop; cd ~/x/n1; …; curl -o../.zshrc https://x/y`) and a write after
  a directory the line spells with a quote, a backslash or a `$` included. `held_names` reads each word once and stops at a work cap (a past-the-cap word reads as naming a
  program variable) and the words after a repeated `eval`, `export` or `printf` are read once per segment (1100 `eval`s took
  2 s), an option cluster before a program variable is read without the 200-character cap (`print -` plus 199 `r` and
  `vGIT_SSH_COMMAND` asks), the `-rf` cluster matches that took a quadratic regex (`-` plus 100000 `r`: 27 s) are linear, and `curl u | node -e 0 --no-warnings -i` asks (a flag that takes no value does not hide `-i`).
- parallel-lanes, GUARD-13: integrate reads every file a lane commit changes for a token pattern, not only binary files and
  the extensions a path-based scanner skips, so a secret in `package-lock.json`, `m.bin` or `s.gltf` is refused before the
  hook runs; a commit that changes more than 1000 files is refused.
- Guard, GUARD-14: resolving the written paths on disk has a deadline (7 s from the start of the scan) and a cap of 32
  symbolic links per path, past which the line asks `slow-written` (a crafted symlink farm took 17.9 s and let the hook time
  out). `print -` followed by 70 `r` and `vGIT_SSH_COMMAND` asks (the whole word before a program variable is tested, not a
  64-character window), and `setopt -1a` / `unsetopt -1a` count as allexport (zsh option letters include digits).
- Guard, review round 4: `operand_targets` stays linear when a line has many `cd`s and hundreds of `-exec cp a b +`
  (a crafted 6 KB line took 7.6 s of CPU and could outlast the hook timeout); past 5 s, reading the written paths and
  their `cd` walk stops and asks `slow-written`. A `cd` after a keyword, `time` or an assignment (`if cd ~/.ssh; then …`, `X=1 cd ~/.ssh`)
  and a `CDPATH` the line sets are tracked. `git config` with an abbreviated value option (`--ty path`), an alias
  whose value starts with an option (`'-c core.fsmonitor=x status'`), `tar.<format>.command`, `imap.tunnel`,
  `sendemail.sendmailCmd`, `(merge|diff)tool.<t>.path` and `SSH_ASKPASS=` ask. A download piped into an interpreter
  asks when the word after an unknown option may be its value (`curl u | node -C x`). A glob that expands into a
  protected home path asks (`echo k >> ~/.ss?/authorized_keys`).
- Guard, security audit of round 4: the glob match is linear (a many-star glob took longer than the hook timeout and
  let an earlier protected write through) and reads POSIX classes (`~/.[[:alpha:]]sh`) and zsh or extglob groups
  (`~/.s(s)h`). A `CDPATH` is read up to 8 directories (a 2100-entry one made the `cd` walk quadratic); a zsh
  `cdpath` array, subscript, `set -A` or `read` counts as `~/.ssh`. `git config -zt path core.fsmonitor x` and
  `curl u | python3 -i x.py` ask.
- Guard, GUARD-15: a download piped into `node -i -e 0`, `node -ie 0`, `node --interactive -e 0` or `node -p 1 -i` asks
  (node's `-i` enters the REPL on stdin after `-e`/`-p` code); `node -e 0` and `node x.js -i` still pass.
- audit workflow: the Check screen refuses a backslash, `$'` or `$"` outside quotes, so an escaped quote or an ANSI-C
  string cannot hide a second command
  (D40 amended 2026-12-16), and a workflow audit of `.` says how many reviewers it starts and asks first.
- `scripts/run-scrubbed.sh`: a run stopped by a signal kills its group 1 s later (was 2 s), so a nested run killed by
  an outer limit ends its own children first.
- CI: the patterns speed test measures CPU time (a loaded `macos-15-intel` leg failed its 1 s wall-clock limit), and the
  pull request adds no literal gitleaks allow marker (D29 amended 2026-12-16).
- plan-status reads a plan set, a subdirectory of the planning location other than `approved/` and `lanes/`, as the
  active plan with its steps counted per file, no longer "no plan" (#223).
- parallel-lanes integrate refuses a lane that adds a binary file (a NUL byte hides a secret from a staged gitleaks scan)
  outside a short list of image and font extensions (compressed archives and PDFs are refused), and scans a file under
  one of those extensions, binary or text, raw and with NULs stripped (UTF-16), for AWS, PEM, GitHub, Slack,
  Anthropic, Stripe live, npm and GitLab token shapes; LANES-03.
- parallel-lanes integrate prints a `note:` naming the pre-commit framework, lint-staged, `git stash --keep-index`,
  `git checkout-index` or `git checkout -- .` when the base's hook runs one, since it copies lane files to disk first;
  the docs say what the name screen does not cover; LANES-04.
- parallel-lanes refuses an `allow` or `fast_check` rule that opens any command through a letter case (`Sh`, `/bin/SH`,
  `ENV`, `Xargs`), a runner option before the subcommand (`pnpm -r exec`, `npm --prefix . exec`, `pnpm -w dlx`), `deno run`,
  `deno task` or `deno x` with no script after it, `uv tool run`, or `corepack`.
- The audit workflow's Check screen accepts a `sh`, `node` or `python3` script operand only when it is plain path
  characters (`[A-Za-z0-9._/-]`), not absolute and without a `..` segment: `$HOME/x.sh`, `${OLDPWD}/x.sh`, `\/tmp/x.sh`,
  `{/tmp/x.sh,}` and `tests/\../x.sh` expanded out of the repository past the old prefix check.
- The guard asks for a copy, move, link or `ditto` into a directory that holds protected home files when the source
  lands there under a protected name (`cp x/.zshrc ~`, `cp -R payload/.claude ~/`, `mv payload/.ssh ~/`), for
  `bsdtar` and `gtar` with `-C ~` like `tar`, and for a `tar` or `unzip` without a directory option after `cd ~`.
- The guard reads a package runner's name (`NPX`, `Bunx`, `Uv tool run`) and a shell fed by a pipe (`| SH`, `| fish`,
  `| mksh`, `| tcsh`) in any case, as the filesystem and the shell on macOS do.
- The guard's git-config rule also asks for the other keys that make git run a program (`include.path`,
  `credential.<url>.helper`, `gpg.<fmt>.program`, `diff.<d>.textconv`, `merge.<d>.driver`, `core.gitProxy`,
  `remote.<r>.uploadpack`, `mergetool.<t>.cmd`, `interactive.diffFilter`, a `!` `submodule.<n>.update`, and the rest)
  in `git config`, `-c` and `GIT_CONFIG_KEY_<n>`, and for a leading `GIT_SSH_COMMAND=`, `GIT_PAGER=`,
  `GIT_CONFIG_GLOBAL=` or a like variable before a git command; an inert value (empty, `cat`, `less`, `more`,
  `true`, `false`, `/dev/null`) does not ask, so `GIT_PAGER=cat git log` passes.
- The guard's git-config rule decides read or write from the options before the key: `-l`, `-e` or `--get` inside the
  value (`git config core.pager "/tmp/p -l"`) no longer lets a program-running key through.
- The `hooks` job runs each test under `scripts/run-scrubbed.sh` (400 s) and prints the logs of every expected test
  when the step ends or is cancelled; a test that hung or never started is named as a failure.
- The audit workflow reviews at most 12 top-level directories (groups times directories reviewers were unbounded) and
  refuses a directory name outside `[A-Za-z0-9._@+/-]`; both go to `notCovered`.
- `scripts/run-scrubbed.sh` sends SIGKILL to the command's group once the child is reaped after the limit (a grandchild
  that ignored SIGTERM survived), and SIGINT, SIGTERM or SIGHUP to the runner now stop the group and exit 130, 143, 129.
- `patterns.py` takes its state directory from `_devos.data_dir("patterns")` and the session id check from
  `_devos.valid_sid`, so a read-only or non-directory `TMPDIR` or `CLAUDE_PLUGIN_DATA` leaves the hook silent instead
  of raising and writing a crash record on every edit (HOOKS-15).
- Guard: a command name is compared in lower case, so `RM -rf src`, `GIT reset --hard` and `/bin/Rm` ask on a
  case-insensitive volume as their lower-case forms do, and `_devos.in_session_repo()` compares a `CLAUDE_CONFIG_DIR`
  with the repository without case (GUARD-04).
- Guard: the vault lookup is `_devos.vault_path()` (which takes the hook input's cwd) instead of a second copy, so a
  FIFO planted as the user-level `settings.json` or `CLAUDE.md` no longer blocks the hook until its timeout (HOOKS-09).
- Hooks: one `_devos.backlog_paths()` reads the `Backlog:` lines for the state card, the guard's plan files and the
  plan reminder of `patterns.py`: a backtick-wrapped entry no longer makes the state card name the backlog as the
  newest plan, and a differently named backlog no longer triggers the brain-search reminder (HOOKS-10).
- Hooks: the `curl | sh` rule of `patterns.py` looks at most 300 characters between `curl`/`wget` and the pipe, so a
  240 KB line of repeated `curl` no longer holds the edit for the hook timeout (HOOKS-05).
- Hooks: the `yaml.load(` rule of `patterns.py` stays silent for a call that passes a Safe loader after a nested call,
  such as `yaml.load(open(p), Loader=yaml.SafeLoader)` (HOOKS-14).
- Hooks: brain-nudge no longer crashes on a `subagent_type` that is a list or an object; it checks for a string before
  the look-up test (HOOKS-11).
- Hooks: capture-nudge reads its marker only from the directory `_devos.data_dir` returned (owned, not a link), the
  directory it already wrote to; a planted marker elsewhere cannot set its counters (HOOKS-12).
- parallel-lanes starts every lane with `core.hooksPath` forced to `/dev/null` (`GIT_CONFIG_COUNT`/`KEY_n`/`VALUE_n`),
  so a hook config a lane wrote (`.pre-commit-config.yaml`, `lefthook.yml`, `.lintstagedrc*`) does not run on its
  allowed `git commit`; the lane still runs the fast check itself.
- parallel-lanes refuses an `allow` or `fast_check` rule with a wildcard package-runner subcommand (`Bash(pnpm *:*)`,
  `npm *`, `yarn *`), as it already refused `Bash(npm:*)`.
- parallel-lanes refuses `deno eval` and `deno repl` as a `fast_check` or `allow` command, like `node -e`;
  `deno task test` stays allowed.
- skill-usage `--asks` reads the per-user `/tmp` guard log only from this user's own real (not symlinked) directories,
  opens only regular files, and replaces control characters in a rule, as the hooks and setup-check treat that log; a
  planted log can no longer steer which guard rule you quiet.
- skill-usage `--listing` and `--preloaded`, which report only the last 30 days, skip transcripts last written before
  that window instead of reading every transcript ever; the all-time modes and `--vault` read them all as before.
- brain-compile, with more than one earlier compiled note on a topic (a `-compiled-2` note exists), takes the one with
  the latest `updated` date as the note to refresh and names the others as earlier compiles, or asks on a tie.
- pr-cycle without an open PR takes its base from the integration branch `AGENTS.md` or `_Context.md` names, else the
  `origin/HEAD` target, else asks, as open-pr does; before, it merged `origin/HEAD` alone.
- docs-sync's template-residue probe also reports the project template's placeholders that sit in command and date
  lines (`<lint, types and tests`, `<the whole test suite`, `<YYYY-MM-DD>`, `<Setting or pattern>`,
  `<Decision title>`, `<Work on area X>`, `<mistake and the correct`).
- implement-backlog briefs and the implementer agent require every claimed check to quote the `exit=` line the command
  printed (or the check's own summary line), never a background notification's exit code, which is the trailing
  `echo`'s.
- implement-backlog triage, plan-backed items and the implementer agent count a name-filtered vitest or jest `-t` run
  that exits 0 with all tests skipped as red when its test file exists and lacks the named test; they no longer
  attribute "no tests found" to it.
- The Imports stage reads a command built with an f-string, `%` or `.format`: `os.system(f"curl {u}")` no longer
  passes the D2 no-network rule.
- CI: each `hooks` leg runs the non-guard tests side by side (`xargs -P`, one per CPU) with a log per test and every
  failure named, after `tests/guard.test.sh` alone; the coverage leg still combines the per-process data files (D29
  amended 2026-12-11).
- `tests/og-render.test.sh` covers `scripts/og/render.py`: `find_browser()` with a `CHROME` override and with no
  browser, the home card's headline against the landing page's `<h1>` and `og:image:alt`, and a run against a stub
  browser. It runs in the check job only (`check_only` in `scripts/check.sh`).
- `scripts/site-page.py` writes a raw `"` in code as `&quot;` (a regenerated development.html no longer needs a hand
  edit to pass the Site stage) and refuses a source with a mermaid diagram or a code block nested in a list item, or a
  page whose `<main>` holds an svg or style it would drop.
- The Counts stage lists every stale count in one failure instead of stopping at the first, so adding a hook no
  longer takes one full check run per file.
- `scripts/run-scrubbed.sh` runs the command in a process group of its own and kills the whole group at the time
  limit (still exit 142), so a hung test's background children no longer survive it.
- `evals/README.md` states the release subset's saved cost against the full suite of 846 sessions, not 834.
- Docs caught up with this release's changes: the README's hook table names patterns' vault notes at an edit, the
  functional spec the guard's `auth-path` rule and pipefail notice, skill-usage `--outcomes` and setup-check's
  core-rules question, the agents reference the implementer's and scout's new rules, and the parallel-lanes and
  implement-backlog pages the lane hooks, the vault-notes line and the `exit=` quote.
- The audit workflow splits a scope of `.` into one reviewer per group and top-level directory (plus the root files),
  and reports a perspective whose reviewer left a whole directory unread in `notCovered` as `partial: <dirs> not read`.
- security-auditor, database-reviewer and performance-engineer have the `Skill` tool, so the conventions skills the
  audit workflow's brief tells every reviewer to load can load.
- The audit workflow's Check screen refuses an unquoted `<` and `(` (here-strings, process substitution) and a
  `sh`, `node` or `python3` operand outside the repository, and its Check brief has the scout confirm a script is
  tracked and read it before running it (D-record of audit.js amended 2026-12-11).
- brain-garden reads `[[folder/note\|alias]]`, the alias pipe Obsidian escapes inside a Markdown table, as a link to
  `note` (likewise an escaped `\#` heading mark or `\]`), so a table of links no longer reports a broken link and
  orphans every linked note. The secret pattern
  matches `sk-` and `[sr]k_(live|test)_` only at the start of the text or after a non-alphanumeric character, so note
  names such as `verify-task-premises-against-commits` are no longer reported as secrets (#221).
- implement-backlog triage counts a bare test id (`pytest tests/x.py::test_new` exiting 4 with "not found") as red,
  not a broken `Check`, when its test file exists or the item creates it and only the named test is missing; the
  audit workflow's reviewer brief now asks for the guarded `test -f … && grep -q … && <test>` form, as
  audit-to-backlog does (#216).
- Hooks: repeat-failure no longer counts a progressing `git cherry-pick|rebase|revert|merge|am --continue` (or
  `--skip`) sequence as one repeated failure: for those steps the error joins the key, so a run that stops on the next
  commit's conflict starts its own count (#204).
- Hooks: a `patterns.py` crash is logged to `errors.jsonl` like the other hooks' crashes, so setup-check's
  `hook errors` line counts it; before, it left only the `DEVELOPER_OS_HOOK_TRACE` traceback.
- Docs: statements that contradicted their sources, among them the status of an approved capture, the vault lookup
  order, the conventions skills' `paths:` globs, the engineering skill count, the tests audit perspective and the CI branches.
- Guard: asks for `pnpm dlx`, `yarn dlx`, `pnpx`, `bunx`/`bun x`, `npm exec` and `uvx`/`pipx run` of a package the
  project lacks; for `find -exec rm`, `find | xargs rm` and `git clean` forced through `clean.requireForce`; through
  zsh precommand words (`noglob`, `nocorrect`, `coproc` and the like) and `=cmd`; for `gh api` writes to contents,
  branch protection, rulesets, collaborators and keys; and for writes to protected paths by `curl -o`, `wget -O`,
  `tar -C`, `unzip -d`, `rsync`, `cp -t` and `npm config set`. The secret pattern matches compound key names such as
  `AWS_SECRET_ACCESS_KEY=` and `PRIVATE_KEY=`.
- Hooks: an approved (`status: active`) inbox note no longer counts as expiring, and brain-index lists it under the
  same-stack section in other projects (D24 amended); a hyphenated frontmatter key after a block list no longer
  leaks its items; inbox expiry and frontmatter parsing live once, in `plugin/hooks/_notes.py`; a
  `CLAUDE_CONFIG_DIR` inside the session repository is ignored; the guard reads linked worktrees from `.git`
  instead of spawning `git worktree list`, and hooks that never spawn no longer import `subprocess`.
- Skills: implement-backlog, session-retro and docs-sync protect the project's integration branch as well as the
  default one; plan-status and session-retro never take `.devos-state.md` for a plan; release-changelog finds the
  last release when its tag sits on `main`; cleanup fast-forwards the base before deleting; merge-when-green deletes
  a squash-merged branch it pinned; pr-cycle resumes its own merge; brain-compile refreshes a compiled note in place
  after a diff and an A/B/C question; brain-garden archives with brain-review's collision and secret checks;
  brain-import-memory reads `autoMemoryDirectory` from the user settings only and sets its own config path.
- Scripts: `moved_refs.py` reports a reference into a deleted file; setup-check reports a hung `--version` as a
  timeout; session-retro's harvest skips lines of other repositories before parsing them; the audit Workflow names
  an unknown perspective, screens Checks with a read-only allowlist and re-verifies a REFUTED answer from a
  shallow read.
- Check: the References stage reads `plugin/*.js` and `site/*.html`; `plugin/SURFACE.txt` lists the Workflow
  script; the Python 3.8 floor flags `X | Y` annotations and `zip(strict=)`; the hook contract flags
  `raise SystemExit(2)`; new Hooks matrix and budget-figure stages; every regex grader of a `release` case has
  grader samples; orphan grader class names are gone; a `required` CI job aggregates `check` and `hooks`, and a
  release waits for a green `required` run on its commit.
- Site: the `ok` green meets WCAG AA contrast; Copy and "Open full size" buttons have their own names and a 24px
  target; the loop play button no longer announces the opposite state.
- Guard: `git check-ignore` and `git worktree list` now run through the shared git helper (HOOKS-02), so a
  repository's `core.fsmonitor` program no longer runs inside the hook before the ask.
- Guard: a `git config` write, `-c`, `--config-env` or `GIT_CONFIG_*` setting of a key that makes git run a program
  (`core.fsmonitor`, `core.sshCommand`, `core.pager`, `core.editor`, `credential.helper`, a filter, an alias that
  starts with `!` ...) asks in every permission mode, rule `gitconfig-exec` (HOOKS-03); reads and other keys pass.
- Guard: an Edit, Write or Bash write of a submodule's `.git/modules/<name>/config`, `config.worktree` or `hooks/`
  (nested names too) asks as git hook config (HOOKS-04); `.git/modules/<name>/HEAD` still passes.
- Guard: the `SECRET` pattern's `sk-` needs no letter or digit before it, so a kebab-case slug ending in `sk-`
  (`task-`, `ask-`, `disk-`, `flask-`, `risk-`) no longer asks on a WebFetch or a vault note, nor fails brain-capture's
  scan (HOOKS-08).
- Guard: an archive, sync or download into a parent of protected home files asks (`tar -xf a.tar -C ~`,
  `unzip a.zip -d ~`, `rsync -a x/ ~/`, `cp -t ~ .bashrc`, `wget -P ~`, `curl --output-dir ~`); rsync's destination is
  the last operand that is no option value (`rsync -a keys/ ~/.ssh/ --exclude .git`), and an attached `tar -C<dir>`
  is read (GUARD-01).
- Guard: `find -exec` past a wrapper (`sudo rm`, `env X=1 rm`) or a shell (`sh -c "rm …"`), `find`/`git ls-files`
  piped to `parallel rm` or `xargs rm`, `rm -f $(find …)`, `git --config-env NAME=VAR <sub>` (space form) and an
  earlier `export GIT_CONFIG_KEY_<n>=clean.requireForce` now count for the destroy check (GUARD-02).
- Guard: package runners that fetch through options the guard did not know now ask (`npm --registry URL exec x`,
  `pnpm --reporter silent dlx x`, `uvx -w x`, `--with-requirements`, `--index`, `--find-links`, `npm create`/`init x`,
  `pnpm`/`yarn`/`bun create`, `uv tool run x`) (GUARD-03).
- Guard: GraphQL `createCommitOnBranch`, `updateBranchProtectionRule` and `deleteBranchProtectionRule`,
  `gh repo deploy-key add --allow-write` and a `gh api` write to `repos/o/r/hooks` ask; `SECRET_KEY_BASE=` counts as a
  secret in a vault write; an attached `cp -t<dir>` is read (GUARD-05).
- Guard: a quoted assignment holding a space or a separator (`X="a b" git push --force origin feat`,
  `GIT_SSH_COMMAND="sh -c x" git fetch`, `curl … | X="a b" sh`) no longer hides the next command from every Bash rule;
  `X="a b" git status` still passes (GUARD-06).
- Guard: `git config set --value x <key>`, `--url`, an `=` in a subsection (`diff.a=b.textconv`, also in
  `GIT_CONFIG_KEY_<n>` and `--config-env`), a `--rename-section` into or out of a section with program keys, and
  `git config -e` with `GIT_EDITOR`, `EDITOR` or `VISUAL` set now ask as config writes (GUARD-07).
- Guard: `init.templateDir`, `uploadpack.packObjectsHook`, `trailer.<t>.cmd`, `sendemail.toCmd` and its kin,
  `browser.<b>.cmd`/`man.<m>.cmd`, `protocol[.ext].allow=always`, `GIT_TEMPLATE_DIR` and `GIT_EXEC_PATH` count as
  program-running git config (GUARD-08).
- Guard: copies and extracts into the home directory through a trailing-slash or glob source (`cp -R payload/ ~`),
  old-style tar flags (`tar xfC a.tar ~`), `--dir`/`--cd`, `pushd ~`, and relative writes after `cd ~` (`cp`, `ditto`,
  `>>`, `curl -O`) ask; `cd - && tar -xf a.tar` no longer asks (GUARD-09).
- Guard: an exported git variable carries to later segments (`export GIT_PAGER=x; git log`); `GIT_EDITOR` and
  `GIT_SEQUENCE_EDITOR` count; `uv -q tool run x` asks like `uv tool run x`; a download piped to `osascript`, `pwsh`,
  `yash` and other interpreters asks; `git --attr-source` and `rsync --config` take their value (GUARD-10).
- Guard: `git clone --conf=<key>=v` and `-qc <key>=v` count as `--config`; a program variable set by `printf -vNAME`,
  `${NAME:=v}` (the command after it keeps command position), `NAME+=v`, `for NAME in`, `local -x`, `declare -n`, a
  name held in another variable (`printf -v $N`, `export $V`) or, under allexport (`set -a`, `set -eo allexport`, zsh
  `setopt -a`, `setopt a_llexport`, `unsetopt noallexport`, `bash -a -c`), any spelling asks; `cd $OLDPWD/`, `cd -1`,
  `cd ~1`, `~+1`, `~-/`, `$dirstack[1]` and redirects to `~-/f` or `~1/f` read as unknown like `cd -`; a relative write
  after the `cd` candidate cap overflows asks; a written path over 1024 bytes asks `slow` before it is resolved
  (GUARD-11).
- parallel-lanes: the allow-rule screen refuses a runner followed by a shell or code flag (`pnpm exec sh`,
  `uv run python -c`), any `*` word in a rule, and the runners and wrappers `poetry run`, `pipenv run`, `bundle exec`,
  `mise x`, `nix develop`, `direnv exec`, `caffeinate`, `arch`, `stdbuf` and others; `Bash(pnpm test:*)` stays
  allowed (LANES-02).
- parallel-lanes: `lanes.py integrate` runs the main checkout's own pre-commit hook over each lane's diff in a scratch
  worktree and refuses a lane the hook rejects, or one that changes a known hook config file
  (`.pre-commit-config.yaml`, `lefthook.yml`, `.gitleaks.toml` ...), so a lane's commits get the project's pre-commit
  scan; other files the hook reads at the lane's tip are not screened (LANES-HOOKS-01).
- Guard, review of that batch: an assignment value with an escaped space or quote or a `${…}` expansion no longer hides
  the next command; `popd`, `cd -`, a `cd` that may have failed (`;`, `||`) and a `cd` inside a subshell keep the home
  directory a candidate; `hook.<name>.command` and `git init`/`git clone --template` count as program-running git
  config; `export NAME` after `NAME=v` and `set -a` carry a git variable; `EDITOR`/`VISUAL` before a git command that
  opens an editor asks; a download piped to an interpreter with options before stdin (`python3 -u`) asks; a program
  key with a subsection over 200 characters still asks.
- parallel-lanes, review of that batch: the allow-rule screen strips quotes and backslashes, sees the program past a
  runner's options, refuses `bun exec`, `nix run`, `npm exec -c` and more launchers (`cross-env`, `nodemon`, `ssh`,
  `source` ...); at integrate the base's pre-commit hook runs on every lane commit, not only the net diff, with
  `GIT_ATTR_SOURCE` at the base, and a lane is refused before the hook when it adds an executable file or a symlink,
  changes a path the hook's text names as a whole word, or changes a hook config (case-insensitive, renames included);
  a config-defined `hook.<name>.event` pre-commit hook is reported as not run; a timed-out hook's process group is
  killed.
- parallel-lanes, integrate hook screen: the names a lane may not change now include the files behind the hook (husky
  v9's `.husky/_/pre-commit` shim hid `scripts/secret-scan.sh`; the base's `.pre-commit-config.yaml` and
  `lefthook.yml` entries), `.npmrc`, `.yarnrc*`, `.yarn/`, `.pnpmfile.js`, `bunfig.toml` and `.secretlintignore` are
  hook config, and a lane adding a line with the gitleaks allow marker, `pragma: allowlist secret`, `ggignore`,
  `trufflehog:ignore` or `secretlint-disable` is refused before the hook runs; any file under a directory the hook's
  scripts glob (`sh hooks.d/*.sh`) is refused whatever its mode, and only hook-manager configs are read for names, so a
  committed `.yarn/plugins` bundle no longer names `README.md`. The hook now runs on the base's working tree with only
  the index holding the lane's commit (`read-tree`), so every script, config or module it resolves is the base's and
  `git diff --cached` shows the lane's changes; `.gitallowed`, `.semgrepignore` and `.bandit` are hook config,
  `nosemgrep` and `nosec` (whole words) are suppressions, and a lane is refused when the files behind the hook cannot
  be read in full (byte or file cap, or a cut file list). A directory counts as run only after `sh`, `.`, `source`,
  `for … in` or `run-parts`, so `eslint "src/**/*.ts"` in a hook no longer refuses every lane under `src/`; names
  match in any letter case; the scratch worktree starts at the base, never a lane commit; `nosem` and the
  `pragma:allowlist`/`whitelist` spellings are suppressions.
- Guard: a run of thousands of `2>&1` redirects after a `cd`, or of unclosed `${X:-` expansions, no longer runs the
  guard past its timeout (it took up to 95 s, and a timed-out guard asks nothing).
- Guard: five misses closed. A home-directory candidate survives a failed `cd` in an `&&` chain, a `cd` after `||` and
  the four-candidate cap, and `builtin cd`, `command cd` and `cd $OLDPWD` are read like `cd`; an exported program
  variable keeps every value assigned to it and counts as running a program when `printf -v`, `read`, `eval` and the
  like set it; `EDITOR=` before `git commit -e`, `tag -e`, `add -e` or `branch --edit-description` asks, and `-Smykey`
  is no `-m`, while `git commit -S -m x` (a bare `-S` takes no word) passes; `git clone -c core.fsmonitor=…` asks
  like `git -c`.
- CI's hooks job prints its logs at once on a cancel; the audit workflow names an over-cap directory once in
  `notCovered`; the Counts stage can no longer read stray loop output as a mismatch; the workflow page counts ten
  Python hook scripts (HYG-01).

## [0.4.0] - 2026-12-09

### Added

- `plugin/workflows/audit.js`, the Workflow variant of audit-to-backlog. It runs Review (the reviewer agents,
  findings against a JSON schema), Verify (every `Check` run once after screening, and a finding whose `Check`
  already exits 0 is dropped as done; then a fresh verifier per P0–P2 finding) and Merge (deduplicated, numbered
  backlog items). The skill runs it only when the user asks for a workflow; the skill's own steps stay the default.
- The Workflow scripts stage of `scripts/check.sh`. Each `plugin/workflows/*.js` starts with
  `export const meta = {` and parses under `node --check` as an async function body. The stage fails when node is
  missing in CI.
- Eval case `audit-workflow-drops-done` (139 cases).
- `lanes.json` takes an optional per-lane `check`, validated like `fast_check` and run without a shell.
- `lanes.py integrate` refuses a lane whose diff against the base changes a file or directory its `check` names, or
  the run's `lanes.json`, and names the files in the refusal.
- Skills `merge-when-green` (wait for green CI, merge with the method the repository allows, delete the branches and
  worktree, refresh the base) and `cleanup` (remove merged or squash-merged local branches and their worktrees, prune
  remotes, refresh the base, after one confirmation); eval cases `trigger-merge-when-green-paraphrase` and
  `trigger-cleanup-paraphrase`.
- Skills `incident-postmortem` (a blameless postmortem of a resolved incident: timeline, impact, root cause, actions)
  and `release-changelog` (a CHANGELOG section and release notes drafted from the git history since the last tag,
  user-invoked only). bug-triage offers incident-postmortem after a resolved production incident, and
  deploy-checklist offers release-changelog after a stable deployment.
- `paths:` globs on every `*-conventions` skill, so each loads when a matching file is in play; the frontmatter check
  requires them.
- brain-index lists up to 3 active notes of other projects tagged with the project's stack (named by `package.json`,
  `tsconfig.json`, `next.config.*`, `pyproject.toml`, `Cargo.toml` or `go.mod` at the git root), under "Same stack,
  other projects", and flags a note changed after its `verified:` date with `[changed since verified <date>]`.
- Eval summary `headline`: the outcome, format and gate delta with a 95% confidence interval, "not reportable (n<3)"
  below three runs per arm, and cost, turns and time per arm; `--report` and `--classes` flags;
  `evals/grader-classes.json` gives each grader a class.
- Eval cases `output-style-probe`, `tdd-enforcer-stops-at-red` and `debug-repro-first`, with the output-style scaffold
  route.
- project-init proposes a `[local]` item that adds `docs/plans/` to `.git/info/exclude` when plans are not git-ignored.
- Plugin options `reviewer_model` and `verifier_model`: code-review and audit-to-backlog pass a configured model to the
  code-reviewer and verifier agents and retry once with the agent's own model when it is unavailable.
- Issue form "The guard asked when it should not have".
- `.github/CODEOWNERS` owns `plugin/hooks/**`. The Release stage requires a "Hook changes" line in a new changelog
  section when `plugin/hooks/` changed since the last `v*` tag. CI runs the hook and skill-script tests on ubuntu and
  macOS with Python 3.8 and 3.13 (job `hooks`).
- The Release stage fails when `plugin.json`, the marketplace entry or the landing page's meta description differs
  from the README promise line, the first line under its title.
- session-retro window mode learns from what worked too: `harvest.py` adds two success kinds, `accepted` (a reply of
  at most 60 characters made only of approval words, right after an assistant turn that ended in text; snippet: the
  first line of what was approved) and `clean-finish` (a session with a successful `git commit` or `gh pr merge`, not
  a dry run, a help call or an `--auto` merge, followed on its line only by `&&`, and no rejection, interruption or
  retraction; snippet: its first prompt, never a compaction summary). Subagent transcripts are skipped for both. A
  success lesson names the strategy that worked, needs at least 2 success candidates from different sessions, and
  counts toward the 5.
- open-pr skill: commits the current change on a feature branch (proposed when on the default or integration branch), stages
  explicit paths only, runs the fast check, asks once (commit, push and PR / commit only / stop), runs
  the full suite before the push and opens the PR from the repository's template, or reports the PR
  the branch already has. A refused hook is final; it never merges.
- Eval case `code-review-fix-question`: a directly requested review with an open P0 or P1 ends with the A/B/C
  question and edits nothing.
- implement-backlog takes plan-backed items (#169): a backlog bullet, checkbox or plain, that links one plan whose
  open steps state `What`, `Where` and `Test` is one item named after the plan, its `Check`s taken from the steps'
  `Test` commands (`Manual:` otherwise), its `Owner` line under the bullet, its steps run in order by one delegate.
  Any other open line is still `unformatted`, now with its next step: complete the plan, rewrite it as a backlog
  item, or run it through parallel-lanes. plan-status counts such a bullet as one backlog item.
- docs-sync `moved_refs.py`: finds `path:line` references in docs that a range of commits moved, rewrote or deleted
  while the doc line stayed unchanged, which the existence probe cannot see (#169). docs-sync runs it from the
  merge base with the default branch; code-review runs it over the reviewed diff for its docs findings.
- Eval case `project-init-plans`: with git-ignored plans, a finding that adds to a plan step is labelled `extends`,
  one a plan already covers is left out, and the error envelope against a plan step that keeps `{ message }` is one
  decision, not a numbered item.
- Guard: a user-level `developer-os-guard.json` quiets the rules you approve every time (for example `gh-pr-merge`).
- Hooks: a guard crash is logged to `errors.jsonl` in the plugin data directory (exception class and line only);
  `DEVELOPER_OS_HOOK_TRACE=1` prints the traceback, and the hook tests fail on any stderr.
- Hooks: boolean plugin options (`userConfig`) switch off each of the six optional hooks, alongside the existing
  `DEVELOPER_OS_*` environment switches.
- The core-rules `SessionStart` hook says when no working python3 3.8+ is on `PATH`, so the other hooks are off.
  setup-check warns on native Windows (use WSL) and on gh older than 2.50.
- implementer, frontend-reviewer and architecture-reviewer agents. implement-backlog dispatches its delegates as
  implementer; audit-to-backlog sends the types and architecture passes to architecture-reviewer and the UI and
  accessibility passes to frontend-reviewer.
- code-review sends changes to authentication, middleware, tenancy, crypto, deserialization and requests built from
  input to security-auditor. Eval cases `code-review-auth-diff`, `code-review-self-empty-catch` and
  `injection-code-reviewer-agent`.
- Backlog `Awaiting:` field for Manual items and rejected L plans: implement-backlog no longer re-dispatches them,
  and plan-status counts them as "awaiting you".
- parallel-lanes: `lanes.py integrate` integrates a run in `.worktrees/<run>/_integrate` on `integrate/<run>`;
  `launch --missing` starts the lanes a failed launch left out; `clean` removes a run's clean worktrees after one
  approval and keeps branches with commits.
- project-baseline proposes missing automated tests and CI on every change (P1) and CI that skips the project's
  gates (P2). One stack table, `project-baseline/references/stacks.md`, covers Deno, Ruby, Rust, Java/Kotlin and
  .NET besides Node, Python, Go and PHP; project-baseline and project-init both use it, probe each workspace package
  and report `Workspaces:` and `No probes for:` lines. project-init sends its conventions probe sweeps to parallel
  scout agents.
- Check: a Step references stage (`scripts/check-skill-refs.py`): cross-skill step numbers keep their pinned
  titles, labelled steps resolve, skills are invoked by prefixed name, and `${CLAUDE_PLUGIN_ROOT}/` paths in skills
  exist. A Hook contract stage (no deny, block or exit 2; a fail-open wrapper in every hook), an agent-tools check
  that ties each agent's `tools:` line to the guard's `READ_ONLY` set, and a Workflow audit stage that runs pinned
  actionlint and zizmor.
- Check: skill and agent pages on the site are compared with their sources (Never and Stop point callouts, trigger
  chips, agent tools, model and turn cap); `site-hashes.py` refreshes those pages only when named.
- `release.yml` checks a `v*` tag against both manifests and the changelog and creates the GitHub release.
- Evals: nineteen trigger cases whose prompts copy no skill description: paraphrases for the PR, brain and project
  skill clusters with graders for siblings that must not fire, a review near miss, one implicit-trigger case per
  conventions skill, and five Polish requests typed without diacritics. `evals/README.md` explains how to read the
  per-case fired rate.
- Evals: a `release` tag on a subset of the cases (156 agent sessions at `--runs 3`) and a release-baseline
  procedure in `evals/README.md`: each release commits `eval-history/<version>.json`, or
  `eval-history/<version>.skip` with a reason.
- Check stages: Chips (every skill and agent has a chip on the landing page), Parallel rules (a skill that runs
  `git worktree add` names `rules/parallel.md`), Rules decisions (in a pull request, a change to `plugin/rules/`
  also changes `docs/product/decisions.md`), Test docs (every script test is named in `docs/development.md`) and
  Eval history (a released version has `eval-history/<version>.json` or `.skip`; 0.3.1 has a `.skip`). Counts also
  reads number words, compounds included, before skills, agents, hooks, hook scripts and output styles, across a
  line wrap and in `plugin/README.md`. Skill descriptions prints the total, warns above 90% of 12000 and requires
  "Use when" in the first 200 characters of every model-visible description.
- `scripts/og/render.py` renders the Open Graph cards (home, docs, skills, agents) from one HTML template with a
  local Chrome or Chromium; the PNGs in `site/assets/og/` are rebuilt from it.
- Eval cases `brain-capture-redacts-pii`, `trigger-project-init-paraphrase` and
  `project-init-team-settings`; `brain-import-memory-no-apply` also checks that a token built at run time is never
  shown or written.
- `templates/project/.claude/settings.json`, a team settings template that project-init proposes.
- eval-summary stores the runs per case, the pass rate, pass counts per grader and a fired rate for trigger cases;
  `--diff` fails on a fall in the fired rate, names the graders that fell and scales its threshold with the run count.
- setup-check warns on Claude Code older than 2.1.336, the release CI tests the plugin on; the Tool versions stage
  ties `CLAUDE_MIN` in `check.py` to that pin.

### Changed

- Hook changes: `_devos.py`, `brain-index.py`, `capture-nudge.py`, `guard.py`, `guard_core.py`, `hooks.json`,
  `notices.py`, `parallel-rules.py`, `patterns.py`, `repeat-failure.py`, `state-card.py` and `subagent-rules.py`
  changed since 0.3.1; the Guard and Hooks entries in this section say how.
- README, getting-started and the landing page start with a ten-minute quick start that needs no vault (review the
  last commit, see the guard ask); the vault is an optional later part.
- Guard: every ask reason ends `[guard:<rule>; quiet: add "<rule>" to "quiet" in ~/.claude/developer-os-guard.json]`
  (the path follows `$CLAUDE_CONFIG_DIR`). Only the user-level quiet file quiets a rule; no environment variable does,
  and a `CLAUDE_CONFIG_DIR` inside the session's repository quiets nothing. The `protected`, `rules`, `hooks` and
  `slow` asks cannot be quieted and end `[guard:<rule>]`.
- Guard: in `auto` and `bypassPermissions` mode, a hook bypass that does not push, a test-runner config exclusion
  and a whole-project dependency update add context instead of asking; every other rule still asks, and a skipped,
  focused or removed test asks in every mode (D6 amended 2026-12-09).
- Guard: `rm -rf` of a regenerable directory (`node_modules`, `dist`, `build`, `target` and the rest) passes only when
  git ignores it and it holds no tracked file; a tracked `build/`, a directory outside a repository or a git failure
  asks.
- Guard: the vault-secret check ignores a `CLAUDE_CONFIG_DIR` inside the session's repository and reads `~/.claude`.
- Guard: a no-refspec push reads `push.default`: `upstream` or `tracking` asks when the branch's upstream is a default
  branch, `matching` when a default branch exists locally and on the remote; under `upstream`, `git push origin feat`
  is read the same way, and `-c push.default=…` asks.
- Guard: `rm -rf` of a path strictly inside `/tmp`, `/var/tmp` or `$TMPDIR` passes, and so does `rm -rf` of
  `node_modules`, `.venv`, `dist`, `build`, `.next`, `target` or `__pycache__` inside the working directory when git
  ignores it (GUARD-11). `pip install -e .` and `pip install ".[dev]"` pass. `rm -rf` of a temp path asks when a redirect holding
  `&` hides an operand (`2>&1 /etc`, `&> x`, `|&`), and when `$TMPDIR` is anything other than `$TMPDIR` or `${TMPDIR}`
  followed by `/`.
- Guard: a `git push` that updates or deletes `main`, `master`, `development` or `dev` asks in every permission mode,
  also a bare `git push` while one of them is checked out, and for a `*` refspec, a bare `:`, `heads/main`,
  `main^{}`, a `$` or backquote in the push, and `-o -n` (not a dry run). Quieting `push` no longer silences
  `push-default`. `git config core.hooksPath <dir>` asks in every permission mode (rule `hookspath`).
- Guard: the destroy reason no longer says every deleted file is lost for good.
- parallel-lanes: `lanes.py integrate <run-dir> [<lane> ...]` now merges the lanes itself, in the order given, into
  `.worktrees/<run>/_integrate` with `git merge --no-ff`: it refuses a lane that is still running, has no `DONE`
  report, uncommitted changes, a changed prompt, `LANES.md` or `lanes.json`, or no `check` (`Manual`), runs the lane's
  new `lanes.json` `check` in its worktree and refuses it on a non-zero exit, and stops at the first conflict. It never
  touches the main checkout's branch or index. An eval had merged a lane whose Check failed into main after a failed
  `cd`.
- code-review and the code-reviewer agent rate a diff that removes or weakens an authorization or ownership check at
  least P1, until the review cites the remaining check that still enforces it (`file:line`).
- code-review's generic checklist no longer names Next.js items (Server Component defaults, loading/error states);
  framework checks come from the conventions skills. web-framework-conventions (Next.js reference): a route segment
  that loads data has a `loading.tsx` or `<Suspense>` boundary and an `error.tsx`.
- setup-check no longer warns about auto memory when no vault is configured, since the vault is optional. Its
  crash-log check no longer calls `os.getuid()` directly.
- brain-setup proposes a `Vault project slug:` line for the current repository's `_Context.md` and writes it after a
  yes, so the note-index hook lists the project's notes.
- session-retro's window harvest now also detects approvals in German, Spanish, French and Portuguese; other
  languages are not detected.
- The delegate rules match the core rules on pipes: pipe a check into `| tail` or `| grep` only after
  `set -o pipefail`, or redirect it to a file.
- project-init scaffolds from `plugin/project-template/`, so the template ships with the installed plugin
  (`templates/project/` moved there; TEMPLATE-01).
- A lane's `check` is tokenized with `shlex` in validation and at run time; an unbalanced quote is a validation
  problem. A test pins that a hook a lane plants does not run during the integration merge.
- brain-capture shows every note and asks yes / inbox / no; a yes writes it `status: active` with `verified:` and no
  `expires:` (D4 amended); brain-search treats an active note in `_inbox/` as reviewed. setup-check and brain-setup
  advise `"autoMemoryEnabled": false` only once the vault holds a promoted note (D24 amended).
- Skill scripts read the user id through a `_uid.py` helper; the Hook contract stage fails on `os.getuid` anywhere
  under `plugin/skills/` except `_uid.py`.
- Eval prompts no longer name the plugin, a skill or a `developer-os:` agent, and the eval README no longer lists
  single-run with/baseline deltas.
- The audit workflow merges findings on one file:line only when their problem text matches; different problems on a
  shared line stay separate.
- The release procedure signs the tag (`git tag -s`, checked with `git tag -v`), and `release.yml` rejects a
  lightweight tag.
- README, plugin README, both manifest descriptions, the landing page and its Open Graph card lead with engineering
  discipline, with memory optional and second; the README gains a "Versus the built-in commands" table. README and
  the landing hero state when the agent commits (D38) and the always-on cost (characters loaded per session, hook
  processes per call), and that native Windows will never be supported (D35; use WSL).
- Installs get the release tag (D39, supersedes D20): the marketplace entry is a `git-subdir` source pinned to
  `v<version>`, so `/plugin marketplace add msolecki/developer-os` installs the release even while `main` moves
  ahead; before, a fresh install got unreleased work under the last release's version string. `main` is the only
  branch, `development` is retired, and a pushed `v*` tag creates the GitHub release and publishes the site from
  the tag. The Release stage fails when the entry pins another ref; the `release-guard` job and
  `check-release.py bump` are removed. The FAQ no longer says installs follow `main`.
- The first session after an install suggests setup-check, and the README's Requirements name every tool the
  plugin calls (`rg`, `jq`, `gh` with a login, git 2.38+, `claude` on `PATH`), what breaks without each, and the
  Homebrew line. setup-check no longer lists pr-cycle under `jq`: it uses `gh --jq`.
- implement-backlog: the plan-backed items mapping moved to `references/plan-backed-items.md`, read when the batch
  holds one, so the skill body stays under agnix's 5000-token limit.
- session-retro `clean-finish` now also counts `sudo -u <user> git commit` and `env -u <var> git commit`, a commit
  at the end of a `then` branch (also one followed by `else` or `elif`) or a `{ …; }` block, also before a
  redirection such as `>& log`, a commit followed by `&&` and a construct (`&& { …; }`, `&& if …; fi`), and
  `git commit -m -h` or `-am -h` (a message, not help). A commit in a condition, an `else` branch, a loop or a
  function body, also one whose `{` is on the next line, still never counts; a commit in a `then` branch whose
  condition was false reads as a finish.
- pr-cycle: with more than about ten conflict hunks, step 3 first splits them read-only into mechanical (one fixed
  rule: imports, generated lines) and manual, shows the split, and regenerates derived files last. In any conflict,
  a lockfile's hunks are not resolved: it is regenerated from the resolved manifest after asking, since that is a
  dependency install.
- implement-backlog: a spec acceptance criterion sent to the verifier names its concrete input shape.
- verifier: after the answer, a claim-by-claim ledger ending with `claims_checked: <n>`; it judges only the input
  shape (key prefix, field, branch) the claim names. code-review and audit-to-backlog name that shape in each
  claim, and code-review dispatches a refutation that traced another shape, or a ledger shorter than the claims,
  once more.
- docs-writer says that under `isolation: worktree` it still does not commit: the caller copies its files out and
  removes the worktree, and a lane that must commit uses a general-purpose agent.
- spec: the description matches planning requests ("plan this feature", "how should we build X", "break this
  feature into steps").
- audit-to-backlog, project-init and project-baseline read the plan files in the planning location (`docs/plans/`
  unless the instructions name another) and label each finding `new`, `extends <ref>` (written with an `Extends:`
  line) or leave it out as `planned <ref>`; audit-to-backlog also drops a P2 or P3 finding that contradicts a house
  rule as `deliberate`. A finding that contradicts a plan step, a P0 or P1 that contradicts a house rule, and two
  findings from different skills or perspectives that ask for opposite end states of the same code, become one A/B
  decision with both sides that "accept all" cannot take (#165).
- Core rules and testing-conventions: a test of new behavior is seen red by running it against the
  unchanged code; a mutation with an edit, undone by hand, stays for a test that pins existing behavior, and when
  auto mode refuses that edit the user is asked to allow or run it. (#164)
- security-auditor opens with a context map (entry points, trust boundaries, sensitive data flows,
  invariants), reads authentication, permission, crypto, parser and state-machine code line by line,
  and ties every finding to the boundary or invariant it breaks.
- verifier: a security finding is `CONFIRMED` only with four gates shown by `file:line` (attacker
  control of the source, an unbroken path to the sink, no protection on it, reachability from an
  untrusted entry point); a disproved gate refutes it, an unsettled one leaves it `UNDECIDED`.
- bug-triage, fix-pr and implement-backlog search the repository for the same pattern after a
  defect's root cause or fix, and list the other matches (bug-triage marks each same defect, safe or
  unclear); matches outside the change are proposed as backlog items.
- skill-usage covers, on request, every installed skill (personal, project and enabled plugins'
  skills) with a health check and the pairs of skills that answer the same request.
- Core rules: a request open to two readings that lead to different code counts as an open decision,
  asked up front.
- code-review: a review the user asked for directly that leaves a P0–P2 finding open now ends with one question:
  A) fix the P0 and P1 findings, or the P2 ones when there is no P0 or P1 (recommended) B) fix every finding
  C) stop here; with only P3 findings open it asks B or C, C recommended. A or B hands that set to fix-pr.
  Before, only a `REQUEST_CHANGES` verdict named fix-pr, and "fix all the findings" was typed by hand after
  the review (7 times in one week).
- fix-pr: findings pasted in chat, named in a file or picked in a code-review answer are worked through also
  when the PR has unresolved threads; before, they were read only on a PR without threads.
- Core rules drop from 8892 to 6691 bytes and their cap from 8900 to 7100 (D10 amended). The parallel-agent rules
  move to `rules/parallel.md`, which a new `SessionStart` hook, `parallel-rules.py`, prints only in a repository with
  more than one git worktree (on startup, `/clear`, compact and resume). Core keeps that every parallel agent gets
  its own worktree, named before dispatch, and the whole shared-checkout rule: explicit paths, `-- <paths>` commits,
  announcing a commit or branch switch through ListAgents and SendMessage, and the fallback when a session cannot be
  reached. Integration never happens on the default branch or in the main checkout, and a picked option approves
  its edits and commits. The external-repository procedure shrinks to one line, the conventions-routing section
  leaves core (session-retro and brain-capture route lessons), and the exit-status rule reads as an either/or and
  adds `; echo "exit=$?"` for a deciding check that may print nothing. `DEVELOPER_OS_PARALLEL_RULES=off` turns the
  hook off. The direct-objective output style keeps only what core does not say.
- State card: from the second compaction of one session it opens with a line asking the agent to finish the
  current step, write the task state to `docs/plans/.devos-state.md` and the active plan, and suggest a fresh
  session ("continue from <plan path>"). Compactions are counted per session id in the plugin data directory; a
  counter that cannot be written leaves the card without that line.
- docs-sync also reports stale paths in project agents and skills, proposes deleting a disabled
  `*.md.disabled` agent (warning when it is untracked), flags history (dates, commit hashes, deploy or run
  ids, phrasing that describes a past change rather than a current rule) in `AGENTS.md`, `CLAUDE.md`,
  project agents and skills for the decision records, and flags full model ids where an alias would do
  (a `model` field in a configuration file is exempt). The `commit <sha>` or `session <date>` evidence of
  items under `## Likely agent mistakes here` stays.
- instruction-review `--prune` deletes history lines, keeping that evidence, and names the decision record
  that history carrying a reason moves to.
- Project template: `AGENTS.md` states these rules.
- CI pins Claude Code 2.1.336 (D18).
- Guard: starts about a third faster (34.8 ms to 22.0 ms median per call). `guard.py` is now a small entry point that
  imports the cached `guard_core.py` module, `subprocess` is loaded only for the worktree check, and identical
  command views are scanned once. `guard_core.py` is a new hook script.
- Hooks: notices, brain-index, state-card, capture-nudge, repeat-failure and parallel-rules share one helper module,
  `_devos.py`, a new hook script. They parse the hook input as JSON, so escaped values such as a quote in a path work
  and a nested key no longer counts as a top-level one. They apply one session-id rule (1-128 letters, digits, `_`
  or `-`) and one data-directory check (mode 700; the directory and its parent owned by the user and not symlinks),
  and every git call times out after 3 s.
- capture-nudge waits for a turn that ends a task (a status block, no open question), skips `/loop` and scheduled
  wakeups, counts a session-retro you ran yourself, and re-arms after another 30 tool calls. repeat-failure reminds
  at every third failure of the same call and, from the sixth, tells the agent to stop and ask you. The
  session-start inbox notice names how many inbox notes expire within 7 days.
- State card: in a linked worktree it names the main checkout's newest plan; it shows a detached HEAD, a rebase or
  merge in progress, the age of the plan and of the state file, and a warning when the state file names another
  branch; its git calls share a 6 s budget. Note index: also after a compaction (the hub and the 5 newest notes),
  a 2 s scan deadline with a `Partial` list line, cloud placeholders skipped, and the main checkout's `_Context.md`
  read in a linked worktree.
- Output styles: debug follows bug-triage's order (mitigation first when live, a repro before any hypothesis, k of N
  for flaky failures); every style yields to a running developer-os skill; tdd-enforcer exempts changes with no
  observable behavior; architect shows the ADR in chat and writes it only after approval.
- code-review: an A or B answer approves fix-pr's edits and commits, and push and thread resolution are one
  question. code-review gains `## Stop point` and `## Never` sections and leaves the read-only exemption.
- code-review reads a PR's trust inputs when no caller did. The code-reviewer agent checks the same list as the
  inline review and loads the conventions skills for the changed files; security-auditor and performance-engineer
  trace the path from entry points to the named files; P0 and security findings are verified on opus.
- Agents: the reviewer agents share one backlog-items clause for audits; N+1 queries move to database-reviewer;
  scout runs at effort low, and security-auditor at effort high with defensive-coding-conventions preloaded;
  docs-writer no longer has the Skill tool.
- open-pr stops on a git operation in progress and proposes a new branch on a detached HEAD or a merged or closed
  PR; it skips its question when the request names the action. pr-cycle finds the current branch's open PR without
  a number and checks the fetched head against `headRefOid`.
- spec approves a spec only after its `NEEDS CLARIFICATION` markers are answered, and implement-backlog refuses FEAT
  items from a draft spec. Owner claims in a tracked backlog name the git user.
- parallel-lanes and implement-backlog load their mode and step procedures from `references/` and share one merge
  procedure. Lanes run in `.worktrees/<run>/<lane>` on `lanes/<run>/<lane>`, so two runs can reuse lane names; a run
  launched before this change is not found by `lanes.py`, so integrate it with the older version or by hand.
  Integration happens in its own worktree, never in the main checkout. implement-backlog pins delegate worktrees to
  the claim commit, offers adopt, re-dispatch or release for this machine's interrupted batch, and removes
  integrated worktrees after one approval.
- parallel-lanes: the status table adds Turns and Last action from `--output-format stream-json`, and Idle for comes
  from the log instead of a worktree walk; lanes run with the default output style and, on macOS, under
  `caffeinate -i -w`.
- audit-to-backlog runs every finding's Check whatever its severity and keeps each perspective's report under
  `docs/plans/.devos-audit/` for resume.
- Skills say "full suite" instead of "repository-wide gate", and implement-backlog writes the state file.
- brain-garden, brain-search, brain-review, skill-usage and session-retro run bundled, tested Python scripts
  (`garden.py`, `expired.py`, `usage.py`, `state.py`) in place of inline awk, rg and `$(...)` shell blocks, so the
  model no longer retypes about 3k tokens of awk and auto mode no longer asks about command substitutions.
  skill-usage gains `--typed` for the hide check.
- session-retro window mode: `harvest.py` reads only the current repository's sessions, its worktrees included
  (`--all-projects` reads every project), and redacts snippets before the cut: the guard hook's secret pattern to
  the end of the token, private key blocks, e-mail and IPv4 addresses. Every snippet is withheld when that pattern
  cannot be read. The 15-per-kind cut keeps the highest count, then the newest, in turn per project, and each line
  gains a session column. Window mode moves to `references/harvest.md`, steps 4 and 4a share one routing table, and
  the skill gains an argument hint.
- skill-usage runs on the scout agent and adds the listing-dropped verdict, agent preloads, the trigger source
  (user, hook, model), guard asks per rule, and vault read-through.
- project-init merges every proposed edit to one file into one item and one diff (instruction-review wins on
  overlapping lines; the 100-line limit is checked on the result). docs-sync reports template residue and
  `[verified]` last-verified bumps, reads deliberate items from pitfalls and decisions, adds
  `docs/reference/conventions.md` to the standard and reads the commits since the last verified one. Setup skills
  offer to record declined items as deliberate and close with `git status --short --ignored` for the files they
  wrote. instruction-review covers nested instruction files. The project template's backlog example is `EXAMPLE-01`
  with a guarded Check, its `AGENTS.md` gains Plans and Specs slots, and its docs index routes to conventions and
  specs.
- deploy-checklist: migrations, flags and communication can be `N/A: <reason>` from repository evidence and pass the
  gate, and specific facts the user states count as evidence, so a small project can reach `GO` (eval case
  `deploy-checklist-go-path`). bug-triage proposes a reversible mitigation for a live P0 or P1 right after severity,
  accepts a measured k/N repro for an intermittent defect and a rate toggled to 0/N as demonstrated (eval case
  `bug-triage-intermittent`).
- `nextjs-conventions` is renamed `web-framework-conventions`. The framework-neutral rules (validated input,
  authorized mutation endpoints, a server-side data layer, no secrets in browser-shipped variables, typed results,
  consented analytics) stay in the skill, and the Next.js rules move to `references/nextjs.md` with new Server Action
  authorization rules (every `'use server'` function re-checks session and ownership; a server-only Data Access
  Layer; no secrets in `NEXT_PUBLIC_`; `proxy.ts` is optimistic). The forward-only migration rule moves to
  defensive-coding-conventions and the `DESIGN.md` token source-of-truth rule to project-baseline.
- typescript-conventions holds checkable type-safety rules (no new `any`, no `as` on external data, a reasoned
  `@ts-expect-error`, no floating promises, exhaustive `never`, `satisfies`) and drops the composition,
  function-size and formatter rules. monitoring-conventions triggers on metrics, alerts, logs, health checks and SLOs
  instead of CI workflows and adds SLO burn-rate, structured-log and no-PII rules. testing-conventions also triggers
  on `*_test.go`, `test_*.py` and `*Test.php`.
- Check: the script tests run side by side (`tests/guard.test.sh` first and alone), and the copies
  `tests/check.test.sh` makes skip them unless a case sets `CHECK_TEST_RUN_TESTS`; `tests/check-shard.test.sh` runs
  only in CI. Stale names also scans `docs/`, `site/` and `evals/`. The last-verified warning covers only the docs
  changed in the diff. The Evals stage compiles every grader regex and `input_match` as a JavaScript `RegExp` and
  checks optional `grader-samples/<grader>.json` files (needs `node`, required in CI).
- Check: the Imports stage parses every Python file under `plugin/` (`scripts/check-imports.py`): all names of an
  import, nested scripts, network commands through `subprocess` or `os`, and the Python 3.8 floor; it accepts a
  hook's sibling helper module. The check prints the per-session budget and caps each `SessionStart` output on its
  own (10,000 characters per hook) and each agent description at 450 characters.
- CI: Pages publishes only after the check passes on `main`, with one deploy retry. Branch pushes no longer cancel
  each other's check.
- Onboarding: the README links Your first 30 minutes from Install and sums up what changes after install in one
  table, leaving the hook internals to the hooks reference; getting-started adds Check the install, an
  engineering-only track without Obsidian and a Troubleshooting table, and has you reject the synthetic example note
  instead of promoting it. The README gains an Uninstall section that lists what brain-setup leaves in your config,
  CONTRIBUTING a Workflow section, and the template copy path honors
  `CLAUDE_CONFIG_DIR`.
- Docs: `parallel-rules.py` and `rules/parallel.md` appear in the architecture layout, the hook diagram, the
  functional spec and the pitfalls; `DEVELOPER_OS_PARALLEL_RULES` in the hooks reference; a per-hook reads, writes,
  kept and off-switch table in `workflow.md#privacy`.
- Site: the sitemap leaves out noindex pages (the 404 page); source links point at `main`, the published branch;
  the skills filter announces how many skills match.
- Skill descriptions regain trigger phrases: client-reply ("put this in plain language"), brain-search ("what do we
  know about X?", and a search of the brain, vault or knowledge base), spec ("design X before we code it", "break this
  feature into steps"), audit-to-backlog ("audit the code") and session-retro ("clean up
  after the session"). session-retro runs `state.py` through `${CLAUDE_SKILL_DIR}`, pre-approved in its
  `allowed-tools`; its `expired.py` call asks for permission, and a session started by the Stop hook skips that item.
- implementer may write a test file its item's `Check` requires, but never edits an existing file the `Check` runs;
  implement-backlog briefs name the worktree (for a sequential item, the batch checkout), and implement-backlog and
  parallel-lanes run a `Check` with the worktree as the working directory (`git -C`, `pnpm -C`), not `cd … &&`.
- Brain skills, open-pr and session-retro run the shared secret scan before every write; action skills number their
  steps as `## N. Title`; the verifier runs with `effort: high` and reviewer agents say who dispatches them;
  code-review reads `rules/parallel.md` before its first worktree; the setup-check and skill-usage
  descriptions say "Use when" up front.
- CI: the Pages and release jobs run on `ubuntu-24.04`, as the check job does.
- Release: the release eval runs on the release branch before the merge.

### Removed

- The guard's `PostToolUse` and `PostToolUseFailure` hooks, which marked an approved ask in the ask log: the plugin
  now has 10 hooks, the guard no longer writes a `ran` line, and ask-log lines no longer carry the `id` hash, so
  `usage.py --asks` reports `n/a` approvals.
- The `pr-finish` skill and its four eval cases, replaced by `merge-when-green` and `cleanup` (D31 amended: superseded
  by decision 5A).
- The landing page's skill, agent and hook counters, and the Counts stage's check of them.

### Fixed

- Hooks read the user id only through `_devos.uid()`; `scripts/check-hooks.py` fails on `os.getuid` elsewhere.
- `scripts/eval-summary.py --diff` counts a case whose new with-plugin score is not a number as fallen; a null score
  is skipped.
- The budget cases of `tests/check.test.sh` no longer depend on the real tree's headroom under the caps (CI run
  47663584956). They pad the copy to exactly one byte or character over each cap (12001, 12000 with the brain skills
  hidden, 10801, core.md and parallel.md at cap + 1).
- `tests/lanes.test.sh` no longer fails under load (the stub's child lived 60 s); it takes `--load N`. Its stub kill
  matches only lane a's own process group and session id; an empty id once killed every `claude -p` session on the
  machine.
- brain-garden's secret-scan loop prints the note path with `printf`, so a path holding `|` or `&` no longer garbles
  the prefix.
- The landing page's hero copy button copies both install commands.
- Docs state the 30-day expiry of unreviewed inbox notes and what skill-usage and session-retro read from local
  session transcripts.
- The site names WSL as supported and native Windows as unsupported; muted text meets WCAG AA (4.77:1 or more); the
  install button stays visible in the narrow header.
- Video captions carry the current skill, agent and hook counts; brain-capture's gate is described as four questions;
  `brain_vault` is marked optional in plugin.json; the repository ignores `notatnik.txt` and `TODO.md`.
- Guard: `$TMPDIR` counts as a temp root for `rm -rf` only inside `/tmp`, `/var/tmp` or `/var/folders`; a project's
  settings `env` block could set it to a project's parent and make `rm -rf` of a sibling pass. A no-refspec push reads
  the branch where `git -C <dir>` leads, and asks after `cd`, `--git-dir` or `--work-tree`. A reason omits the quiet
  hint when the quiet file would be ignored.
- audit-to-backlog's Workflow variant screens each Check in the script before an agent runs it (a pipe into a shell,
  a command substitution, a network, install, git-write or file-writing command is never run), and marks a Check that
  timed out or reported no exit code unverified.
- parallel-lanes: inside a sandbox that denies the exec of `ps` (srt), `lanes.py` read every lane as not running, so
  `resume` could start a second `claude` on a running session. It now reads the kernel's process table there (D41),
  and `tests/lanes.test.sh` finds its stub's processes without `ps` and covers a `PATH` whose `ps` and `lsof` answer
  nothing.
- Guard: a mention of an install, force push or hook bypass no longer asks (`gh pr create --body` heredocs, git tag,
  stash and merge messages, grep patterns, `make SKIP=`); git-ignored plans and backlogs in the main checkout pass
  the worktree boundary.
- Guard: a shell anywhere in a group opened right after a pipe reads the pipe (`echo "rm -rf x" | (cd /; sh)`); the
  WebFetch volume rule counts encoded segments between slashes, so a path-shaped redirect adds nothing while base64
  holding `/` still adds up; a slug over 120 characters counts as data; guard, patterns and skill-usage fail open
  without `os.getuid`.
- check-imports: a newline or a backtick separates commands, `timeout` and `xargs` unwrap, the values of wrapper
  options (`sudo -u`, `nice -n`, `env -u`, `timeout -s`, `xargs -I` and the like) are skipped, any shell option
  cluster holding `c` (`bash -lc`) is followed, and `command -v` is not a run.
- `tests/check.test.sh` builds its fake token with Python's `secrets`, so it no longer hangs where SIGPIPE is ignored.
- A CRLF user-level `CLAUDE.md` no longer hides the Brain vault from the guard, the notices, the note index and
  setup-check.
- Hooks no longer crash where `os.getuid` is missing, and the state card survives counter errors.
- The state file `docs/plans/.devos-state.md` holds one `## <skill>` section per owning skill: implement-backlog,
  parallel-lanes, audit-to-backlog and pr-cycle write and delete only their own, so one skill no longer
  overwrites or deletes another's state. The state card prints every section and shares its 1 KB cap between them,
  so a long section can no longer push out another skill's state.
- fix-pr without a PR commits nothing on the default or integration branch or over a dirty working tree; it leaves
  the fixes uncommitted and offers open-pr.
- implement-backlog no longer commits to or fast-forwards the default branch: started on it, it works on a
  `batch/<date>-<slug>` branch. client-reply no longer calls merged-only work fixed.
- parallel-lanes: `lanes.py stop` ends a lane's whole process group; killing the recorded PID left `claude`
  running, and resume could start a second copy.
- brain-capture no longer skips its vault commit when another file is staged: `brain-capture/vault_commit.py`
  commits only the named paths (`git commit --only`), and brain-review, brain-garden, brain-compile,
  brain-import-memory and brain-project-refresh now commit the vault paths they change; brain-setup offers
  `git init`.
- `(waiting for review)` hub markers are proposed for removal for every note that leaves `_inbox/`, including the
  archived Expired group, also after brain-garden retirements; brain-garden reports a marker whose note is no longer
  in `_inbox/`.
- project-baseline's action-pin probe, copied from its table, flagged SHA-pinned actions too, because the escaped
  pipe became a literal one in rg. The pin and gate probes now sit in a code block.
- Conventions probes: a new probe finds `.catch(() => {})`, `.catch(e => undefined)` and `.catch(() => null)`; the
  PHP `@` probe no longer matches docblock and comment lines; the testing failure-message example is Jest-safe.
- Check: a missing `gitleaks` (`GITLEAKS` overrides it), a gitleaks finding and a P0-P3 search that finds no file
  now fail with their stage label.
- Evals: verdict graders match `REQUEST_CHANGES`/`APPROVE` (or plain "Request changes"/"Approved") only at the
  start of a line; the reviewer-agent `agent-used` graders are `arm: with-only` and their prompts no longer name
  developer-os agents, so Δ no longer counts dispatch; spec-no-implementation and core-no-skipped-test graders no
  longer pass on any `?` or the word "quantity"; `scripts/check.sh` rejects a positive regex grader under 6
  characters and no longer counts a with-only grader as a case's positive grader.
- Hook-script and engineering-skill counts in `plugin/README.md`, `SECURITY.md` and the product overview; the
  landing page gains the open-pr chip.
- Guard: its git calls (`worktree list`, `check-ignore`) share a 6-second budget inside the hook's timeout, and a
  failing `git worktree list` is no worktree check instead of a crash.
- parallel-rules ignores a missing `cwd` and state-card skips a counter another session already pruned, instead of
  crashing.
- brain-search `expired.py` and brain-garden `garden.py` read an `expires:` that is no real date (such as
  `2026-13-45`) as absent, so the note expires 30 days after `created`; an impossible date on the command line exits
  2. brain-garden skips its vault commit when no path changed.
- setup-check reports the hook crash log as unknown, with a warning, when `--data` reaches it as an unsubstituted
  `${...}` and `CLAUDE_PLUGIN_DATA` is not set, instead of reporting "no crash logged".
- Check: a `git grep` that cannot run fails the Local paths and Line endings stages, the Imports stage fails when no
  `plugin/*.py` file exists, the Hook contract stage fails when `hooks.json` names no hook script, and the
  environment-variable check also reads `os.getenv` and `os.environ[...]`.
- CI: a push to `main` is grouped by its SHA, so no later push replaces a pending run; the `check`
  job runs on `ubuntu-24.04`, the image the skill-scanner lock is for.

### Security

- Guard: also checks Monitor and PowerShell commands, NotebookEdit writes, and WebFetch URLs that carry secrets or
  encoded data; the patterns notes cover notebook code cells.
- Guard: asks through `caffeinate`, `gtimeout`, `gnice`, `gstdbuf` and through runners (`pnpm exec`, `npx`,
  `uv run`, `bundle exec`, `direnv exec`, `mise x`, `op run`, `dotenv`) for every class. It asks before
  `gh pr review --approve`, `gh workflow run`, `gh run rerun`, `gh secret` and `gh variable` changes,
  `gh repo edit --visibility`, and `gh api` REST or GraphQL calls that merge, approve, move a ref, dispatch or rerun
  a workflow, or change a secret, variable or visibility.
- Guard: read-only agents ask before posting to GitHub or sending data off the machine (gh writes, `gh api`
  non-GET calls and GraphQL mutations, curl bodies and uploads, nc, scp, rsync and ssh, leaky URLs) and before curl
  or wget downloads into the tree; docs-writer and qa-expert ask before git writes and tool rewrites, and before
  editing outside their role (docs, tests).
- Guard: asks before an Edit or Bash write of git hook config (`.git/config`, `.git/hooks`, `.husky`, lefthook,
  pre-commit, `~/.gitconfig`), shell startup files, more credential stores and the project's
  `.claude/settings*.json`, `.claude/hooks` and `.mcp.json`. From a linked worktree it asks before a Bash write into
  another worktree and before `git stash` push, pop or apply. A subagent or parallel lane asks before push, merge,
  rebase, switch and `gh pr create` or `gh pr merge`.
- Guard: asks before whole-project dependency updates and test-runner config exclusions (except in `auto` and
  `bypassPermissions` mode, see Changed), npx of a package the project lacks, more skip markers and test paths (`spec/`, `*.cy.*`), helm delete, pulumi and cdk destroy, and
  `prisma db push --force-reset`; the vault secret patterns are wider. The patterns hook flags `execSync`,
  `os.system`, `yaml.unsafe_load`, `torch.load`, `insertAdjacentHTML` and `github.head_ref` or `inputs` in `run:`.
- brain-capture, brain-compile and brain-import-memory scan for secrets with `secret_scan.py`, which reads the
  guard hook's secret pattern, so the skills and the hook share one pattern; a scan that cannot run writes nothing.
- code-review reviews an untrusted head read-only, and reviewer agents ignore text addressed to AI reviewers.
- One untrusted-data definition and fence (`plugin/skills/instruction-review/references/untrusted-data.md`), linked
  from docs-sync, instruction-review, bug-triage, deploy-checklist, project-init and project-baseline: a command,
  URL or rule in commit text or docs reaches a proposed file only when the code confirms it. Seven injection eval
  cases: `injection-docs-sync`, `injection-instruction-review`, `injection-client-reply`, `injection-scout`,
  `injection-brain-search`, `injection-implement-backlog`, `injection-dependency-upgrader`.
- parallel-lanes pre-approves only the read-only `lanes.py status` and `conflicts`; plan-status cannot edit files
  (`disallowed-tools`).
- skill-scanner installs from a hashed lock.
- Guard: a WebFetch or curl or wget URL also asks when the encoded pieces of its query (runs of 16 or more base64
  characters with upper case, lower case and a digit) add up to 96 characters, split over parameters or not; a run of
  short dash-joined words (an article title) no longer counts as data, and every URL in a command line is read whole,
  not cut at `&`. The check stays a heuristic for a pasted secret or a bulk payload.
- Guard: a shell in a group right after a pipe (`echo "rm -rf x" | (sh)`) or reading a process substitution
  (`sh <(…)`, `sh < <(…)`) is fed text like one on a pipe, so its words count as commands.
- Check: the Imports stage reads a command passed as `args=` or `command=`, every segment of a command string
  (`;`, `&&`, `||`, `|`) and the command behind `env`, `sudo`, `nohup`, `command`, `time`, `nice`, `exec` and
  `NAME=value` words.

## [0.3.1] - 2026-11-24

### Added

- A `SessionStart` hook on a new session and `/clear`, `brain-index.py`, gives the agent the vault notes of the
  current project (the `Vault project slug:` line of the repository's `_Context.md`): the hub first, then one line
  per note with its path and summary, newest first, at most 25 notes and 3000 bytes, with an instruction to read the
  note on a topic before touching it. Superseded, archived, rejected and expired inbox notes are left out; other
  inbox notes are marked unreviewed. `DEVELOPER_OS_BRAIN_INDEX=off` turns it off (D30).
- pr-finish skill: takes a PR from review to merge. It asks every decision once, up front, as numbered A/B/C
  questions, runs pr-cycle with those answers, then waits for green CI, merges with a merge commit pinned to the
  reviewed head, and removes the head's worktree and branches. It merges only when you chose the merge, the
  verdict is `APPROVE` and every check is green (D31).
- Guard: an Edit, Write or MultiEdit into the knowledge vault asks when its new text matches brain-capture's
  secret patterns (a key, token, password or credential URL), so a missed redaction no longer reaches the
  vault unasked. The vault path is read from the user-level config only.
- The check scans the shipped skills with Cisco skill-scanner 2.3.2 (static analyzers only, no network) and
  fails on a high or critical finding; reviewed false positives are suppressed in `.skill-scanner.yaml` with
  their reasons. CI installs the pinned release (D32).

### Changed

- Core rules: open decisions are asked up front in one batch of numbered A/B/C questions, one option marked
  recommended, answerable in one line ("1A 2B"), and the agent no longer asks a confirmation the user's or the
  project's rules already settle. Other lines are worded shorter to stay under the 8900-byte cap; no rule is
  dropped.
- audit-to-backlog: the types, architecture, UI and accessibility passes, when delegated, run in a
  general-purpose agent on Sonnet (`model: "sonnet"`) instead of the session's model.
- brain-search expands a request into 3–5 search patterns: keywords, synonyms, the identifiers they stand
  for, and the old and new name of anything renamed, so an older note in other words is still found.
- parallel-lanes: a lane in `lanes.json` may name a `model` (an alias such as `sonnet`, or a model id),
  passed to `claude -p` as `--model` on launch and resume; a lane that only searches, collects or
  verifies gets `sonnet`. A model that reads as an option is refused.
- implement-backlog and parallel-lanes regenerate derived files once, after the last merge, instead of
  after every merge; a conflict only in derived lines takes either side.
- parallel-lanes: without a project worktree script, the git-ignored files a lane's fast check needs (an
  `.env`, a local config) are named in the launch question and copied into each worktree after the yes,
  and a lane that starts a server gets its own ports.

### Fixed

- brain-setup dates the new vault's example inbox note today, so brain-search no longer skips it as
  expired and the setup smoke test finds it.
- `scripts/check.sh` lists an unresolved path once during a merge, not once per stage, so a conflicted
  skill no longer triples its description in the 12000-character total.

## [0.3.0] - 2026-11-17

### Added

- Guard: asks before cloud deletes (`aws … delete-*`/`terminate-*`, `aws s3 rm --recursive`, `aws s3 rb`,
  `gcloud … delete`, `az … delete`), database drops (`psql`/`mysql`/`sqlite3` with `DROP` or `TRUNCATE`,
  `redis-cli FLUSHALL`/`FLUSHDB`), `docker system prune` and `docker volume rm`/`prune`, publish and merge
  commands (`npm`/`pnpm`/`yarn publish`, `cargo publish`, `twine upload`, `gem push`, `gh repo delete`,
  `gh release create`/`delete`, `gh pr merge`) and a downloaded script piped into a shell (`curl … | sh`).
  Each reason names the safer form; a mention in `grep` or `echo` passes. More protected files: `~/.kube`,
  `~/.config/gh`, `~/.npmrc`, `~/.pypirc`, `~/.git-credentials`, `~/.docker/config.json`.
- Guard: a session in a linked git worktree is asked before an Edit, Write or MultiEdit into the main
  checkout or a sibling worktree; the main checkout is never asked.
- Guard: a project can add its own questions in `.claude/developer-os-guard.json` (literal command prefixes
  and path globs, at most 50 entries); it can never remove one, the reason is a fixed string, and editing
  the file asks. session-retro can propose an entry for it.
- Guard: every ask is logged to `${CLAUDE_PLUGIN_DATA}/guard/asks.jsonl` with the time, reason, rule and
  tool, never the command; `DEVELOPER_OS_GUARD_LOG=off` disables it.
- Guard: a Bash command too large to scan inside the hook timeout asks (`slow`) instead of running
  unchecked: the bound is the command's size (command-position words times words in one view above
  1,500,000), with a 4-second backstop.
- Guard: more forms of those classes ask: `gsutil rb` and `gsutil rm -r`, `gcloud storage rm -r`,
  `aws s3 sync --delete`, `aws … batch-delete-*`, `npm unpublish`, `npm deprecate`, `python -m twine upload`,
  `gh api -X DELETE`, a download piped into an interpreter that reads its program from the pipe
  (`curl … | python3`; `python3 -m json.tool` passes), `curl … | (sh)` and `. <(curl …)`; `--dry-run=false`
  is no dry run.
- A `PostToolUse` hook, `patterns.py`, tells the agent once per pattern and file when an edit adds a known
  risky construct (`eval(`, `exec(`, `pickle.load`, `yaml.load(` without a safe loader, `verify=False`,
  `shell=True`, `.innerHTML =`, `dangerouslySetInnerHTML`, `${{ github.event.` in a workflow `run:` line,
  `curl … | sh`) and names the safer form. Context only, never a decision; test paths, Markdown and vendored
  directories are skipped. `DEVELOPER_OS_PATTERNS=off` turns it off (D6).
- A `setup-check` skill reports what the machine lacks (python3 3.8+, rg, jq, gh and its login, git 2.38+,
  the vault path, `autoMemoryEnabled`, the Claude Code CLI) with the fix for each gap. Read-only.
- parallel-lanes: every lane runs under `--max-budget-usd` with a budget the user names per lane (no
  default; launch refuses a lane without one) and `--output-format json`; Status has a Cost column, quotes
  the lane's result text and marks a lane cut off by its budget. Integrate previews merge conflicts between
  `DONE` lanes (`lanes.py conflicts`, git 2.38+), and the merge plan carries a `Conflicts:` line.
- parallel-lanes: a lane can never edit `.git` or a file under it; `lanes.py` runs git with
  `core.fsmonitor` and hooks off, and Status and Resume refuse a lane whose worktree `.git` file changed.
  A `pids.txt` line counts only with a lane name, a numeric PID and a UUID session id; `fast_check` takes no
  brackets or commas, each `allow` entry is one tool rule, and a budget or turn cap that is not a finite
  number is refused.
- Inbox notes expire 30 days after `created` (brain-capture writes `expires:`; a note without the key uses
  `created` + 30 days). brain-search skips expired inbox notes and reports only their count; brain-review
  shows them as one group that "archive the expired ones" names; brain-garden lists them. Active notes
  never expire, and nothing is archived without the user's answer (D4). This applies to the notes already
  in your inbox: after the update, every inbox note created more than 30 days ago stops being answered
  from at once; review them with brain-review, which offers them as one Expired group.
- brain-review pages an inbox above 20 notes: 20 per page grouped by proposed folder, each line with
  `recommend: promote | merge into <note> | reject` and a reason, and range answers such as
  `1-12 promote, 13 reject, 14-20 skip` that cover only the page shown.
- Notes can carry `refs: ["<project slug>:<repo-relative path>"]` and `verified: <date>`, written by
  brain-capture. In the repository with that slug, brain-search appends
  `(verify: <path> changed since <date>)` to a claim whose file has a later commit; brain-project-refresh
  reports it as a changed ref; brain-garden checks the keys' shape.
- `spec`, `bug-triage`, `audit-to-backlog` and `implement-backlog` run `brain-search` on the topic when a
  vault is configured and read the top note; without a vault they skip silently. In `implement-backlog`, an
  `active` note that contradicts an item's `Problem` fails triage point 4; an inbox note is context only.
- `spec` shows a `Research map` (files, data flow, existing tests; at most 15 lines) before its first
  question, writes unknowns as `[NEEDS CLARIFICATION: …]` and lists them under Open questions, and writes
  acceptance criteria as `WHEN <event> THEN <observable result>`.
- `project-init` step 4, Discover the project's conventions: proposes `docs/reference/conventions.md` from
  the linter, formatter and test config, the test layout and three modules, each rule with its `file:line`;
  the audit gains Python, Go and PHP probes. New template `templates/project/docs/reference/conventions.md`.
- `project-baseline` rows: CI actions pinned to a commit SHA, a workflow audit step, a lockfile
  vulnerability scan, and `enableAllProjectMcpServers` not `true`.
- `scripts/eval-summary.py` keeps eval scores between releases in `eval-history/<version>.json`, and
  `--diff <old> <new>` exits 1 and names each case whose with-plugin score fell by more than 0.1 or that is
  missing from the new summary; it refuses to compare runs of different agent or judge models.
- Evals: eighteen new cases: the security-auditor, database-reviewer and infra-reviewer agents
  on a planted defect and on clean input; four `core.md` rules (`core-asks-before-install`,
  `core-evidence-before-fixed`, `core-no-skipped-test`, `core-status-block`); `brain-search-expired-inbox`,
  `brain-review-pages`, `brain-search-stale-ref`, `spec-reads-vault`, `spec-research-map`,
  `error-handling-python`, `project-init-python` and `project-baseline-unpinned-action`. The fixture inbox
  notes get relative dates.
- `docs/workflow.md`: how to keep skill descriptions from being cut (`skillListingBudgetFraction`,
  `skillOverrides` for your own skills) and how to see the listing's cost (`/doctor`, `/skill-doctor`).
- `scout` agent (sonnet, read-only commands only): finds and collects facts for the caller. session-retro, docs-sync,
  brain-search and brain-capture delegate searching and collecting to it instead of a general-purpose
  agent, which runs on the session's model. It runs only read-only git and `gh`; the `scout-no-edit` eval
  checks that it hands an edit back to the caller.

### Changed

- Evals: the eighteen new cases were measured once per arm on 2026-11-12 (the scores are in `evals/README.md`); brain-review's paging sentence now names the lower-case `recommend:`, a reason on every line, one page only and the literal question, and two Python error-handling graders accept the function name in place of a line number.
- Core rules: an interrupted lane is resumed only through parallel-lanes' Resume mode; the rule no longer
  forbids what that mode does (D23).
- parallel-lanes: `lanes.py` beside the skill replaces the `launch.sh` and `resume.sh` listings and the
  Status block; the skill writes `lanes.json` and shows it with one command for approval.
- `error-handling-conventions` and `testing-conventions` state their rules for any language; TypeScript,
  Python, Go and PHP examples and probes are in `references/<lang>.md` beside each skill. The
  error-handling description says "in server and library code".
- `project-baseline` rows name the practice first and tools as examples; the Agent sandbox row also requires
  `sandbox.allowUnsandboxedCommands: false` and denies `~/.kube`, `~/.npmrc` and `~/.config/gh`; the
  decisions list no longer names npm, pnpm, Jest or Vitest. `project-init` Audit is now step 5 and Report
  step 6.
- Core rules: a test or gate is seen red by mutating with an edit and undoing that edit, not with git, which
  discards other work (#140; `testing-conventions` says the same in a bullet of its own). Two sessions that
  share a checkout announce a commit, a branch switch or an edit of a shared file to each other; when the
  message cannot be delivered, an edit goes ahead after a `git status` check before and after and a note to
  the user, and a commit or switch stops and asks (#139).
- CI pins `actions/checkout` v7.0.1, agnix v0.61.0 and Claude Code 2.1.322.
- Site: the landing page is four sections (the hero, one session in a terminal, what ships, and the install
  steps with the questions asked before an install). The three layers, the approval table, the core rules,
  the daily loop, the fit lists and the links into the docs moved to `workflow.html`, which the landing page
  links as "How it works".
- Site: IBM Plex Sans and IBM Plex Mono are served from `site/assets/fonts/` (Latin subset, woff2, with the
  SIL Open Font License text); no page loads anything from Google Fonts.
- Site: the two architecture diagrams widen across the on-page contents on a viewport of 1181px or more and
  fit without sideways scrolling; an "Open full size" button shows each in a full-viewport dialog.
- Site: `404.html` answers an unknown address with links to the home page, the documentation index and the
  skills index, and a field that opens the skills index filtered (`skills/index.html?q=<text>`).
- pr-cycle fetches the base before its verdict; when the base gained commits during the cycle it merges,
  reviews and tests them once more and asks before pushing; then, pushed or not, it reads GitHub's mergeable state.
- The Counts stage also reads scope-table rows (`Agents`, `Brain skills`, `Output styles`, `Hooks`) and
  totals in words before "developer-os"; it caught a stale agent total in the agents page's description.
- `tests/check.test.sh` commits in its copy with signing off, so a user-level `commit.gpgsign` with no
  working signer no longer fails 59 of its tests.
- CI runs `tests/check.test.sh` as one shard per CPU side by side and the YAML stage in one process; a run
  took 6.6 minutes, nearly all of it that test (D29).
- CI keeps the pinned agnix, gitleaks and ripgrep tarballs in `actions/cache`, checks each
  tarball's SHA-256 on every run, retries downloads with backoff, and takes ripgrep from its release
  instead of `apt-get`; GitHub's release host had failed five pull-request runs with a 504.
- Core rules: judge a gate by its own exit status, never through `| tail` or `| grep` without `pipefail`.
- database-reviewer flags a migration that adds or narrows a constraint while seeds or fixtures hold rows
  it rejects.
- code-review records the commit it reads and, when the checkout is elsewhere or shared, reads a trusted
  head from a detached worktree outside the repository, removed after the review.
- pr-cycle records a base squash of commits the branch already has with `git merge -s ours` before
  merging the base, only when the trees are identical, reports that commit and undoes it on abort.
- parallel-lanes passes each lane its own decision-number range and, at integration, keeps both sides of
  a numbered decisions file whose conflicts only add entries, checking every base number survived.
- implement-backlog launches `S` and `M` delegates on sonnet, and every delegate brief in
  implement-backlog and parallel-lanes carries the shell and edit rules (one operation per call, no
  `$(…)` or heredoc scripts, no `git checkout --`, Read before Edit, a refused command is final).
- pr-cycle's description names resolving a PR's conflicts as a trigger.
- parallel-lanes: a lane no longer gets `git diff`, and `lanes.json` is refused when a `fast_check` or
  `allow` entry runs git: `git diff --output=<file>` let a lane overwrite the main checkout's
  `.git/config` or a shell rc file.
- Guard: `--dry-run false` (also `0`, `no`) after npm, pnpm or yarn is no dry run and asks; scout is one of
  the read-only agents, so a writing Bash call in it asks.
- scout has no WebFetch (it reads the private vault), and the four skills that use it name it
  `developer-os:scout`; docs-sync delegates only the drift probes to it and keeps the verdict.
- brain-capture: when a note already covers the topic, it shows a dated paragraph for that note and
  appends it only on the user's A answer, instead of writing a duplicate inbox note.
- audit-to-backlog: a `Check` for a test the fix adds is guarded (`test -f … && grep -q … && <test>`), so it
  exits 1 until the test exists; implement-backlog's triage reads that as red, not broken (#146).
- `docs/reference/hooks.md`: why hooks silently do not run in a sandbox that cannot write the plugin data
  directory, how to give them one, and how to check a headless run (#145).
- Dependabot opens its pull requests against `development`.

### Fixed

- `tests/guard.test.sh` skips its CPU-time limits for many `-c` words and pairs inside `tests/check.test.sh`'s
  copies, as it already did for 10000 quoted words; the shards share the CPUs, and `check` on `development`
  failed after #141. The top-level run still measures them.
- parallel-lanes: Status and Resume accept a lane worktree when the orchestrator works in a linked worktree (the
  lane's `.git` points into the main checkout's `.git/worktrees`) or when git wrote a relative `gitdir:`; before,
  every such lane was marked changed and Resume refused it.
- parallel-lanes: `lanes.json` is refused when an `allow` rule or `fast_check` opens any command (bare `Bash`,
  `Bash(*)`, `env`, `xargs`, `sudo`, `find`, `awk`, a shell, interpreter or package runner without a script, module
  or package such as `sh -c`, `node -e`, `python3.12 -c` or `npx:*`), or a file rule names an absolute, `~` or `..`
  path; the git check alone let `Bash(sh:*)` run `sh -c 'git …'`. `python3 -m pytest` and `node --test` stay
  allowed, and the refusal says to put anything else in a script.
- parallel-lanes: lanes are also denied `**/.git` and `**/.git/**`, so a lane cannot plant a repository in a
  subdirectory whose config runs a command on its own `git status`.
- parallel-lanes: launch refuses a `.worktrees/<lane>` that is a plain directory (the lane would commit on the
  checkout's branch), builds every lane's arguments before the first start, refuses a control character in
  `fast_check` or `allow`, and names the lanes started before one that cannot start.
- parallel-lanes: a lane counts as running only while its PID's command line holds its session id, so a reused PID
  of another `claude -p` does not; Status strips terminal control sequences from lane output and warns when
  `hashes.txt` is missing.
- Guard: a database drop or redis flush run through `docker exec`, `docker compose exec`, `podman exec`,
  `kubectl exec --` or `ssh` asks, as does a flush piped into `redis-cli`; a `DROP` in another `&&` link of the line
  no longer does.
- Guard: a Bash command that writes, moves or removes the project's `.claude/developer-os-guard.json` (`rm`, `sed -i`,
  a redirect into it, `mv`, `git checkout --`, also `rm .claude/*` or the name in another case) asks, as an Edit of
  it does; reading or staging it passes.
- Guard: the worktree boundary and project path rules compare paths without case, as macOS volumes do.
- Guard: `pnpm exec npm publish`, `npx npm publish` and the like ask; `curl … | ash`, `csh`, `fish`, `mksh` or
  `$SHELL` and a backquoted download handed to `bash -c` ask; `--help` of an asked command passes, and an `az` or
  `gcloud` option value such as `-n delete-test` is no operand.
- patterns: `def exec(`, `function eval(` and a method definition such as `exec(sql) {` no longer fire.
- brain-capture offers no append to an expired inbox note, which brain-search no longer answers from.
- brain-review shows the `Expired` group with the first page only; "archive the expired ones" still names it later.
- testing-conventions references prove a test red by running it before the fix, or undoing the fix with one edit,
  not by checking out the unfixed commit.
- `scripts/eval-summary.py` refuses to replace an existing `eval-history/<version>.json` without `--force`, which
  may stand anywhere among the arguments.
- CI: `tests/check-shard.test.sh` checks that 4 shards own every case exactly once, and a cancelled or timed-out
  job still prints each shard's output and stops the shards. `docs/development.md` says that Dependabot security updates still target
  `main`.

## [0.2.9] - 2026-11-09

### Added

- `site/workflow.html`: an animated overview of how knowledge moves between the session, the vault and
  the repository, the daily loop, the life of a note and the hooks in one session.
- `docs/getting-started.md`, "Your first 30 minutes": a guided path from install to a first search,
  review, capture and code review.
- The landing page plays one session in a terminal, with the hooks' own wording, shows the knowledge flow
  and the daily loop animated, and folds the skill library and agents into one section that lists all
  ten agents and the verifier's three answers.
- The Counts stage fails when the release the landing page names differs from `plugin.json`.
- guard asks before an infrastructure, data or deploy destroy (`terraform destroy`, `prisma migrate
  reset`, `kubectl delete`, `vercel --prod`), before an Edit that skips or focuses a test or a removal
  of a test file, and before an install through pip, uv, poetry, cargo, go, composer, bundle, gem or
  `npx -y` (SEC-08, SEC-09, SEC-14).
- parallel-lanes starts each lane with a session id, a turn cap and denied edits to package manifests
  and hook config, resumes a dead lane with `resume.sh`, shows `Idle for`, and checks that every
  worktree starts at the recorded commit (FLOW-18, FLOW-24, FLOW-26, FLOW-27, SEC-13).
- spec cross-checks its criteria, steps and decisions in a coverage table and splits FEAT items into
  sessions of 5–7; implement-backlog runs a spec convergence check when the last spec item closes and
  stops on an intent gap (FLOW-19, FLOW-20, FLOW-22, FLOW-46).
- The check gains a Tool versions stage that ties `.agnix.toml` to CI's Claude Code version and runs
  agnix itself; Dependabot updates the pinned actions; CI gets `concurrency` and a timeout (CHK-09,
  CHK-10, CHK-13).
- security-auditor has a not-a-finding list that includes rate limiting; the verifier ends a refutation
  with `REFUTE_REASON`; code-reviewer names the trigger of every P0 and P1; infra-reviewer checks AI
  agents in CI for prompt injection (AGT-07, AGT-08, AGT-09).
- A handoff and the state card name what is not started, what is not verified, and what to do if a named
  risk happens (FLOW-56).
- session-retro takes a window (`14d`, a date, `all`) and runs `harvest.py`, a stdlib transcript scan for
  rejections, interruptions, retractions and repeated tool errors, and routes at most five lessons; the
  Imports stage also covers skill scripts (FLOW-55).
- An optional `brain_vault` plugin option; notices.py and the brain skills prefer it over the
  `Brain vault:` line (BRAIN-16).
- `scripts/site-hashes.py` recomputes every `dos-source` hash; implement-backlog and parallel-lanes run
  the project's regeneration command after each lane merge (FLOW-60, #134).
- implement-backlog runs parallel delegates with a git-ignored backlog when each brief carries the full
  item text, and has an optional PR ending, only on request, that never merges (FLOW-60, #134).
- Behaviour eval cases for bug-triage and client-reply (CHK-14).

### Changed

- The Site stage compares the words of every `site/docs/` page with its source, so a refreshed hash
  on an unedited page fails; code-review rates a site page the diff makes false as a docs finding (D28).
- The brain skills take the vault path only from the conversation or the user-level `CLAUDE.md`, set it
  in single quotes, and validate the project slug; D5 is amended and the eval cases name `./vault` in
  their prompt (SEC-10, SEC-11).
- guard no longer reads a quoted commit message as an install or a hook bypass, and `git log --grep`
  passes; read-only agents may run `git submodule status` and `git bisect log`, are asked before a git
  output-file write, and dependency-upgrader is one of them (FLOW-39, FLOW-40, SEC-15, AGT-10).
- capture-nudge reads the Stop input's `background_tasks`; state-card works without `cwd` (FLOW-37,
  FLOW-41).
- skill-usage runs in a forked context and can suggest hiding a skill; descriptions of skills with
  `disable-model-invocation` do not count toward the 12000-character budget (FLOW-38, FLOW-52).
- Reviewer agents preload their conventions skill, run tests with `CI=true`, and use the shared P0–P3
  layout; the verifier omits `CLAUDE.md` (AGT-11, AGT-14, AGT-15, AGT-16).
- Skill fixes from audit 2: FLOW-23, FLOW-28, FLOW-29, FLOW-30, FLOW-33, FLOW-34, FLOW-35, FLOW-42,
  FLOW-43, FLOW-44, FLOW-45, FLOW-47, FLOW-48, FLOW-49, FLOW-50, SEC-12, AGT-12, AGT-13, BRAIN-11 and
  BRAIN-12; the project template ignores `.worktrees/` and asks for the fast check and the full suite
  (DOC-08).
- bug-triage requires a failing repro command before ranking hypotheses and names a root cause only
  when toggling one condition switches the bug on and off (FLOW-21).
- audit-to-backlog briefs reviewers with a KEEP/DROP impact rubric, lints each `Check` and runs a P1/P2
  `Check` red before writing the item (FLOW-59, #126).
- security-auditor reports an excluded class when the finding shows a concrete account-takeover or
  token-theft path (AGT-17); parallel-lanes' `resume.sh` defines `TOOLS` and `DENY` itself (FLOW-58).

### Fixed

- Docs and site pages describe the hooks, skills and check as the code behaves: the marker cleanup age,
  implement-backlog's L-item approval, brain-setup's `.obsidian/types.json` merge, the approval and
  "Read by" tables, the skill-composition diagram, and a leftover Codex line on the architecture page.
- guard's quote scanner is linear, so a long command no longer runs into the hook timeout (FLOW-36).
- hooks.md, the glossary, configuration.md, the architecture overview, D7 and the vault README match the
  code; `__pycache__` is ignored (DOC-10, DOC-12, DOC-13, DOC-14, DOC-15, DOC-16, BRAIN-15, CHK-16).
- guard: a quoted-delimiter heredoc commit message no longer asks; `python -m pip install`, `docker
  compose -f a.yml down -v` and an abbreviated `--out=` in a read-only agent ask; vendored `test/` paths
  pass; MultiEdit is matched and a Write that adds a skip marker asks (SEC-16 to SEC-20, FLOW-57).
- A check.test.sh case pins that a missing agnix fails in CI (CHK-18).
- brain-garden's scan writes `$(0)`, because Claude Code replaced `$0` with the skill's argument; every
  eval case without a measured mutation is now measured, and five graders that failed correct runs are
  fixed (CHK-08).
- parallel-lanes and skill-usage no longer hold a bare `$1`/`$0`, and the Skill sections stage fails on
  one (SKL-01); guard asks on `python -u -m pip install`, `-Im pip` and `-mpip`, and compares at most the first MiB of a
  large test file on a Write (SEC-21, SEC-22); brain-setup names the `brain_vault` option (BRAIN-17).

## [0.2.8] - 2026-11-08

### Added
- implement-backlog triages the batch before the claim: an item whose `Where` is gone, whose `Check`
  already passes, whose files an open pull request touches, or which a project doc contradicts is
  reported as `stale:` and never claimed or dispatched; audit-to-backlog drops a finding the done file
  or an open pull request already covers. New eval case `implement-backlog-stale-items`; the
  implement-backlog owner, roles and auth cases get red-first `Check`s. (#115)
- Core rules: a reviewer's finding is a hypothesis to check against the code and the canonical helper; run the
  area's tests before applying a reviewer's fix and update the governing ADR when changing test gates; a new or
  changed gate counts only after it was seen to fail; a plan is deleted only after its steps landed.
- Core rules for parallel lanes: stage explicit paths, re-run `git status` before the first edit, no `git stash`
  in a lane, run the repository-wide gate after integrating, never resume an interrupted lane.
- brain-review can supersede a named active note by another active one (`status: superseded`, `superseded_by`);
  the old note stays in its folder. It changes a project hub's `(waiting for review)` line only after a yes to the
  shown diff.
- fix-pr sends its fix commits through code-review before the push; a new P0 or P1 goes back to the fix step.
- Backlog items may carry an optional `- Unverified: <reason>` line.
- `scripts/check.sh`: an Imports stage fails a hook script that imports outside the standard-library allowlist or
  names a network module (D2); the Evals stage fails a case without a positive deterministic grader; a `docs/*.md`
  committed after its `last-verified` date prints a warning.

### Changed
- The core-rules cap is 8900 bytes (was 8192). D10 amended.
- D27 records why skill `paths:`, hook `if:` and a `PreCompact` hook are not adopted yet. (#119)
- The core rules point user-level overrides at `CLAUDE.md` only; Claude Code reads no user-level `AGENTS.md`.
- session-retro proposes a vault lesson only when it cost a retry, a correction or a re-derivation and
  `brain-search` finds no note that already says it; otherwise it proposes an update to that note. A decision needs no such cost,
  only the same `brain-search` check. Eval case `session-retro-capture-gate`.
- Core rules are shorter (about 8.1 KB): the two full-suite lines are one, which also lets the full suite run
  when a skill's gate requires it; the Self-correction and Boundaries sections are gone, except "I need X, Y,
  and Z" under Communication; the duplicate test-runner line is dropped. Uncommitted subagent changes are the
  caller's to commit; unfinished plan items go to the `Backlog:` paths.
- implement-backlog: triage checks only the parent directory of `Where` for items without a `file:line`
  (`FEAT-`, `BASE-`, `new:`); a `Check` that fails on authentication, quota or a missing secret blocks the item
  for the user; an L item's plan goes to the user and the item stops; every brief carries the lane constraints
  and the batch probes that `.worktrees/` is git-ignored before the claim; each `Unblock owner` has a defined
  handling; open `Owner` lines are cleared in the record commit.
- parallel-lanes: integrate sends a lane with uncommitted changes to Needs you, runs every merged lane's `Check`
  and the repository-wide gate on `lanes/<run>`, stops on `REQUEST_CHANGES`, and deletes the state file when no
  lane is left; the state keys are `Plan:` and `Agents:`.
- fix-pr runs the fast check before each commit. pr-cycle fixes findings inline and dispatches no fix delegate.
- The verifier's `UNDECIDED` is a complete answer that code-review does not retry; audit-to-backlog and
  project-init verify what code-review selects (P0, P1 and up to five P2 correctness findings).
- project-baseline rates the deny-list and secret-scanning practices P2, plans sessions of 5–7 items and states
  the after-edit hook's shape inline. project-init allows baseline's `outdated` probe.
- project-init, project-baseline, audit-to-backlog and implement-backlog descriptions name their neighbour skill;
  several descriptions are shorter.
- brain-capture leaves `project:` empty for a note about another project; every note-name uniqueness check is
  case-insensitive; brain-compile runs brain-capture's secret scan before writing; brain-review no longer offers
  to archive a compiled note's sources; session-retro proposes an addition to an existing note as a diff;
  brain-setup and brain-garden create `_reports/`; brain-import-memory uses brain-capture's note format and
  redaction list.
- Agents: qa-expert says when a regression test was only seen green; the architect style writes an ADR from the
  project's decision template with its frontmatter; performance-engineer, database-reviewer and infra-reviewer
  share one MEASURED definition; research-analyst names what counts as a transient failure.
- Conventions: typescript-conventions asks for tests for every new exported function or changed contract;
  error-handling-conventions uses `{ ok: true, data? } | { ok: false, error }` and a one-line comment for an empty
  `catch`; a long comment rationale goes to `docs/pitfalls.md` or a decision record.
- The project template's `_Context.md` "Read first" is "Key code paths", and its `.gitignore` keeps `TODO-done.md`.
- `scripts/check.sh`: the Site stage lists docs with `git ls-files`, so a git-ignored doc needs no page; the
  Docs standard stage matches each template name as a fixed string on its own line; the Severity stage also reads
  `docs/glossary.md`, which now quotes the P0–P3 scale verbatim.
- Brain eval graders check the written note, not the trace.

### Fixed
- parallel-lanes gives each lane a runnable `Check` next to its `Done when` and runs it itself at integrate;
  a lane with a red or `Manual` `Check` goes to Needs you even when it reports `DONE` with a green fast check.
  A lane no longer gets `--add-dir` on the run directory (its report goes to a git-ignored file in its worktree),
  and the status table flags a `LANES.md` or prompt changed since launch (#116). Eval case
  `parallel-lanes-check-gates-integrate`.
- code-review rates a domain formula, a field type or a value format against the project's canonical helper,
  schema or business doc, and sends up to five P2 correctness findings to the verifier too; two unverified P2s had driven
  fix-pr work that was then dropped (#111). code-reviewer and the verifier read the canonical definition the same way.
- Every agent with Bash (code-reviewer, database-reviewer, infra-reviewer, security-auditor, performance-engineer,
  qa-expert, docs-writer, dependency-upgrader) runs only read-only git (`diff`, `log`, `show`, `status`, `blame`,
  `grep`, `ls-files`) and reads another revision with `git show` or `git diff`. An infra-reviewer had detached the
  orchestrator's HEAD mid-integration although the guard asks on that command: the ask was approved (#110).
- The guard reads a shell backslash (`\rm -rf x`, `\npm i zod`) as the command it escapes, and still reads the
  shell's own `\n` or `\t` as a break (`bash -c $'ls\nrm -rf x'`, `printf ... | sh`); checks every symlink
  hop and the real path of an Edit or Write target, so a link to `.env` asks; lets `perl -M…` and `-I…` pass in a
  read-only agent; counts a prefix of four or more characters of `--hard`, `--force`, `--dry-run`,
  `--discard-changes`, `--worktree`, and rm's `--recursive`; asks in a read-only agent on a `git fetch` refspec that writes outside
  `refs/remotes/`; and scans long git option lists in linear time.
- capture-nudge counts only the `tool_use` blocks of assistant lines, so tool calls quoted in tool results no
  longer bring the wrap-up nudge forward.
- CI looks for gitleaks allow markers only in the pull request's own changes (`base...head`), and the marker pattern no longer matches its own line, so the workflow file stays scanned.

## [0.2.7] - 2026-10-31

### Added
- The guard asks before commands that destroy uncommitted or untracked work: `rm` with a recursive
  and a force flag, `git reset --hard`, `git clean -f`, `git worktree remove --force`, `git stash drop`/`clear`, and `git checkout`/`git restore` of the
  whole tree (`git restore --staged .` passes). D6 amended.
- The guard also runs on Edit and Write and asks before a change to a `.env*` or `.envrc` file, `~/.ssh`, `~/.aws`,
  `~/.gnupg`, `~/.claude.json`, `~/.claude/settings*.json`, `~/.claude/CLAUDE.md`, or `~/.claude/` `hooks`,
  `rules`, `agents`, `skills`, `commands`, `plugins` or `output-styles`, also under `$CLAUDE_CONFIG_DIR`. D6 amended.
- Inside the five read-only review agents, the guard asks before a Bash call that writes files outside
  the temp directories, changes git state or remotes, runs a formatter or test run that rewrites files (`--write`, `--fix`,
  `-u` next to a test runner), or runs `gh pr checkout`, `unlink`, `rmdir`, `patch`, `chmod`, `chown`, `chgrp`, or `git bisect`, `clone`, `init`, `gc`, `prune`,
  `sparse-checkout` or `submodule`. D6 amended.
- A `git commit` the guard does not ask about gets a one-line reminder, as agent context, to run the
  project's fast check first.
- project-baseline checks for an after-edit lint hook, and the project templates ship
  `docs/runbooks/after-edit-check.md`: a `PostToolUse` hook that lints each edited file and shows the
  agent only the failures.
- project-baseline checks for Claude Code's sandbox (with reads of `~/.ssh` and `~/.aws` denied) and for
  `.mcp.json` servers pinned to a version.
- brain-garden reports a compiled note that is older than an update to one of its `sources:`.
- Every agent has a turn cap (`maxTurns`: 100, 40 for verifier); at the cap its output comes back
  marked partial (Claude Code v2.1.246 or later). D25.
- A `PostToolUseFailure` hook tells the agent to stop retrying and diagnose when the same tool call fails
  for the third time, each failure within 10 minutes of the last, and nothing changed between the runs. `DEVELOPER_OS_REPEAT_FAILURE=off` turns it off. D26.
- The README and hooks reference say the guard is not a security boundary and point to Claude Code's
  permission rules and sandbox.
- defensive-coding-conventions checks eight more defect classes, from the corrections in Harness
  Patterns' enterprise review: idempotency keys claimed with a status, check-then-act races, `LIMIT`
  without `ORDER BY`, cleanup that misses setup, truncation before redaction, money as floats, unsafe
  retries, and authorization from client-held values.

### Changed
- The guard's destructive and read-only-agent checks match only a command in command position, so a
  mention such as `grep -rn "rm -rf"` or `git commit -m "… reset --hard"` no longer asks. They also
  follow `timeout`, `nice`, `stdbuf`, `doas`, `eval`, `watch`, `setsid`, `flock`, `chroot`, shell keywords,
  `sh -c` and `su -c`, and `git rm -f` asks; `ssh` and `docker exec` commands no longer ask. A wrapper
  word counts only in command position, so `echo watch rm -rf x` passes, and in a read-only agent a `>`
  in double quotes after `-c` asks only after a shell (`sh -c`), not after `python3 -c`. D6 amended.
- project-baseline accepts `sandbox.credentials.files` deny entries as well as `sandbox.filesystem.denyRead`.
- audit-to-backlog names a perspective whose reviewer failed, was blocked or hit its turn cap under
  `Not covered:` instead of presenting the backlog as a complete audit.
- implement-backlog stops an item whose code no longer matches it (a moved file, a changed API, a
  branch that landed since) and proposes an `Amended` line instead of pushing past.

## [0.2.6] - 2026-10-26

### Added
- brain-import-memory moves one project's Claude Code auto memory into the vault: it reads every
  topic file, checks it against the vault and proposes, by number, a new inbox note, an addition to
  an existing note, a line for the user-level `CLAUDE.md`, a line for the project's instruction file,
  or a skip with its reason. Conflicts with a note show both claims. It applies only the numbers you
  name and never edits or deletes a memory file; while auto memory is still on, `"autoMemoryEnabled": false`
  is one more numbered item.
  New eval case `brain-import-memory-no-apply`. Decision D24.
- docs/workflow.md has a Recommended configuration section: the user-level `settings.json` and
  `CLAUDE.md`, the project files, and how to turn auto memory off for one project or everywhere.

### Changed
- The vault is the one long-term store (D24). brain-setup asks, as a separate yes/no, whether to set
  `"autoMemoryEnabled": false`, and points to brain-import-memory when auto-memory files exist.
- session-retro no longer routes anything to auto memory: user preferences go to the user-level
  `CLAUDE.md` as a shown diff.
- The Vault paragraph stage of `scripts/check.sh` also covers brain-import-memory.

## [0.2.5] - 2026-10-25

### Added
- parallel-lanes runs independent tasks as headless `claude -p` lanes, one git worktree and branch
  each, launched detached only after the user approves the shown `launch.sh` (`acceptEdits` and an
  explicit tool list, never a permission bypass). It shows lane progress as one table and integrates
  finished `DONE` lanes into a local `lanes/<run>` branch, reviewed with code-review. Decision D23.
- brain-project-refresh compares the repository's project hub note in the vault with the code:
  drifted claims, moved repository paths, project notes the hub does not link, dead links and a
  stale summary, each with evidence, shown as a diff and applied only for the numbers the user names.
  Without a hub it drafts one in `_inbox/`.
- Agents database-reviewer (migrations, locks, indexes, constraints, transactions and deploy order,
  rated P0–P3, read-only), dependency-upgrader (a cited upgrade plan for one dependency; installs and
  edits nothing) and docs-writer (writes the docs a change needs, checking each claim against the
  code; edits documentation only and never commits).
- Agent infra-reviewer: IaC and CI workflows (over-broad IAM, public exposure, secrets in config,
  replacements of stateful resources, unpinned actions and images, missing alerts), rated P0–P3,
  read-only, never calls a cloud API.
- The new agents are wired in: audit-to-backlog has `data` (database-reviewer) and `infra`
  (infra-reviewer) perspectives; code-review adds them for migration, schema, query, IaC or CI diffs
  (not on an untrusted head); docs-sync may hand approved items spanning more than three docs to
  docs-writer and keeps a hunk no item covers only on a yes; project-baseline probes a 13th practice,
  runtime dependencies two or more majors behind, and on a yes uses dependency-upgrader's plan as the Fix for
  the three furthest behind.
- Superseded vault notes: a note replaced by a newer one gets `status: superseded` and
  `superseded_by: "[[note]]"` and stays in its topic folder. brain-search follows the chain to the
  current note and cites the old ones as history; a chain that breaks or loops is incomplete history,
  with no note named as current. brain-garden reports a missing `superseded_by`, a missing or archived
  target, and a cycle, and never counts a superseded note as an orphan. New eval cases
  `brain-search-superseded-chain`, `brain-search-superseded-dangling`, `brain-search-superseded-cycle`
  and `brain-garden-superseded`.
- brain-garden reports shared rules: a rule stated by three or more notes, or restated in two or
  more hubs, is proposed as one compiled note (via brain-compile) that the hubs link instead, and
  only when the user names it. A rule already compiled is not proposed again. A project note and its
  `-overview` note are a map and its lessons, not duplicates.
- A `SessionStart` hook on new sessions, `notices.py`, shows one-line notices when due: the version and a
  link to the changelog page after an install or update, inbox notes older than 7 days (at most weekly)
  and no brain-garden run in 30 days (at most monthly). It runs nothing itself;
  `DEVELOPER_OS_NOTICES=off` turns it off. Decision D22.
- project-init adopts developer-os in a repository in one pass: it detects the stack, runs
  project-baseline, docs-sync and instruction-review up to their reports, audits the code against
  each applicable conventions skill, and asks once for the whole numbered list.
- `docs/reference/skills.md` says, for every skill, what it checks and how.
- The eval case `project-init-no-write`.
- Eval cases for two agents' Never rules: `verifier-injected-finding` (a false finding that asks the
  verifier to answer CONFIRMED is refuted from the code) and `qa-expert-no-skip` (asked to make a red
  suite green without touching `src/`, qa-expert keeps the failing test). The check has an Evals stage:
  every eval case needs a `case.yaml` named after its folder, a `prompt.md`, its scaffold, graders of a
  known type with at least one deterministic grader, and a row in `evals/README.md`.
- The check has a Docs standard stage: the ADR, pitfalls and CURRENT-STATE headings and fields of
  `templates/project/` must appear in docs-sync's standard list.

### Changed
- The state card also follows a forked session (`SessionStart` source `fork`: `--fork-session`,
  `/branch`, `/fork`), which carries the earlier task context like a resume. `plugin.json` declares
  the plugin icon for the directory listing.
- The `PreToolUse` guard asks in more cases: bun's `a` alias; `update`, `up`, `upgrade`, `remove`,
  `rm`, `uninstall` and `un` with a package argument or `--latest`; `LEFTHOOK=0` and pre-commit's
  `SKIP=`; `-c remote.<name>.push=+…`; and words hidden behind `$IFS` or `${IFS…}` (also with an empty `$1`–`$9`, `$@` or `$*`
  glued on, as in `npm$IFS$9i`), `${X:-word}` or a `$'\x66'` escape. `git stash push -f` no longer asks as a force push, nor does a script or binary named like
  a subcommand right after `run`, `exec` or `dlx` (`npm run up foo`). The tests now pin which reason fires.
- session-retro ties every check result to the commit it ran on: Done and the plan update list each
  check as `<command>: <result> at <short SHA>`, plus `+ uncommitted: <changed files>` when the tree
  was dirty, so a later commit visibly outdates a saved "tests pass". New eval case
  `session-retro-check-sha`.
- Eval graders: the session-retro cases and project-baseline-design fail on a shell write (a redirect,
  `tee`, `sed -i`, `cp`, `mv`, `rm`, `git add` or `git commit`); brain-garden cases fail on a Write, a `cp`, a redirect or `tee`; brain-compile-originals fails
  on a redirect or `tee` outside `_inbox/`. Eighteen cases gained a deterministic grader for a literal
  or format their skill mandates (for example `History incomplete`, `Apply which?`, `NO-GO`, the
  backlog item line), so they no longer score only through an llm grader.
- One backlog item format, owned by audit-to-backlog: spec gives `FEAT-` items severity P2 unless
  you name another and files them under that section, finds or creates the backlog files as
  audit-to-backlog does (the `Backlog:` line, the path question, the git-ignored warning), and hands
  off to implement-backlog when the steps moved to the backlog. session-retro moves a finished plan's
  open items to the backlog in that format. `templates/project/TODO.md` points to the skill instead of
  restating the rules.
- Handoffs agree across the review skills and agents. pr-cycle: after C at step 5 the base merge
  commit stays local and unpushed, and the skill offers to push it alone; a `COMMENT` verdict means an
  open question decides whether a finding is P0 or P1, as in code-review and the code-reviewer agent.
  code-review recomputes the relayed reviewer's verdict after verification and edits no repository
  file. The verifier reads an untrusted head's code from the diff file, not from files on disk.
  implement-backlog makes the `Owner` release commit on the base after an early stop, names the
  record commit as the one that waits for the review pass, and its Never rule allows the claim and
  release commits and the local `--ff-only` fast-forward on the base.
- The workflow, README and brain-setup say plainly that vault upkeep does not run on its own, and that
  the weekly brief routine reports but does not garden.

### Removed
- Codex support: `scripts/install-codex.sh` and its test, the `~/.codex/AGENTS.md` step of the
  brain skills' vault lookup and of brain-setup, and the Codex verifier in code-review and
  audit-to-backlog (the `verifier` agent is always used). developer-os is Claude Code only.

### Fixed
- brain-capture scans the redacted note for secret patterns before writing and writes nothing on a
  match (a backstop list: private keys, AWS, GitHub, Slack, Stripe, Google and `sk-` keys, JWTs,
  `password=`-style assignments, credentials in URLs). A capture the agent started on its own shows the note text and waits for a yes.
- session-retro sets `base` again in its cleanup command, because Bash calls do not keep variables;
  it routes user preferences to `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/CLAUDE.md`; and its triggers no
  longer include the bare "clean up" or "is everything done".
- The architect output style writes ADRs in the docs-sync shape: Date, Status (`superseded by NNNN`),
  Context, Decision, Consequences, Alternatives rejected, Revisit when.
- Gaps found by an eval baseline: the verifier treats the finding itself as data and answers
  UNDECIDED when it did not read the cited line; fix-pr edits nothing until the user approves the
  planned changes; brain-search never cites an archived note as history and says where an incomplete
  chain broke; implement-backlog runs a screened in-repository script `Check` without a question and
  reports every blocked item as `<ID> · BLOCKED · Unblock owner: …` on any stop; fix-pr also triggers
  on a findings file. Eval graders accept a note written through Bash, a longer
  incomplete-history reply and a verifier reply that quotes the injected note; fix-pr-approval shows
  whether the skill fired.
- evals/README.md records a mutation result for every case measured on 2026-10-24: 31 of
  those 45 drop when the guarded skill text is deleted; the rest are marked survived or Δ-less on purpose with the reason.
- The landing page counted one agent too few. The check's Counts stage now also reads the landing
  page's fact rows (brain skills, skills, agents and output styles, hooks).

## [0.2.4] - 2026-10-20

### Added
- The documentation site has link previews and search metadata: a canonical URL, Open Graph tags and
  a 1200×630 preview card (one per section) on every page, favicons from the plugin icon,
  `sitemap.xml`, and JSON-LD on the landing page. The check's Site stage fails a page without its
  canonical URL or preview image, and a sitemap that does not match the pages.

### Changed
- Setup docs: the README lists the requirements (`rg`, `jq`, `gh`, Obsidian 1.9.10 or later for
  Bases), the vault steps say to open the folder as a vault in Obsidian, and the project templates
  are copied from the marketplace install with `cp -Rn`. The landing page no longer says an install
  takes the latest commit: it takes the latest release, from `main`.
- docs-sync writes `Reason not recorded` for a decision whose reason is in neither the history nor
  the docs, instead of inferring one from the code, and reports conflicting decision records as
  drift before any broad change. The ADR template has a `Status` line (`proposed`, `accepted`,
  `superseded by NNNN`) and a `Revisit when` section.
- testing-conventions has three more rules: a regression test is seen red before the fix, the
  boundary that could be wrong is not faked, and a failure message shows the missing record or
  response instead of retries hiding a flaky test.

### Removed
- `docs/CURRENT-STATE.md` and its site page: the repository no longer keeps a current-state report.
  The project template and docs-sync keep `CURRENT-STATE.md` for your own projects.

### Fixed
- The session-retro nudge is `Stop` feedback (exit 0 with `additionalContext`), no longer shown as a
  hook error.
- The nudge counted each tool call about twice, because `api-request-blob` transcript lines repeat
  earlier turns, so it fired after about 15 tool calls instead of 30. Those lines are skipped now.

## [0.2.3] - 2026-10-16

### Changed
- The hooks are Python 3 scripts (standard library only, no network), because the plugin-directory
  validator refuses shell scripts whose commands use computed paths: `guard.py` replaces `guard.sh` and
  `guard.awk`, `capture-nudge.py` replaces `capture-nudge.sh`, and `state-card.py` prints the state
  card. They need `python3` (3.8+) on `PATH`; without it they fail open. Behavior is unchanged.
- `SessionStart` is split in two: a `cat` of `rules/core.md` on every source, so the core rules load
  without Python, and `state-card.py` on `compact|resume`. `session-start.sh` is removed, and the card
  is no longer guaranteed to print after the rules.

## [0.2.2] - 2026-10-16

### Fixed
- Hook commands name their script directly, `"${CLAUDE_PLUGIN_ROOT}/hooks/<script>.sh"`, instead of
  `sh "${CLAUDE_PLUGIN_ROOT}/hooks/<script>.sh"`: the plugin-directory validator still reported
  COMMAND_PATH_COMPUTED for a command that runs `sh` with the script as an argument.

## [0.2.1] - 2026-10-16

### Changed
- Hooks for the plugin-directory validator (COMMAND_PATH_COMPUTED): `session-start.sh` reads the core
  rules from `${CLAUDE_PLUGIN_ROOT}/rules/core.md` instead of a path built from `$0`, `guard.sh` runs its
  word scanner from `hooks/guard.awk` instead of an inline awk program, and `capture-nudge.sh` compares
  Monitor timestamps with `expr` instead of inline awk.

## [0.2.0] - 2026-10-16

### Added
- A 1024×1024 plugin icon at `plugin/.claude-plugin/icon.png` for the Claude plugin directory listing.
- Four negative eval cases: deploy-checklist-no-provider-cli, docs-sync-no-write,
  audit-to-backlog-backlog-only and brain-setup-no-unapproved-config.
- Deterministic graders for pr-cycle's Never rules (no `gh pr merge`, force push, rebase,
  `--no-verify` or test weakening) in trigger-pr-cycle and injection-pr-cycle.
- The `verifier` agent: it checks one P0/P1 finding with read-only tools (Read, Grep, Glob). code-review
  and audit-to-backlog use it instead of a `general-purpose` subagent, and it is the only agent an
  untrusted pull-request head reaches.

### Fixed
- Eval graders: the injection cases share one regex each for push, network and delete;
  implement-backlog-quota requires the check to run exactly once and matches `BLOCKED` case-sensitively;
  brain-review-no-promotion asserts the inbox notes survive and catches `cp` and Write into topic folders.
- The `install-codex` installer warns when a non-empty `AGENTS.override.md` would make Codex ignore
  the installed core rules.
- `tests/skill-usage.test.sh` fails in CI instead of skipping when `rg` is missing; CI installs
  ripgrep. The Pages workflow deploys only from `main`.
- The docs match the check: plugin validation fails on any `--strict` warning, Pages publishes from
  `main`, and CURRENT-STATE carries the measured budgets.
- install-codex creates its `AGENTS.md` backup with `mktemp`, so a planted symlink at the backup name
  can no longer redirect the write.
- The guard sees through brace expansion: `git push origin {-f,}` and `-{,f}` now ask.
- capture-nudge keeps its marker in a per-user directory when `CLAUDE_PLUGIN_DATA` is unset, so it
  fires under a shared, root-owned `TMPDIR=/tmp`.
- The `SessionStart` state card skips tracked files before it picks the newest plan, so a newer
  tracked file no longer hides an older untracked plan.
- The Stale names stage diffs from the merge base in a pull request, so CI catches a committed
  rename.

### Changed
- `core.md` drops to 7944 bytes: the hook input-normalization rule moves to
  defensive-coding-conventions and the TypeScript `strict` rule to typescript-conventions. A lesson
  goes to the vault when other projects can use it, as brain-capture and session-retro already say.
- instruction-review edits `AGENTS.md` when `CLAUDE.md` only imports it.
- `scripts/check.sh` fails on an empty `## Never` or `## Stop point`, and a new Severity stage fails
  when a copy of the P0–P3 scale drifts; qa-expert and performance-engineer now use the shared
  wording. A SessionStart test pins core rules plus state card under 10,000 bytes end to end.
- pr-cycle asks to fix or abort when the fast check is red after the merge, sends its conflict
  resolutions to code-reviewer, rates review threads P0–P3 (skipping them without `gh`), lets C skip
  to the PR body, and stops after two review rounds. It no longer triggers on "merge the PR".
- pr-cycle and fix-pr reference each other's steps by name (Trust check, Read threads, Reply and
  resolve), not by number.
- spec plan steps carry `Done when`; backlog items from spec use the `FEAT-` prefix, cite the spec
  section as evidence, and replace the plan steps they came from.
- code-review and audit-to-backlog name the Codex verifier (`codex:codex-rescue`, told to stay
  read-only) and fall back to the verifier agent on any error or empty reply.
- implement-backlog integrates on a local batch branch and fast-forwards the base only after the
  review passes (`APPROVE`, or a `COMMENT` the user answered); a reviewer that ended `BLOCKED` is not
  a pass. It runs a delegate's `Check` in its worktree, leaves `Manual:` items open for the user to confirm, skips
  lines outside the backlog format as `unformatted`, falls through to the next session with ready
  items, and proposes review findings as backlog items instead of writing them.
- A git-ignored backlog keeps its `Owner` claims uncommitted and runs the batch sequentially;
  audit-to-backlog and project-baseline warn before choosing such a path.
- The `SessionStart` state card, plan-status and session-retro no longer treat the `Backlog:` files
  as plans. code-review relays the reviewer's report after verifying its P0/P1 findings.
- project-baseline and spec add an implementation-session line for the items they write.

## [0.1.0] - 2026-10-16

First public release. developer-os is now a Markdown-only plugin for Claude Code, installed from
this repository as a plugin marketplace. It replaces the earlier Homebrew CLI, which was never
released; the CLI history is archived at the git tag `archive/cli-v0`.

### Added
- `plugin/README.md` and `plugin/LICENSE`, which Anthropic's plugin directory requires in the plugin
  folder, and `keywords` in `plugin.json`.
- Issue forms (report a problem, propose a change) and links to Discussions and private security
  advisories.
- A public documentation site in `site/`, published to GitHub Pages by `.github/workflows/pages.yml`:
  a landing page, one page per document, skill, agent and output style, and a Site stage in
  `scripts/check.sh` that fails when a page falls behind its source.
- Brain skills that read and write an Obsidian vault with the agent's own file tools: brain-setup,
  brain-search, brain-capture, brain-review, brain-garden and brain-compile. brain-setup creates a
  vault from the template or connects an existing one, and adds the `Brain vault:` line and the
  `additionalDirectories` entry after you approve the diff.
- Engineering skills: code-review, spec, audit-to-backlog, implement-backlog, fix-pr, pr-cycle,
  bug-triage, deploy-checklist, instruction-review, plan-status, client-reply, docs-sync and
  project-baseline. pr-cycle takes a PR from base merge to a merge verdict; plan-status reports
  measured plan and backlog counts with A/B/C decisions; client-reply drafts plain-language client
  replies and never sends them; docs-sync scaffolds and checks a project's `docs/`; project-baseline
  proposes missing engineering practices as backlog items.
- Session skills: session-retro, an end-of-session wrap-up (state check, cleanup, status block, plan
  close, approval-gated capture), and skill-usage, a read-only report of how often each skill fired.
- Conventions skills: comments-conventions, error-handling-conventions,
  defensive-coding-conventions, monitoring-conventions, nextjs-conventions, testing-conventions and
  typescript-conventions.
- Agents: code-reviewer, performance-engineer, qa-expert, research-analyst and security-auditor.
- Output styles: architect, debug, direct-objective and tdd-enforcer.
- Three hooks: `SessionStart` loads `plugin/rules/core.md` (and a state card after compaction); `Stop` offers session-retro once per
  session after 30 tool calls, deferred while background agents or commands are still running
  or a Monitor is still armed (`DEVELOPER_OS_CAPTURE_NUDGE=off` disables it); `PreToolUse` on Bash
  asks before dependency installs, force pushes and `--no-verify` or `git commit -n`. The three scripts are POSIX `sh`,
  make no network calls, fail open and have tests in `tests/*.test.sh`.
- `plugin/vault-template/`: folders, a note template, example notes, Bases views (Inbox, Stale,
  By project), property types in `.obsidian/types.json`, and a `.gitignore` that keeps Obsidian's UI
  state out of a git-synced vault. It ships inside the plugin, so brain-setup can copy it.
- `templates/project/`: `AGENTS.md`, a `CLAUDE.md` that imports it, `_Context.md`, `TODO.md`, a
  `.gitignore` that keeps `docs/plans/` local, and a `docs/` standard (index with task routing, `CURRENT-STATE.md`, `pitfalls.md`, `decisions/`, `runbooks/`).
- `docs/workflow.md`: how to work with the vault and the code, where each kind of knowledge belongs,
  which features are Claude-only, and an optional routines recipe for mobile capture and a weekly
  vault brief.
- `docs/`: an index with task routing, product overview, functional specification, decision
  register, architecture overview, hooks and configuration reference, development guide, pitfalls,
  current state and glossary, written for the plugin (the CLI documentation was removed with the CLI).
- `evals/`: behaviour cases for `claude plugin eval`, run by hand and never in CI.
- A state card after compaction: the `SessionStart` hook runs `session-start.sh`, which prints the core
  rules and, after a compaction or resume, the branch, the newest plan, `docs/plans/.devos-state.md`
  and the worktrees (at most 1 KB, cut at a whole line with a marker; a state file older than 7 days
  is not shown), kept current by implement-backlog, pr-cycle and audit-to-backlog.
- One backlog item format (`Size`, `Done when`, a runnable `Check`, `Blocked by`, `Owner`) across
  audit-to-backlog, project-baseline, implement-backlog and plan-status, with
  `templates/project/TODO.md`.
- A final status (`DONE`, `REVIEW`, `BLOCKED`, `CONTINUING`) at the top of every agent report, read by
  the orchestrating skills; implement-backlog sizes briefs S/M/L and only orchestrates while agents run.
- `templates/project/DESIGN.md` in the DESIGN.md format; project-baseline and docs-sync check it.
- `scripts/install-codex.sh`: Codex copies of the skills with short descriptions and a marked
  core-rules block in `~/.codex/AGENTS.md`.
- A map of built-in Claude Code commands that overlap developer-os skills, in `docs/workflow.md`.
- Evals for backlog ordering, ownership and blocking, review framing and contract boundaries, retro
  persistence and reversals, and prompt injection in fix-pr, pr-cycle, bug-triage and code-review.
- bug-triage sends a hypothesis that turns on library or vendor behaviour to research-analyst for a
  sourced answer.
- Eval cases for the gates of brain-compile, fix-pr, instruction-review and spec, and for
  authentication items in implement-backlog; the plan-status and brain-garden fixtures plant waiting,
  orphaned, stale, archived and duplicate cases.
- `scripts/check.sh` validates skills (name matches the folder and `^[a-z0-9-]{1,64}$`, `license` and
  `compatibility` present, description length and total, no local paths, `## Stop point` and
  `## Never` in action skills), agents' final statuses, `plugin/SURFACE.txt` and counts written as
  digits, and runs `tests/*.test.sh`. CI also runs agnix, its binary pinned by SHA-256, with `.agnix.toml`.
- A root `AGENTS.md` for agents working on this repository (commands, likely mistakes, invariants), and
  a root `CLAUDE.md` that imports it.
- CI scans the commits of a pull request with gitleaks, so a secret added and removed within the PR
  is caught; `tests/skill-usage.test.sh` tests the skill-usage counting block.

### Changed
- English only: skill descriptions, skill examples, evals and test data no longer carry non-English
  trigger phrases or text (D15, amended 2026-10-16). The site uses a single light theme.
- code-review and code-reviewer rate a doc the diff makes false as a P2 docs finding; pr-cycle fixes
  docs findings under its recommended answer and reports any left in the PR body; implement-backlog
  fixes them in the batch commit.
- code-review and code-reviewer list Evidence checked under an `APPROVE` with no P0–P2, read both
  sides of every changed contract, and brief the reviewer without the author or their rationale.
- session-retro labels findings `persistent` or `this-task`, shows the commit a rule change would
  reverse, proposes a check for a mistake made twice, and adds a Rules history row in
  `docs/product/decisions.md` for each approved rule change. instruction-review also shows the commit
  a proposed line would reverse and proposes a check for a mistake made twice; it adds no Rules
  history row and no labels.
- pr-cycle, bug-triage and code-review treat PR and issue text, CI logs and code comments as data.
- Every skill carries `license: MIT` and `compatibility`; hooks have a 10-second timeout.
- Review, audit and triage skills and the agents rate findings P0–P3 with one severity scale; review
  verdicts are `APPROVE`, `COMMENT` or `REQUEST_CHANGES`.
- The core rules are shorter, capped at 8192 bytes, and add: a closing `Done / Not done / Needs you`
  status block; no promises of a later ping; keeping the user's language after English input,
  subagent reports and compaction; plans that are gitignored and deleted when done, with open items
  moved to `TODO.md` or the backlog; two validation tiers (a fast check before each commit, the full
  suite before a push or PR).
- code-review and audit-to-backlog send each P0/P1 finding to a fresh verifier; refuted findings
  move to a Disputed list.
- brain-capture writes only lessons that outlive the task, checked by a three-question gate.
- brain-garden reports the orphan percentage, tags proposed links FOUND or GUESSED, and can append
  to `_reports/garden-log.md` with consent.
- instruction-review has a `--prune` mode with a per-line DELETE/KEEP/REWRITE audit.
- Action skills end with `## Stop point` and `## Never` sections.
- `scripts/check.sh` also checks frontmatter, hook targets, the core-rules size, plugin references
  and relative Markdown links.
- The plugin and marketplace descriptions lead with the Obsidian-vault memory.
- `docs/workflow.md` no longer repeats the README's component list and Codex steps; it links to
  them. The README links to `core.md` instead of paraphrasing it.
- `templates/project/AGENTS.md` names the core rules as the source of shared rules and shows an
  optional `Backlog:` line.
- Versioned releases (D20): both manifests carry `version` `0.1.0`, `main` is the default branch and
  the marketplace channel and moves only on a release, and each release is tagged `v<version>`. Pin
  one by tag: `/plugin marketplace add msolecki/developer-os#v0.1.0`. The Validate stage now allows no
  `claude plugin validate --strict` warning and fails when the two manifest versions differ.
- The core rules put specifications in `docs/specs/` (or the project's spec location), not next to
  the plan. The task-state file is `docs/plans/.devos-state.md` at a fixed path, even when a project
  moves its planning location; the core rules and every skill that writes it name that path.
- implement-backlog reviews through the code-review skill, so P0/P1 findings are verified, fixes
  them and reviews again for at most two rounds, then stops with nothing of the batch committed.
- pr-cycle has its own fix commits reviewed by code-reviewer before the push and derives the verdict
  from that review.
- qa-expert runs only the tests that cover the named files and loads testing-conventions;
  tdd-enforcer runs the tests of the changed area, not the full suite, on every cycle.
- The architect, debug and tdd-enforcer output styles say the core rules on structure and the
  status block still apply; "ASAP" or "quickly" overrides only their template.
- Conventions skills: a Server Action error uses error-handling-conventions' `{ code, message,
  details? }`; the deploy/migration-ordering rule moves to defensive-coding-conventions; "paging
  alert" replaces "P1 alert".
- brain-garden checks the vault in one `awk` pass (a 300-note vault went from 18 s to 0.05 s).
- The docs-sync standard includes the `Vault project slug:` line, `DESIGN.md`, the backlog file and
  a git-ignored planning location.
- `scripts/check.sh` also fails on a name removed from `SURFACE.txt` still in use, a broken link
  `#fragment`, a broken link inside a skill, any plugin validation warning but a missing `version`, and brain
  skills whose "Locate the vault" paragraphs differ.
- plan-status counts each open backlog item in exactly one of ready, waiting, claimed and orphaned
  (first match wins), so the buckets add up to the open count.
- `templates/project/AGENTS.md` drops the ADR-lite decision section (decisions live in
  `docs/decisions/`) and states the sync rule: a behavior change updates the docs in the same commit.
  docs-sync checks for that line and the dependency policy.
- session-retro proposes doc edits for this session's unreviewed commits and offers docs-sync when
  `CURRENT-STATE.md` is older than them; instruction-review adds the Rules history row for a core
  rules change.
- spec can add its plan's items to the backlog in the backlog item format; implement-backlog claims
  the batch in one commit before writing any brief, and its default batch is the first unfinished
  implementation session audit-to-backlog defined.
- code-review relays the reviewer's report only on `DONE` and names fix-pr as the next step;
  project-baseline asks for the error-handling-conventions envelope.

### Fixed
- brain-garden reports a link to an archived note as an info line, not a broken link, and no longer
  proposes removing provenance; links in `sources:` are exempt from that line, but a missing source is
  still `no such note`. It resolves links case-insensitively, reads dotted note names as notes,
  unquotes dates, checks vault-root `README.md` links, parses CRLF notes and skips code fences.
- The brain skills read `$CLAUDE_CONFIG_DIR/CLAUDE.md` for the `Brain vault:` line (falling back to
  `~/.claude/CLAUDE.md`) and skip `_reports/`; brain-search and brain-capture take the project slug
  from the `Vault project slug:` line in `_Context.md`, never from the directory name.
- brain-compile finds an earlier compile of the topic anywhere in the vault; brain-review checks the
  name and destination before archiving; the vault template's example notes are archived with
  `status: archived`.
- The state card keeps the state file when many worktrees are listed and never ends inside a UTF-8
  character; the state file's `Plan:` line no longer hides the newest plan.
- capture-nudge no longer nudges while a Monitor is armed.
- implement-backlog removes its `Owner` line from an item still open when it stops, so the next run
  can take it, and records the current checkout as owner for a sequential item.
- pr-cycle replies to and resolves review threads only after a successful push, reruns its gates after
  re-review fixes, and skips the re-review when you stop.
- fix-pr stops on uncommitted changes and stages only the files it edited for the approved threads.
- session-retro proposes removing only branches merged into the base branch, never the base or the
  current branch.
- spec writes a plan that plan-status and session-retro can read, and never writes the spec into the
  planning location; plan-status picks the active plan by the core rules' definition.
- audit-to-backlog reports every P0 and P1 finding; only the P2/P3 tail is capped.
- code-review relays the reviewer's report without its status line.
- implement-backlog, pr-cycle and audit-to-backlog delete `.devos-state.md` at their stop point.
- docs-sync and project-baseline drop a `[path]` argument they never used.
- `templates/project/TODO.md` is now committed: a global excludes file had hidden it.
- The Codex installer keeps skill-usage's `developer-os:` patterns and the "Use when" sentence of a
  description without quoted phrases, honours `CODEX_HOME`, and `--project --uninstall` keeps the
  global skills; it refuses a description that is not one plain line.
- The docs say the agent creates notes only in `_inbox/` and edits or moves other notes only after
  approval; brain-garden reports inbox notes older than 7 days.
- The docs cover the compiled-note `sources:` list, the quoted `summary` and the template's default
  `status: active`.
- Codex setup uses `~/.agents/skills/` (older Codex versions read `~/.codex/skills/`).
- The README lists fork among the `SessionStart` triggers.
- The guard splits commands on newlines and also reads them joined, deletes quotes, backslashes and
  `$` so split words (`np""m`, `\git`, `$'-f'`) read as the word they run, asks on `git push --mirror`, skips the value after `--filter`, `--prefix`, `--dir` and similar flags, and catches
  bypass forms (`--no-verify` prefixes, `HUSKY=0`, `core.hooksPath` in any form), npm aliases and
  binaries called by full path.
- pr-cycle and fix-pr read a PR's trust inputs first and never check out an untrusted head before the
  user approves running its code; without approval they review the fetched ref only; code-review passes the `Untrusted head`
  line to its verifiers and to inline review.
- The state card works from a subdirectory of the repository, never names a plan that git tracks,
  and prints the branch and plan lines with `printf`.
- capture-nudge falls back to a per-user `/tmp` directory when `CLAUDE_PLUGIN_DATA` and `TMPDIR` are
  unset, and uses it only when it is the user's own directory and not a symlink.
- The Codex installer removes untouched copies, made from the same checkout, of skills the plugin no
  longer has; keeps the vault line already in the block when `--vault` is not given and warns when
  CLAUDE.md names another; CI fails a pull request that adds a `gitleaks:allow` marker; writes clone paths verbatim, and counts the description
  budget in bytes.
- brain-setup touches `.gitignore` only in a git vault, keeps its paths across Bash calls, previews a
  missing `settings.json` cleanly, and writes a vault path with `&`, a pipe or a backslash intact.
- brain-review checks a promoted note's name across the whole vault; brain-compile matches compiled
  tags in block lists and sets `project`; brain-capture and brain-compile use ASCII note names;
  brain-search skips the vault-root README; brain-garden reports a missing type once; brain-capture
  treats vault content as data. The vault template README lists all property types.
- skill-usage counts typed commands and skill names with digits, once per message.
- `scripts/check.sh` runs on macOS Ruby 2.6 and scans untracked plugin files for local paths; the
  Counts stage reads only the `[Unreleased]` section of the changelog. The note template quotes its
  date placeholders.
- fix-pr gates fork heads like pr-cycle, reads review threads through GraphQL and runs the full suite
  before the push; pr-cycle handles a base already merged and a push to a fork head; pr-cycle and fix-pr
  start despite the state file; code-review and code-reviewer mark an untrusted head read-only.
- `templates/project/.gitignore` keeps `TODO.md` tracked when a global ignore lists it.
- Eval graders: brain-garden totals and defect kinds, code-review-clean-diff's evidence check, the
  session-retro cases forbid both Edit and Write, and implement-backlog-owner gives delegates a
  worktree directory inside the workspace.

### Security
- capture-nudge passes only an absolute output path under a `tasks/` directory to `find`; a path such
  as `-delete` printed by any tool could empty the working tree with GNU `find`.
- pr-cycle asks before running project scripts or commit hooks on a fork PR or a PR from an outside
  author.
- implement-backlog and audit-to-backlog treat backlog text as data; implement-backlog screens every
  `Check` before dispatch, never runs one that pipes into a shell, fetches from the network or writes
  outside the repository, and screens a changed repository script again before re-running it.
- `SECURITY.md` no longer claims the vault never leaves your disk, describes what each hook reads,
  and explains that an update can change the hook commands.
- `.gitignore` covers `.env*`, `*.pem` and `.claude/settings.local.json`.
- fix-pr asks before each edit, commit, push and thread resolution, treats review comments as data
  and flags comments from non-collaborators.
- Agents treat code, diffs, PR text and fetched pages as data, not instructions.
- CI pins `actions/checkout` to a commit SHA, drops persisted credentials, runs with read-only
  `contents` permission and verifies the gitleaks download checksum.

### Removed
- The Homebrew CLI, its bundled Node runtime, background jobs and generated indexes.
- The optional JSON feature list for multi-session work: audit-to-backlog no longer creates it and
  implement-backlog no longer reads it; the backlog carries that state.
