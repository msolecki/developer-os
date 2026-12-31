---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-23
---

# Conventions

Rules the code in this repository follows consistently, each with the place it was read from. The standard-library
and no-network rule for the plugin's Python is D2 in [decisions](../product/decisions.md) and is not repeated here.

## Tests

- One POSIX `sh` file per unit, `tests/<unit>.test.sh`, opening with a comment that names what it tests
  (tests/notices.test.sh:1-2, tests/parallel-rules.test.sh:1-2).
- A hook test's second line names the hook it tests, and in most hook tests the third line is
  `Run from anywhere: sh tests/<name>.test.sh` (tests/notices.test.sh:2-3, tests/repeat-failure.test.sh:2-3,
  tests/capture-nudge.test.sh:2-3, tests/subagent-rules.test.sh:2-3).
- A test makes its temporary directory with `mktemp -d` and removes it with `trap ... EXIT` (tests/notices.test.sh:5-6,
  tests/repeat-failure.test.sh:5-7).
- A case reports through `check LABEL GOT EXPECTED`, which prints `ok   <label>` or `FAIL <label>: expected …, got …`
  and sets `failed`; the file ends with `exit $failed` (tests/notices.test.sh:14, tests/lib.sh:10-16,
  tests/notices.test.sh:246, tests/repeat-failure.test.sh:106).
- A hook runs under `env -i` with `PATH`, fake home, data and config directories, the plugin root where the hook reads
  it, the variables the case sets, and `DEVELOPER_OS_HOOK_TRACE=1`, so a crash prints its traceback and cannot pass as
  a silent case (tests/notices.test.sh:24-29, tests/repeat-failure.test.sh:13-14).

## Python

- Every hook's `__main__` block calls `main()` inside `except Exception`, records the crash with
  `_devos.crashed("<hook>")` and exits 0, so a defect never blocks the session (plugin/hooks/notices.py:158-168).
- A module opens with a docstring that states the event or command it serves, what it does and where it stops
  (plugin/hooks/repeat-failure.py:2).
- A check script under `scripts/` opens with a docstring whose first line names the rule it enforces, and ends with
  `sys.exit(main(...))`, printing its findings to stderr (scripts/check-hooks.py:2, scripts/check-hooks.py:124,
  scripts/check-hooks.py:129, scripts/check-agents.py:2, scripts/check-agents.py:105, scripts/check-agents.py:110).

## Hooks

- A hook script starts by turning off bytecode caching, putting its own directory on `sys.path` and importing `_devos`,
  and exits 0 when that import fails (plugin/hooks/notices.py:11-16, plugin/hooks/repeat-failure.py:10-15,
  plugin/hooks/state-card.py:8-13).
- A hook reads its input with `_devos.read_input()`, which gives `{}` for anything that is not a JSON object, and reads
  a field with `_devos.field()`, which gives `""` for anything that is not a string (plugin/hooks/_devos.py:12-23,
  plugin/hooks/notices.py:86, plugin/hooks/parallel-rules.py:34).
- A session id is checked with `_devos.valid_sid()` before it is used as a file name (plugin/hooks/repeat-failure.py:32,
  plugin/hooks/state-card.py:28).
- A hook that keeps state gets its directory from `_devos.data_dir("<name>")` and returns 0 when that gives `None`
  (plugin/hooks/notices.py:97-99, plugin/hooks/repeat-failure.py:41-43).
- A hook that adds context to the session prints it through `_devos.emit_context()`: one JSON object whose
  `hookSpecificOutput` holds the `hookEventName` and the text as `additionalContext` (plugin/hooks/_devos.py:93-98,
  plugin/hooks/notices.py:151, plugin/hooks/repeat-failure.py:78, plugin/hooks/capture-nudge.py:168,
  plugin/hooks/subagent-rules.py:46).
- A hook the user can turn off begins `main()` with `_devos.off("DEVELOPER_OS_<NAME>", "<option>")` and returns when
  it is true; the switch is the environment variable set to `off` or the plugin option set to false; `patterns.py`
  has the environment variable only and reads it itself (plugin/hooks/notices.py:82, plugin/hooks/repeat-failure.py:24,
  plugin/hooks/capture-nudge.py:61, plugin/hooks/brain-index.py:108, plugin/hooks/_devos.py:193-200,
  plugin/hooks/patterns.py:170).
- Each such option is a `boolean` in `userConfig` with `default: true`, and its description ends with the equivalent
  `DEVELOPER_OS_<NAME>=off` (plugin/.claude-plugin/plugin.json:28-34, plugin/.claude-plugin/plugin.json:56-62).
