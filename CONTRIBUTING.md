# Contributing

The plugin is Markdown and JSON plus ten Python 3 hook scripts (standard library only). There is no build step and no runtime.

## Workflow

- Branch from `development` and open the pull request against `development`, the integration branch; `main`
  changes only by a release, and users install the release tag, not a branch (D42).
- Every pull request is merged with a merge commit, the default of merge-when-green: those into `development` too,
  not only a release into `main` or a fix brought back from `main`.
- A user-visible change adds a line under `[Unreleased]` in [CHANGELOG.md](CHANGELOG.md), and a
  behavior change updates its docs in the same commit.
- Releases and the branch rules are in [docs/development.md](docs/development.md#branches-and-releases).

## Check

Run before every commit:

```sh
scripts/check.sh
```

It is a bash script: run it directly or with `bash`, not `sh`.

It parses every JSON file, every `.base` and `evals/*.yaml` file and the frontmatter of Markdown in `plugin/`, `evals/` and `docs/`, checks the eval cases, requires `status`, `owner` and
`last-verified` frontmatter in every `docs/*.md`, validates skills (name
matches the folder, description 80–1024 characters and at most 12000 in total, `## Stop point` and
`## Never` in action skills), rejects local paths such as `/Users/` anywhere in `plugin/` and `site/`, caps
`plugin/rules/core.md` at 7100 bytes, runs every `tests/*.test.sh` (`tests/check.test.sh` only when `CI` is set), validates the plugin and the
marketplace with `--strict`, and scans tracked and untracked, not ignored files for secrets. The full
list of stages is in [docs/development.md](docs/development.md#the-check). CI runs the same script.

Hook tests live in `tests/*.test.sh` and run with `sh` (they call `python3`); after changing a hook script, run its test
directly from the repository root, for example `sh tests/guard.test.sh`,
`sh tests/brain-index.test.sh`, `sh tests/brain-nudge.test.sh`, `sh tests/capture-nudge.test.sh`, `sh tests/notices.test.sh`, `sh tests/parallel-rules.test.sh`, `sh tests/patterns.test.sh`, `sh tests/repeat-failure.test.sh`, `sh tests/state-card.test.sh` or `sh tests/subagent-rules.test.sh`.

Prerequisites on `PATH`:

- `claude` (Claude Code)
- `python3` (3.8+)
- `jq`
- `gitleaks`
- `rsync`
- `ruby` 2.7 or newer (for its bundled YAML parser)
- `perl` and `shasum` (for `tests/check.test.sh`)
- `rg` (for the skills' own search commands)
- `node` (optional locally, for the grader regexes of the Evals stage and the Workflow scripts stage; required in CI)

## Skill evals

`evals/` holds behavior checks for the skills, run with `claude plugin eval`; see
[evals/README.md](evals/README.md) for the command and the cases. Each run spends real plan usage:
run it by hand before a release or after changing a tested skill, never in CI.

## Rules

- Use synthetic examples only. Never commit a real vault note, a client name or a credential.
- A skill does one job, says when to use it in its `description`, and fits on one screen where possible.
- Every skill ends with `## Stop point` (where it stops, what it returns) and `## Never` (forbidden
  side effects), except the read-only ones in the `read_only` list in `scripts/check.sh` and the
  `*-conventions` skills; `scripts/check.sh` fails otherwise.
- An action skill lays its steps out as `## N. Title` headings (`## 4. Redact secrets` in brain-capture), with
  a short title; `scripts/skill-step-refs.txt` pins the steps other files name by number. implement-backlog's
  headings are unnumbered.
- This repository keeps its plans local: `docs/plans/` is gitignored.
- Test a changed skill by running it: `claude --plugin-dir plugin`, then invoke it on a scratch vault.
