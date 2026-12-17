# History in an instruction file

One definition, used by `developer-os:instruction-review` and `developer-os:docs-sync`.

An instruction file (`AGENTS.md`, `CLAUDE.md`, nested ones, `.claude/rules/*.md`, project agents and skills) is read by an agent as current rules, so history in it reads as a rule.

- History: dates, commit hashes, deploy or run ids, and phrasing that describes a past change rather than a current rule ("until now", "used to", "no longer", "as of").
- Not history: "X no longer exists, do not use it", which is a current rule; the `commit <short sha>` or `session <YYYY-MM-DD>` evidence of an item under `## Likely agent mistakes here`, which stays; and a line that ends in the provenance marker `<!-- provenance -->`, which the project keeps on purpose.
- The fix: keep the current rule and its reason in the instruction file, and move the history that carries a reason to the project's decision records (`docs/decisions/` or its decision register), naming the record it moves to.

The probe lists the candidates from the project root. Each hit is a warning to judge against the definition above, not a verdict:

```sh
# Commit hashes, ISO dates and past-change phrasing in the agent briefings; a line with the provenance marker is skipped.
rg -n --hidden -g 'AGENTS.md' -g 'CLAUDE.md' -g '**/.claude/rules/*.md' -g '**/.claude/agents/*.md' -g '**/.claude/skills/*/SKILL.md' -e '\b[0-9a-f]{7,40}\b' -e '\b20[0-9]{2}-[0-9]{2}-[0-9]{2}\b' -e '(?i)dowód:|evidence:|until now|used to|no longer|seen 20' . | rg -v -F '<!-- provenance -->'
```
