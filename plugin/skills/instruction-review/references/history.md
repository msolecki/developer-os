# History in an instruction file

One definition, used by `developer-os:instruction-review` and `developer-os:docs-sync`.

An instruction file (`AGENTS.md`, `CLAUDE.md`, nested ones, `.claude/rules/*.md`, project agents and skills) is read by an agent as current rules, so history in it reads as a rule.

- History: dates, commit hashes, deploy or run ids, and phrasing that describes a past change rather than a current rule ("until now", "used to", "no longer", "as of").
- Not history: "X no longer exists, do not use it", which is a current rule; and the `commit <short sha>` or `session <YYYY-MM-DD>` evidence of an item under `## Likely agent mistakes here`, which stays.
- The fix: keep the current rule and its reason in the instruction file, and move the history that carries a reason to the project's decision records (`docs/decisions/` or its decision register), naming the record it moves to.