- The crash handler wraps `_devos.crashed()` in its own `try` and `except Exception`, with a comment saying the crash
  record is best effort (plugin/hooks/notices.py:164-167, plugin/hooks/repeat-failure.py:87-90).
- The module docstring of most hooks ends with `fails open. See docs/reference/hooks.md.` (plugin/hooks/notices.py:2,
  plugin/hooks/repeat-failure.py:2, plugin/hooks/capture-nudge.py:2, plugin/hooks/brain-index.py:2); state-card.py,
  parallel-rules.py, subagent-rules.py and guard.py differ.
- `hooks.json` runs each script as `python3 "${CLAUDE_PLUGIN_ROOT}/hooks/<name>.py"` with `"timeout": 10`
  (plugin/hooks/hooks.json:18-19, plugin/hooks/hooks.json:28-29, plugin/hooks/hooks.json:38-39).

## Shell scripts

- `scripts/check.sh` is Bash: it sets `set -euo pipefail` and changes to the repository root before any stage
  (scripts/check.sh:1-4).
- Every other shell script, tests included, is POSIX `sh` with a `#!/bin/sh` first line (scripts/eval-graders.sh:1,
  tests/repeat-failure.test.sh:1, tests/parallel-rules.test.sh:1).
- Stages get their file list from the `files()` helper, which prints existing tracked and untracked-but-not-ignored
  paths NUL-separated; the consumer reads NUL, with `read -d ''`, `xargs -0` or `split("\0")` in Ruby
  (scripts/check.sh:9-12, scripts/check.sh:41, scripts/check.sh:45, scripts/check.sh:338).
- A `git grep` whose exit status matters is run with `|| rc=$?` and a `case` on 0, 1 and anything else, so exit 2 is a
  failure and not "no match" (scripts/check.sh:225-231, scripts/check.sh:234-240).
- Multi-line checks are Ruby or Python run from the script: Ruby stages are `ruby -e '...'` reading the file list on
  stdin (scripts/check.sh:45, scripts/check.sh:213, scripts/check.sh:243), and the longer checks are
  `scripts/check-*.py`, given the list as `xargs -0` arguments or fixed directories (scripts/check.sh:357,
  scripts/check.sh:361, scripts/check.sh:365).

## Check stages

- A stage that fails prints `<stage>: <file>: <message>` to stderr and exits 1; shell stages do it through
  `fail STAGE FILE MESSAGE`, Ruby stages through `abort` with the same three parts
  (scripts/check.sh:13, scripts/check.sh:161, scripts/check.sh:198, scripts/check.sh:249, scripts/check.sh:421).
- A stage that warns without failing starts the line with `warning: ` (scripts/check.sh:139, scripts/check.sh:153,
  scripts/check.sh:133, scripts/check-imports.py:170).
- A stage that needs an optional tool runs it when `command -v` finds it, fails with `<tool> not found; CI must set it
  up` when `CI` is set, and otherwise prints a `SKIP <stage or tool>: ...; CI runs it` line (`them` for the stages
  that need node) (scripts/check.sh:328-334,
  scripts/check.sh:340-353, scripts/check.sh:752-758, scripts/check.sh:784-798).
- A stage that scans a set of files fails when the set is empty, so it cannot pass on nothing (scripts/check.sh:210-212,
  scripts/check.sh:356, scripts/check.sh:812, scripts/check-swallow.py:48, scripts/check-hooks.py:111-114).
- A stage is preceded by a comment that says what it catches or why it exists (scripts/check.sh:141, scripts/check.sh:194,
  scripts/check.sh:264, scripts/check.sh:336).

## Skills

- The frontmatter of `plugin/skills/<name>/SKILL.md` sets `name` to the directory name, then `description`,
  `license: MIT` and `compatibility: "Claude Code"` (plugin/skills/fix-pr/SKILL.md:2-5,
  plugin/skills/pr-cycle/SKILL.md:2-5, plugin/skills/testing-conventions/SKILL.md:2-5).
- A skill that takes an argument sets `argument-hint` after `compatibility` (plugin/skills/fix-pr/SKILL.md:6,
  plugin/skills/pr-cycle/SKILL.md:6).
- A description starts with `Use when`, quoting example phrases the user would type, then says what the skill does
  (plugin/skills/fix-pr/SKILL.md:3, plugin/skills/pr-cycle/SKILL.md:3, plugin/skills/plan-status/SKILL.md:3);
  incident-postmortem and release-changelog say what they do first.
