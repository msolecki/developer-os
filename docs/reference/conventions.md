---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-31
---

# Conventions

Rules the code in this repository follows consistently, each with the place it was read from: a file, and the function,
heading or check stage in it. The stages are those of [development.md, The check](../development.md#the-check). The
standard-library and no-network rule for the plugin's Python is D2 in [decisions](../product/decisions.md) and is not
repeated here.

## Tests

- One POSIX `sh` file per unit, `tests/<unit>.test.sh`, opening with a comment that names what it tests
  (tests/notices.test.sh, tests/parallel-rules.test.sh).
- A hook test's second line names the hook it tests, and in most hook tests the third line is
  `Run from anywhere: sh tests/<name>.test.sh` (tests/notices.test.sh, tests/repeat-failure.test.sh,
  tests/capture-nudge.test.sh, tests/subagent-rules.test.sh).
- A test makes its temporary directory with `mktemp -d` and removes it with `trap ... EXIT` (tests/notices.test.sh,
  tests/repeat-failure.test.sh).
- A case reports through `assert_eq` in tests/lib.sh, usually by way of a one-line `check` wrapper, which prints
  `ok   <label>`, or `FAIL <label>: expected` with both values, and sets `failed`; the file ends with `exit "$failed"`
  (`check` in tests/notices.test.sh and tests/repeat-failure.test.sh). The guard tests keep their own helpers.
- A hook test sets `DEVELOPER_OS_HOOK_TRACE=1`, so a crash prints its traceback and cannot pass as a silent case. Many
  also run the hook under `env -i` with `PATH`, fake home, data and config directories, the plugin root where the hook
  reads it and the variables the case sets (`run` in tests/notices.test.sh and tests/repeat-failure.test.sh).

## Python

- Every hook's `__main__` block runs the hook inside `except Exception`, records the crash with
  `_devos.crashed("<hook>")` and exits 0, so a defect never blocks the session (the `__main__` block of
  plugin/hooks/notices.py and of the plugin/hooks/guard.py shim).
- A module opens with a docstring that states the event or command it serves, what it does and where it stops
  (plugin/hooks/repeat-failure.py).
- A check script under `scripts/` opens with a docstring whose first line names the rule it enforces, and ends with
  `sys.exit(main(...))`, printing its findings to stderr (scripts/check-hooks.py, scripts/check-agents.py).

## Hooks

- A hook script turns off bytecode caching, puts its own directory on `sys.path` before it imports `_devos`, and exits
  0 when that import fails (plugin/hooks/notices.py, plugin/hooks/repeat-failure.py, plugin/hooks/state-card.py);
  `patterns.py` imports it inside `main()`, and the guard shim only when `guard_core` crashed.
- A hook reads its input with `_devos.read_input()`, which gives `{}` for anything that is not a JSON object, and reads
  a field with `_devos.field()`, which gives `""` for anything that is not a string (both in plugin/hooks/_devos.py;
  `main` in plugin/hooks/notices.py and plugin/hooks/parallel-rules.py).
- A session id is checked with `_devos.valid_sid()` before it is used as a file name (plugin/hooks/repeat-failure.py,
  plugin/hooks/state-card.py).
- A hook that keeps state gets its directory from `_devos.data_dir("<name>")` and returns 0 when that gives `None`
  (plugin/hooks/notices.py, plugin/hooks/repeat-failure.py).
- A hook that adds context as JSON prints it through `_devos.emit_context()`: one object whose `hookSpecificOutput`
  holds the `hookEventName` and the text as `additionalContext` (`emit_context` in plugin/hooks/_devos.py, called by
  plugin/hooks/notices.py, repeat-failure.py, capture-nudge.py and subagent-rules.py). state-card.py and
  parallel-rules.py print plain text.
- A hook the user can turn off has `main()` call `_devos.off("DEVELOPER_OS_<NAME>", "<option>")` and return when it is
  true; the switch is the environment variable set to `off` or the plugin option set to false; `patterns.py` has the
  environment variable only and reads it itself (`off` in plugin/hooks/_devos.py; `main` in plugin/hooks/notices.py,
  brain-index.py and patterns.py).
- Each such option is a `boolean` in `userConfig` with `default: true`, and its description ends with the equivalent
  `DEVELOPER_OS_<NAME>=off` (`userConfig` in plugin/.claude-plugin/plugin.json).
- The crash handler wraps `_devos.crashed()` in its own `try` and `except Exception`, with a comment on why the second
  failure is ignored (the `__main__` block of plugin/hooks/notices.py and of repeat-failure.py).
- The module docstring of most hooks ends with `fails open. See docs/reference/hooks.md.` (plugin/hooks/notices.py,
  repeat-failure.py, capture-nudge.py, brain-index.py); state-card.py, parallel-rules.py, subagent-rules.py and
  guard.py differ.
- `hooks.json` runs each script as `python3 -I "${CLAUDE_PLUGIN_ROOT}/hooks/<name>.py"` with `"timeout": 10`
  (plugin/hooks/hooks.json).

## Shell scripts

- `scripts/check.sh` is Bash: it sets `set -euo pipefail` and changes to the repository root before any stage.
- Every other script that is run, tests included, is POSIX `sh` with a `#!/bin/sh` first line (scripts/eval-graders.sh,
  tests/repeat-failure.test.sh); tests/lib.sh is only sourced and has none.
- Stages get their file list from the `files()` helper, which prints existing tracked and untracked-but-not-ignored
  paths NUL-separated; the consumer reads NUL, with `read -d ''`, `xargs -0` or `split("\0")` in Ruby
  (scripts/check.sh: the JSON, Frontmatter and Imports stages).
- A `git grep` whose exit status matters is run with `|| rc=$?` and a `case` on 0, 1 and anything else, so exit 2 is a
  failure and not "no match" (scripts/check.sh: the Local paths and Line endings stages).
- Multi-line checks are Ruby or Python run from the script: Ruby stages are `ruby -e '...'` reading the file list on
  stdin (the Frontmatter and Severity scale stages), and the longer checks are `scripts/check-*.py`, given the list as
  `xargs -0` arguments or fixed directories (the Imports and Hooks stages).

## Check stages

- A stage that fails prints `<stage>: <file>: <message>` to stderr and exits 1; shell stages do it through
  `fail STAGE FILE MESSAGE`, Ruby stages through `abort` with the same three parts (`fail` in scripts/check.sh; the
  Frontmatter and Severity scale stages).
- A stage that warns without failing starts the line with `warning: ` (scripts/check.sh: the Last verified stage and
  the description total in the Frontmatter stage; scripts/check-imports.py, on a Python that cannot parse as 3.8).
- A stage that needs an optional tool runs it when `command -v` finds it, fails with `<tool> not found; CI must set it
  up` when `CI` is set, and otherwise prints a `SKIP <stage or tool>: ...; CI runs it` line (`them` for the stages
  that need node) (scripts/check.sh: the grader regex, workflow script and agnix stages).
- A stage that scans a set of files fails when the set is empty, so it cannot pass on nothing (the Imports stage,
  scripts/check-swallow.py and scripts/check-hooks.py).
- Most stages are preceded by a comment that says what they catch or why they exist (scripts/check.sh).

## Skills

- The frontmatter of `plugin/skills/<name>/SKILL.md` sets `name` to the directory name, then `description`,
  `license: MIT` and `compatibility: "Claude Code"` (fix-pr, pr-cycle, testing-conventions).
- A skill that takes an argument sets `argument-hint` after `compatibility` (fix-pr, pr-cycle).
- A description starts with `Use when`, quoting example phrases the user would type, then says what the skill does
  (fix-pr, pr-cycle, plan-status); incident-postmortem and release-changelog say what they do first.
- A `*-conventions` skill lists the files it applies to as a YAML list under `paths:` (testing-conventions,
  typescript-conventions, comments-conventions).
- Only a skill with `context: fork` may set `disallowed-tools` (the Skill fields stage of `scripts/check.sh`; no
  shipped skill does): outside a fork the tools stay removed until the next user message, so the caller cannot edit
  either. A read-only skill that runs in the caller's context says so in its text (brain-search, plan-status,
  setup-check).
