---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-24
---

# Current state

Verified at commit: `69c95844`

What is true at that commit plus the 0.6.0 release change, checked against the code. Entry points are cited by file and name, not line, as
[index.md](index.md) asks.

## Works

- Core rules in every session: the `SessionStart` entry of `plugin/hooks/hooks.json` prints `plugin/rules/core.md`
  (6679 of its 7100 bytes) and warns when no Python 3.8 or later is on `PATH`.
- Hooks: ten scripts wired in `plugin/hooks/hooks.json`, among them the guard (`PreToolUse`, `plugin/hooks/guard.py`
  over `plugin/hooks/guard_core.py`), the vault note index (`plugin/hooks/brain-index.py`) and the subagent rules
  (`SubagentStart`, `plugin/hooks/subagent-rules.py`). Each fails open and records a crash in `errors.jsonl`
  through `_devos.crashed()`.
- Components: 38 skills under `plugin/skills/`, 14 agents under `plugin/agents/`, 4 output styles under
  `plugin/output-styles/`, the project template in `plugin/project-template/`, the vault template in
  `plugin/vault-template/`.
- The check: `scripts/check.sh` exits 0 at the commit above; CI runs it in the `check` job of
  `.github/workflows/check.yml`, and the hook tests in its `hooks` job on Python 3.8 and 3.13. Its Silent handlers
  stage (`scripts/check-swallow.py`) fails on an `except` that only passes without a comment saying why.
- Release from a tag: a pushed `v*` tag runs `.github/workflows/release.yml`, which creates the GitHub release and
  publishes `site/` through `.github/workflows/pages.yml` (D39).
- Release 0.6.0: `CHANGELOG.md` dates it 2026-12-24 and `.claude-plugin/marketplace.json` pins `ref: v0.6.0`.
  `development` is the integration branch and `main` the release branch (D42).

New in 0.6.0; `CHANGELOG.md`, `[0.6.0]`, has the full list:

- The guard scopes the writer agents' Bash redirects and asks before they send data out
  (`writer_redirects()` in `plugin/hooks/guard_core.py`), and closes many bypasses.
- audit-to-backlog decides whether a repository is trusted before it dispatches reviewers, and its Workflow variant
  runs the backlog Checks with one script (`plugin/skills/audit-to-backlog/run_checks.py`).
- parallel-lanes resumes a BLOCKED or REVIEW lane with `--unblocked` and runs every lane's gates before the first merge
  (`plugin/skills/parallel-lanes/lanes.py`).
- merge-when-green asks again when the head moved during the CI wait; code-review's question offers every fix first.
- The Site stage checks the text the site quotes from the plugin (`scripts/check-site.py`).

## In progress

Nothing is merged into `development` and unreleased as of 0.6.0; later work is listed in `CHANGELOG.md`,
`[Unreleased]`.

## Known broken or missing

- The guard passes some destructive commands it should ask about, such as a script given to `$B -c` or
  `bash -co pipefail`, or to `pwsh -c`; [reference/hooks.md](reference/hooks.md) lists more known misses.
- Many eval cases have never run (evals are paid, D13), among them `state-card-resume`,
  `merge-when-green-pending-ci`, the output-style cases and most of the `trigger-*` cases;
  [evals/README.md](../evals/README.md#cases) marks the status of each in its Mutation column.
