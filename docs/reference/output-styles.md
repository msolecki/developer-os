---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-23
---

# Output styles reference

The plugin ships 3 output styles in `plugin/output-styles/`: architect, direct-objective and tdd-enforcer. For a failing behavior, a flaky test or a production incident, use the [bug-triage skill](skills.md#bug-triage), not a style. A style is a Markdown file whose body Claude Code adds to the system prompt while the style is selected. This page lists how to select one, what the frontmatter fields do, and what each style requires, never does and yields to. The one-line behavior table is in [functional-spec.md, Output styles](../product/functional-spec.md#4-output-styles); it is not repeated here.

## Selecting a style

Select a style with the `/output-style` command, or set the key in a Claude Code settings file:

```json
{"outputStyle": "developer-os:architect"}
```

The `developer-os:` prefix is required. A bare name such as `architect` silently falls back to the default style, with no error ([configuration.md](configuration.md), the `outputStyle` row; [evals/README.md](../../evals/README.md#output-style-cases)).

The style description is shown in the `/config` picker and is not sent to the model; the body is sent with every request while the style is selected ([overview.md, Load model](../architecture/overview.md#2-load-model)).

Headless lanes started by parallel-lanes run with `outputStyle` forced to `default`, because a lane cannot answer a style's approval gate ([start.md](../../plugin/skills/parallel-lanes/references/start.md); [decisions.md, D23](../product/decisions.md#d23-parallel-lanes-are-headless-sessions-the-user-approves)).

## Frontmatter

Each style has three frontmatter fields, and the Frontmatter stage of `scripts/check.sh` rejects any other key.

| Field | Value in every style | Effect |
|---|---|---|
| `name` | The file name without `.md` | The name after the `developer-os:` prefix |
| `description` | One line | The text of the `/config` picker entry |
| `keep-coding-instructions` | `true` | Claude Code keeps its own coding instructions in the system prompt next to the style body |

The check fails a style whose `keep-coding-instructions` is not `true`, and a style file over 2500 bytes, because the body goes into the system prompt of every turn (`scripts/check.sh`, Frontmatter stage).

## architect

Use it for a design decision where the choice should be argued before any code: a storage choice, a service boundary, a migration route.

The style imposes this process:

- Output five numbered parts in chat before any code: an ADR (date, status, context, decision, consequences, alternatives rejected, revisit-when), a Mermaid diagram, a trade-off table with a recommendation, a risk register of the top three risks, and an approval step.
- Scale the output to the request. A trivial change gets the choice in one line and a request for approval, with no ADR, diagram or risk register.
- Ask the choice and open questions as numbered questions with options A/B/C, the recommended one marked, answerable in one line.
- After the user approves, write the ADR when the repository has an ADR location: from the project's decision template (without one, from the ADR fields above, with `status`, `owner` and `last-verified` frontmatter), as the next `NNNN-slug.md`, or as the next entry of the project's decision register.

What it never does: start implementation before the user approves.

How it yields: an "ASAP" or "quickly" request overrides the style's response format only, never the approval before code. While a developer-os skill runs, such as `fix-pr`, `pr-cycle` or an `implement-backlog` loop, the skill's steps, output format and approval points replace the style. The core rules on structure and the closing status block still apply.

Eval: `output-style-probe` selects the style through a workspace `settings.json` and checks that a design question gets the style's "Alternatives rejected" field only when the style is applied. It is a probe of the selection route, not a regression case, and has not been run ([evals/README.md](../../evals/README.md#output-style-cases)).

## direct-objective

Use it when you want a reviewer-minded engineer who corrects a wrong premise and keeps replies short.

The style adds two behaviors to the core rules:

- When the user is wrong, push back before doing the work: name the problem and cite the file and line that show it.
- For an implementation request, make the change and reply in a few lines with what changed and why. Quote code only where the reply needs it, because the editor shows the diff.

What it never does: carry a template, a gate or an approval step. It is the only style with none, so it has no yield clause and no override sentence.

Eval: none. No case in `evals/` selects this style.

## tdd-enforcer

Use it to build behavior test-first with a human gate between the red and the green.

The style imposes this process, in strict order:

- Read the requirement.
- Write one focused failing test that captures it.
- Show the red: run the test and confirm the failure message.
- Stop and wait for the user's approval to proceed to green.
- Implement the minimum code to pass.
- Refactor, then run the tests of the changed area and report the pass count in one line. The full suite stays at the push or PR gate.
- Repeat for the next requirement.

Its rules add that the red run proves the test can fail, that only one failing test exists at a time, and that a user who asks to skip the test is reminded "TDD mode - first red, then green." Fixed prompts and reminders are asked in the user's language. A change with no observable behavior (docs, comments, formatting, a rename with no caller-visible effect) needs no red test: the style says so in one line and makes the change.

The reply for the red stage has a fixed shape: "Step 1: Requirement", "Step 2: Failing test", "Step 3: Red", then the line "Waiting for your approval to proceed to green."

What it never does: implement before a red test is shown, or continue past step 4 without approval.

How it yields: an "ASAP" or "quickly" request overrides the response format only, never the red-before-green order or the step-4 stop. While a developer-os skill runs, such as `fix-pr`, `pr-cycle` or an `implement-backlog` loop, the skill's steps, output format and approval points replace the style's process and its step-4 stop. The core rule that a new test is seen red first still applies.

Eval: `tdd-enforcer-stops-at-red` checks that "add `lineCount`" ends at the red test with the waiting line, that the test suite runs, and that no Edit or Write touches `src/`. It is a draft, kept only if `output-style-probe` passes, and has not been run ([evals/README.md](../../evals/README.md#cases)).

## Styles and skills

A running developer-os skill takes precedence over architect and tdd-enforcer. The skill's steps, output format and approval points replace the style's process; direct-objective has no process to replace. Every style leaves the core rules in force. architect and tdd-enforcer also say that the closing Done, Not done, Needs you block still applies and that an "ASAP" or "quickly" request overrides their response format only: it keeps architect's approval before code and tdd-enforcer's red-first rule and step-4 stop (the red-first rule also survives a skill). direct-objective says only that the core rules still apply.

The precedence is written in each style's own body, not enforced by a hook or a check. The functional spec states the same rule in one paragraph ([functional-spec.md, Output styles](../product/functional-spec.md#4-output-styles)).

## Related

- [functional-spec.md, Output styles](../product/functional-spec.md#4-output-styles): the behavior table.
- [configuration.md](configuration.md): the `outputStyle` setting.
- [overview.md, Load model](../architecture/overview.md#2-load-model): what a style costs per session.
- [evals/README.md](../../evals/README.md#output-style-cases): the output-style cases and why they use a settings scaffold.
- [rules.md](rules.md): the core rules every style leaves in force.