- An action skill with ordered steps names them `## <N>. <Title>`, then closes with `## Stop point` followed by
  `## Never` (fix-pr, pr-cycle); implement-backlog's headings are unnumbered.
- A skill with several procedures keeps them in `references/` beside its `SKILL.md` and links each by a relative path
  from the step that needs it (implement-backlog, parallel-lanes).
- A skill that treats outside text as untrusted data links `instruction-review/references/untrusted-data.md` as the
  definition (implement-backlog, parallel-lanes).

## Agents

- The frontmatter of `plugin/agents/<name>.md` sets `name`, `description`, `tools`, `model` (`sonnet`, except
  security-auditor's `opus`), an optional `effort`, then `maxTurns`, then the optional `omitClaudeMd` or `skills`, in
  that order (scout, verifier, implementer, code-reviewer).
- A description names the task and ends with a `Use ...` sentence saying when to pick the agent (scout, verifier,
  implementer, code-reviewer).
- The body has `## Output contract`, `## Final status` and `## Self-check before finishing`, in that order (scout,
  qa-expert, docs-writer, security-auditor).
- `## Final status` opens with "The first line of your report is exactly one of:" and lists `DONE`, `REVIEW`,
  `BLOCKED` and `CONTINUING` in that order, and the self-check's first item is that the first line is a final status
  (scout, qa-expert, docs-writer).

## Site pages

- A page names its source with `<meta name="dos-source" content="<path>@<hash>">`; an agents page carries one per
  agent (site/skills/fix-pr.html, site/docs/reference/hooks.html, site/agents.html).
- A page sets `<link rel="canonical">` and `og:url` to its own address under `https://msolecki.github.io/developer-os/`
  (site/skills/fix-pr.html, site/docs/reference/hooks.html).
- A page sets `og:image` to a picture under `assets/og/` on the same site (site/skills/fix-pr.html,
  site/docs/reference/hooks.html).
- A local path quoted in a page writes its slash as `&#47;`, so the Local paths stage does not match it
  (site/docs/development.html, site/docs/contributing.html).

## Markdown docs

- A file under `docs/` opens with frontmatter holding `status`, `owner` and `last-verified` (docs/index.md,
  docs/reference/hooks.md, docs/product/decisions.md).
- A link to another doc is relative and may end in a heading fragment, which must match that heading's slug (the links
  to decisions.md in docs/reference/hooks.md and docs/reference/agents.md).

## Related

- [development.md, The check](../development.md#the-check): the stages that enforce many of these conventions.
- [agents.md](agents.md) and [hooks.md](hooks.md): the contracts the agent and hook conventions serve.
- [decisions.md](../product/decisions.md): why the standard-library, fail-open and ask-never-deny rules exist.