- A `*-conventions` skill lists the files it applies to as a YAML list under `paths:` (plugin/skills/testing-conventions/SKILL.md:6,
  plugin/skills/typescript-conventions/SKILL.md:6, plugin/skills/comments-conventions/SKILL.md:6).
- Only a skill with `context: fork` may set `disallowed-tools` (the Skill fields stage of `scripts/check.sh`; no
  shipped skill does): outside a fork the tools stay removed until the next user message, so the caller cannot edit
  either. A read-only skill that runs in the caller's context says so in its text (plugin/skills/brain-search/SKILL.md:10,
  plugin/skills/plan-status/SKILL.md:10, plugin/skills/setup-check/SKILL.md:11).
- An action skill with ordered steps names them `## <N>. <Title>`, then closes with `## Stop point` followed by
  `## Never` (plugin/skills/fix-pr/SKILL.md:11-43, plugin/skills/pr-cycle/SKILL.md:13-58); implement-backlog's
  headings are unnumbered.
- A skill with several procedures keeps them in `references/` beside its `SKILL.md` and links each by a relative path
  from the step that needs it (plugin/skills/implement-backlog/SKILL.md:13, plugin/skills/implement-backlog/SKILL.md:20,
  plugin/skills/parallel-lanes/SKILL.md:16).
- A skill that treats outside text as untrusted data links `instruction-review/references/untrusted-data.md` as the
  definition (plugin/skills/implement-backlog/SKILL.md:11, plugin/skills/parallel-lanes/SKILL.md:12).

## Agents

- The frontmatter of `plugin/agents/<name>.md` sets `name`, `description`, `tools`, `model` (`sonnet`, except
  security-auditor's `opus`), an optional `effort`, then `maxTurns`, then the optional `omitClaudeMd` or `skills`, in
  that order (plugin/agents/scout.md:2-7, plugin/agents/verifier.md:2-8, plugin/agents/implementer.md:2-8,
  plugin/agents/code-reviewer.md:2-6).
- A description names the task and ends with a `Use ...` sentence saying when to pick the agent
  (plugin/agents/scout.md:3, plugin/agents/verifier.md:3, plugin/agents/implementer.md:3,
  plugin/agents/code-reviewer.md:3).
- The body has `## Output contract`, `## Final status` and `## Self-check before finishing`, in that order
  (plugin/agents/scout.md:21-36, plugin/agents/qa-expert.md:19-44, plugin/agents/docs-writer.md:29-46,
  plugin/agents/security-auditor.md:24-72).
- `## Final status` opens with "The first line of your report is exactly one of:" and lists `DONE`, `REVIEW`,
  `BLOCKED` and `CONTINUING` in that order, and the self-check's first item is that the first line is a final status
  (plugin/agents/scout.md:29-34, plugin/agents/scout.md:38, plugin/agents/qa-expert.md:46,
  plugin/agents/docs-writer.md:48).

## Site pages

- A page names its source with `<meta name="dos-source" content="<path>@<hash>">`; an agents page carries one per
  agent (site/skills/fix-pr.html:21, site/docs/reference/hooks.html:21, site/agents.html:21-34).
- A page sets `<link rel="canonical">` and `og:url` to its own address under `https://msolecki.github.io/developer-os/`
  (site/skills/fix-pr.html:8, site/skills/fix-pr.html:15, site/docs/reference/hooks.html:8,
  site/docs/reference/hooks.html:15).
- A page sets `og:image` to a picture under `assets/og/` on the same site (site/skills/fix-pr.html:16,
  site/docs/reference/hooks.html:16).
- A local path quoted in a page writes its slash as `&#47;`, so the Local paths stage does not match it
  (site/docs/development.html:76, site/docs/contributing.html:66).

## Markdown docs

- A file under `docs/` opens with frontmatter holding `status`, `owner` and `last-verified` (docs/index.md:1-5,
  docs/reference/hooks.md:1-5, docs/product/decisions.md:1-5).
- A link to another doc is relative and may end in a heading fragment, which must match that heading's slug
  (docs/reference/hooks.md:36, docs/reference/agents.md:101).

## Related

- [development.md, The check](../development.md#the-check): the stages that enforce many of these conventions.
- [agents.md](agents.md) and [hooks.md](hooks.md): the contracts the agent and hook conventions serve.
- [decisions.md](../product/decisions.md): why the standard-library, fail-open and ask-never-deny rules exist.
