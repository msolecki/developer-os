---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-10
---

# Current state

Verified at commit: `87f833bb`

What is true at that commit, checked against the code. Entry points are cited by file and name, not line, as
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

- Release 0.5.0: `CHANGELOG.md` dates it 2026-12-18 and `.claude-plugin/marketplace.json` pins `ref: v0.5.0`; the
  `v0.5.0` tag is pushed right after the release merge into `main`. D42 (2026-12-10) makes `development` the
  integration branch again and `main` the release branch, joined by one merge commit.

## In progress

- None known.

## Known broken or missing

- None known beyond the release above.
