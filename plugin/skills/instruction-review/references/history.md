# History in an instruction file

One definition, used by `developer-os:instruction-review` and `developer-os:docs-sync`.

An instruction file (`AGENTS.md`, `CLAUDE.md`, nested ones, `.claude/rules/` and its subdirectories, project agents and skills) is read by an agent as current rules, so history in it reads as a rule.

- History: dates, commit hashes, deploy or run ids, and phrasing that describes a past change rather than a current rule ("until now", "used to", "no longer", "as of").
- Not history: "X no longer exists, do not use it", which is a current rule; the `commit <short sha>` or `session <YYYY-MM-DD>` evidence of an item under `## Likely agent mistakes here`, which stays; and a line that ends in the provenance marker `<!-- provenance -->`, which the project keeps on purpose.
- The fix: keep the current rule and its reason in the instruction file, and move the history that carries a reason to the project's decision records (`docs/decisions/` or its decision register), naming the record it moves to.

The probe lists the candidates from the project root. Each hit is a warning to judge against the definition above, not a verdict:

```sh
# Commit hashes (7 or more hex digits with at least one letter, so a plain number is no hit), ISO dates and past-change
# phrasing in the agent briefings; a line that ends in the provenance marker is skipped.
rg -n --hidden -g 'AGENTS.md' -g 'CLAUDE.md' -g '**/.claude/rules/**/*.md' -g '**/.claude/agents/*.md' -g '**/.claude/skills/*/SKILL.md' -e '\b(?:[a-f][0-9a-f]{6,}|[0-9][a-f][0-9a-f]{5,}|[0-9]{2}[a-f][0-9a-f]{4,}|[0-9]{3}[a-f][0-9a-f]{3,}|[0-9]{4}[a-f][0-9a-f]{2,}|[0-9]{5}[a-f][0-9a-f]+|[0-9]{6,}[a-f][0-9a-f]*)\b' -e '\b20[0-9]{2}-[0-9]{2}-[0-9]{2}\b' -e '(?i)dowód:|evidence:|until now|used to|no longer|\bas of\b|seen 20' . | rg -v '<!-- provenance -->\s*$'
```

Exit 0 lists candidates and exit 1 means none, but the exit status is the filter's: any message on stderr means `rg` failed and the probe did not run. Expected hits that stay: the evidence of the items under `## Likely agent mistakes here`, and in a project made from the developer-os template, the opening comment of its `AGENTS.md`, which names the phrasing it forbids.
