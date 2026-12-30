---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-23
---

# Pitfalls

Deliberate settings in this repository that look like defects. Changing one breaks the plugin or a
promise it makes.

## Hooks fail open

- **Where:** `plugin/hooks/guard.py`, `plugin/hooks/guard_core.py`, `plugin/hooks/capture-nudge.py`, `plugin/hooks/state-card.py`, `plugin/hooks/parallel-rules.py`, `plugin/hooks/notices.py`, `plugin/hooks/brain-index.py`, `plugin/hooks/subagent-rules.py`, `plugin/hooks/repeat-failure.py`, `plugin/hooks/patterns.py`, `plugin/hooks/brain-nudge.py`
- **Looks like:** a guard that silently lets through anything it cannot parse.
- **Why it is deliberate:** the hooks run in every session of every user; a parse bug must never
  block work. The guard is a reminder, not a security boundary ([decisions D6](product/decisions.md#d6-hooks-ask-never-deny-and-fail-open)).
- **Breaks if changed:** a malformed hook input or an unexpected exception blocks every Bash call.

## Skill scripts drop the error of a source they fall back from

- **Where:** `plugin/skills/parallel-lanes/lanes.py`, `plugin/skills/setup-check/check.py`, `plugin/skills/brain-search/expired.py`
- **Looks like:** an `except OSError` that drops the error and goes on (`pass`, `continue`, or a default value).
- **Why it is deliberate:** each one tries a source (`/proc`, the kernel process table, `ps`, a settings file) and
  falls back to the next or to a default its docstring names; the failed source is the expected case on some
  platforms and in a sandbox ([decisions D41](product/decisions.md#d41-lanespy-reads-the-kernels-process-table-where-ps-cannot-run)).
- **Breaks if changed:** raising there stops `lanes.py status` or setup-check on a machine without `/proc` or `ps`.

## Hooks read the environment directly

- **Where:** `plugin/hooks/*.py`, `plugin/hooks/_devos.py`
- **Looks like:** no single validated module for environment variables.
- **Why it is deliberate:** each hook is a standalone standard-library script (D2) that reads Claude Code's
  variables; the Hook targets stage of `scripts/check.sh` instead fails when a variable a hook reads has no row in
  the hooks reference's [Environment variables](reference/hooks.md#environment-variables) table.
- **Breaks if changed:** a shared module that raises on a bad value crashes every hook that imports it, where they must
  fail open (D6).

## The guard strips quotes before matching

- **Where:** `plugin/hooks/guard_core.py`, the `view` step
- **Looks like:** a false positive when a line that hands text to a shell mentions `pnpm add`.
- **Why it is deliberate:** without it, `sh -c "pnpm add zod"` would pass. An extra prompt costs one
  click; a missed install rewrites the lockfile.
- **Breaks if changed:** installs wrapped in `sh -c` or `bash -lc` slip through.

## `core.md` has a size cap

- **Where:** `plugin/rules/core.md` (under its 7100-byte cap, enforced by `scripts/check-budget.py` in the Session budget stage of `scripts/check.sh`; rules for some repositories only go to a conditional file such as `rules/parallel.md`)
- **Looks like:** an arbitrary limit blocking a useful rule.
- **Why it is deliberate:** the file loads into every session; the cap keeps the fixed cost bounded
  and, with the state card, under the 10,000-character hook output limit.
- **Breaks if changed:** raising the cap without a matching cut grows every session's context.

## The parallel rules print nothing in a repository with one worktree

- **Where:** `plugin/hooks/parallel-rules.py`, `plugin/rules/parallel.md` (1800-byte `CAP`, enforced by `scripts/check-budget.py` in the Session budget stage of `scripts/check.sh`)
- **Looks like:** rules for parallel agents missing from a session that shares one checkout with another
  session, or from a session started before the second worktree existed.
- **Why it is deliberate:** most sessions run in a single worktree, so the rules load only where they apply;
  the core rules keep the two lines a shared checkout needs. A `parallel.md` over the cap prints nothing
  rather than a cut rule.
- **Breaks if changed:** moving `parallel.md` into `core.md` pushes it past its cap; printing it in every
  repository grows every session's context.

## Evals are outside `plugin/`

- **Where:** `evals/`
- **Looks like:** files missing from the installed plugin.
- **Why it is deliberate:** the marketplace installs only `plugin/`; evals must not ship, and
  `claude plugin eval` needs `--eval-dir` inside its target, which is the repository root.
- **Breaks if changed:** moving evals into `plugin/` ships them to every user.

## Output styles need the plugin prefix

- **Where:** Claude Code settings, `outputStyle`
- **Looks like:** `"outputStyle": "architect"` should work.
- **Why it is deliberate:** plugin styles are namespaced; the bare name silently falls back to the
  default style.
- **Breaks if changed:** nothing in this repository; documentation that drops the prefix misleads.

## brain-setup resolves the template path itself

- **Where:** `plugin/skills/brain-setup/SKILL.md`, the "Template" paragraph
- **Looks like:** a needless fallback to `../../vault-template`.
- **Why it is deliberate:** `${CLAUDE_PLUGIN_ROOT}` may be substituted in the skill text, but it is
  not set in the Bash environment, so commands must use an absolute path.
- **Breaks if changed:** `cp -R "$CLAUDE_PLUGIN_ROOT/vault-template/."` copies from `/vault-template`.

## Eval fixtures switch off the global excludes file

- **Where:** `evals/fixtures/backlog.sh`
- **Looks like:** an unneeded `core.excludesFile /dev/null`.
- **Why it is deliberate:** a host's global excludes may ignore `TODO.md`; the backlog would then never
  be committed and the case would test nothing.
- **Breaks if changed:** backlog evals pass or fail depending on the machine.

## The root `.gitignore` negates `plugin/project-template/TODO.md`

- **Where:** `.gitignore` (`!/plugin/project-template/TODO.md`)
- **Looks like:** a redundant line; nothing in the repository ignores `TODO.md`.
- **Why it is deliberate:** a global excludes file (for example `~/.gitignore_global` with `TODO.md`)
  also hid the template's `TODO.md`, so the template file was referenced by the docs but never
  committed. The negation overrides the global pattern for this one path.
- **Breaks if changed:** on a machine with that global pattern, a change to the template `TODO.md`
  is silently left out of commits.

## Evals are not in CI

- **Where:** `.github/workflows/check.yml`, `evals/README.md`
- **Looks like:** missing test coverage in CI.
- **Why it is deliberate:** every case runs two agent sessions (with and without the plugin) per run, all on real plan usage
  ([decisions D13](product/decisions.md#d13-evals-run-by-hand-never-in-ci)).
- **Breaks if changed:** every push spends plan usage and CI needs credentials.

## The guard's secret patterns are one parsed literal

- **Where:** `plugin/hooks/guard_core.py`, `SECRET = lazy_regex(`
- **Looks like:** a regex that could be split into named parts or built from a list.
- **Why it is deliberate:** `plugin/skills/brain-capture/secret_scan.py`, `plugin/skills/session-retro/harvest.py` and
  `plugin/skills/parallel-lanes/lanes.py` parse this definition from the file's text, so it stays one `lazy_regex(` of raw `r"..."` literals with optional
  `re.<FLAG>` flags. The scan prints the first 4 characters of a match, so each alternative starts with a fixed prefix
  (`Bearer`, `glpat-`), not with secret characters. The `sk-` and `[sr]k_(live|test)_` prefixes need the start of
  the text or a non-alphanumeric character before them, so a note name such as `verify-task-premises-against-commits` stays clean;
  `sk-` after `-` or `/` (`[[my-sk-learn-pipeline-tuning-notes]]`) still matches, and a real key glued to a letter
  or digit (`xsk-…`) is no longer detected. The group of further vendor prefixes (`hvs.`, `ntn_`, `gsk_`, `dapi` and
  the rest) has the same left boundary (`_` may precede), so a token glued to an escape (`\ngsk_…`, `%3Dgsk_…`) is
  missed too. Each asks for a minimum body length without the separators its format lacks, and one whose body may hold
  `_`, `-` or `.` also for a digit or a capital in it, so `ntn_token_refresh_handler`, `an xai-powered-…` and
  `sb_secret_key_from_environment_variable` stay clean.
- **Breaks if changed:** the vault secret scan finds no patterns, or prints part of a secret
  (`tests/brain-secret-scan.test.sh`).

## Hooks import `_devos` by path

- **Where:** `plugin/hooks/*.py`, `sys.path.insert(0, <the hook's directory>)` before `import _devos`
- **Looks like:** an odd import that a plain top-of-file `import _devos` would replace.
- **Why it is deliberate:** `python3 -I` leaves the script's directory off `sys.path`, and a failed import exits 0 so
  the hook fails open (D6). guard and patterns import it only on the path that needs it, since they run on nearly
  every tool call and `_devos` imports `subprocess`.
- **Breaks if changed:** every hook crashes under `-I`, or every tool call pays for the import.

## check.sh's shard trap expands an empty-safe array

- **Where:** `scripts/check.sh`, `${pids[@]+"${pids[@]}"}` in `cleanup()`, which the EXIT trap runs, also after SIGINT and SIGTERM
- **Looks like:** a needlessly convoluted `"${pids[@]}"`.
- **Why it is deliberate:** macOS bash 3.2 under `set -u` fails on an empty array, and `pids` is empty on every exit
  without running shards, every local run included.
- **Breaks if changed:** every run on macOS ends with "unbound variable", and its background jobs and temp directory are left behind.

## check-release.py picks the highest tag, not `git describe`

- **Where:** `scripts/check-release.py`, `hook_changes`
- **Looks like:** a hand-rolled `git describe --tags`.
- **Why it is deliberate:** a release tag on another branch (a merge commit on `main`) is unreachable from HEAD, and
  `describe` would fall back to an older release.
- **Breaks if changed:** the Hook changes rule compares against the wrong release and misses hook changes.

## Tests bound CPU time as a ratio, not in milliseconds

- **Where:** `tests/guard-cpu.test.sh`, the cost cases (`resource.getrusage(RUSAGE_CHILDREN)`)
- **Looks like:** an overbuilt timing test that a millisecond cap would replace.
- **Why it is deliberate:** a millisecond cap failed on a slower CI runner with the guard unchanged; the test
  compares the guard's CPU time with a fixed pure-Python workload on the same machine, keeps each side's fastest of
  three rounds, and skips the limit inside `tests/check.test.sh`'s shard copies (`CHECK_TEST_COPY`), where shards
  share the CPUs.
- **Breaks if changed:** the test fails on slow or loaded machines with no regression.

## Test secrets are generated with `secrets`, not `/dev/urandom`

- **Where:** `tests/check.test.sh`, the gitleaks case
- **Looks like:** a long `python3 -c` where `tr < /dev/urandom | head` would do.
- **Why it is deliberate:** a literal token would fail the real check's own gitleaks scan, and `tr < /dev/urandom |
  head` never ends where SIGPIPE is ignored, as in an agent's shell.
- **Breaks if changed:** the check fails on its own test file, or the test hangs under an agent.

## skill-usage reads transcripts; session-retro must not

- **Where:** `plugin/skills/skill-usage/SKILL.md`, `plugin/skills/session-retro/SKILL.md`
- **Looks like:** a contradiction between two skills.
- **Why it is deliberate:** skill-usage is invoked by the user, counts fixed patterns with `usage.py` (Skill
  calls, skill listings, hook contexts that name a skill, agent dispatches, Reads under the vault) and prints counts
  only, never content, names of files or paths. session-retro runs on a hook nudge and works from the
  conversation in context; only with a window argument does its `harvest.py` read past transcripts, of this
  repository unless asked, redacted and without file names.
- **Breaks if changed:** session-retro reading transcripts would pull other projects' content into
  the session unasked.
