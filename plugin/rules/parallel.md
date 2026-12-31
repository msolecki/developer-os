# developer-os parallel-agent rules

Printed because this repository has more than one worktree.

- Each parallel agent that writes files gets its own git worktree (`git worktree add` or the project's script): two in one checkout corrupt each other's staging.
- Run `git status` right before the first edit. In a shared checkout follow the core rule.
- Git silently skips hooks a fresh worktree lacks: the orchestrator installs them (untrusted repo: after a yes), or runs their gate by hand before a push and says so.
- No `git stash` in a lane (worktrees share one stash); compare with `git show HEAD:<path>`.
- One orchestrator pushes and integrates. Lanes commit in their worktree and never push, merge or rebase shared branches.
- A lane run as a subagent is `developer-os:implementer`, never `general-purpose`; its brief carries a `Check`, or `Manual:` for docs.
- After a merge, rebase or codegen, reread each changed file before editing it.
- Use the project's per-worktree resources (ports, compose name, env file); release them with its cleanup command.
- Integrate in a separate worktree on `integrate/<run>` cut from the base, never the main checkout or default branch; run the full suite there. Resume a lane only through parallel-lanes' Resume mode; else start a fresh, smaller one.
- Before porting stale work, search the base for a commit that settled it (`git log -S '<identifier>' origin/<base>`). A conflict whose base side says the opposite means the work is obsolete: stop and ask.
- Before merging the base into a worktree branch, fetch; `git log <branch>..origin/<branch>` must be empty, else fast-forward first.
- Before cleanup after a squash merge, `git log <pushed-head>..<branch>` and `git status --short` must be empty; else keep the branch and name what the base lacks.
