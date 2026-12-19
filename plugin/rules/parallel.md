# developer-os parallel-agent rules

Printed because this repository has more than one worktree.

- Every parallel agent gets its own git worktree (`git worktree add`, or the project's script): two sessions in one checkout corrupt each other's staging.
- Run `git status` right before the first edit. In a shared checkout follow the core rule (explicit paths, `git commit -F <msg-file> -- <paths>`, announce and wait).
- No `git stash` in a lane (worktrees share one stash); compare with `git show HEAD:<path>`.
- One orchestrator pushes and integrates. Lanes commit inside their worktree; they never push, merge or rebase shared branches.
- A lane run as a subagent is `developer-os:implementer`, never `general-purpose`; its brief carries a `Check`, or `Manual:` for docs.
- After a merge, rebase or codegen, read each changed file again before editing it.
- Use the project's per-worktree resources (ports, compose name, env file), and release them with its cleanup command.
- Integrate in a separate worktree and branch (`git worktree add <dir> -b integrate/<run> <base>`), never the main checkout or default branch; run the full suite there. Resume a lane only through parallel-lanes' Resume mode; otherwise start a fresh, smaller one.
- Before porting stale work, search the base for a commit that settled it (`git log -S '<identifier>' origin/<base>`). A conflict whose base side says the opposite means the work is obsolete: stop and ask.
- Before merging the base into a worktree branch, fetch; `git log <branch>..origin/<branch>` must be empty, else fast-forward first.
- Before cleanup after a squash merge, `git log <pushed-head>..<branch>` and `git status --short` must be empty; else keep the branch and name what the base lacks.
