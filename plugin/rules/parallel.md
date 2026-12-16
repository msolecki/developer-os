# developer-os parallel-agent rules

Printed at session start because this repository has more than one worktree.

- Run every parallel agent in its own git worktree (`git worktree add`, or the project's worktree script). Two sessions in one checkout corrupt each other's staging, and one's push restarts CI on the other's older state.
- Re-run `git status` right before the first edit. A shared checkout follows the core rule (explicit paths, `git commit -F <msg-file> -- <paths>`, announce and wait); name the unreachable session to the user.
- No `git stash` in a lane: worktrees share one stash; compare with `git show HEAD:<path>` instead.
- One orchestrator owns push and integrate. Lanes produce commits inside their worktree and stop there; they do not push, merge, or rebase shared branches.
- Dispatch a lane that runs as a subagent as `developer-os:implementer`, never `general-purpose` (it runs on the session's model); its brief carries a `Check`, or `Manual:` for a docs lane.
- The session that merges, rebases or runs codegen reads each changed file again before editing it.
- Before dispatching parallel agents, state which worktree each one gets; "both in the main repository" is the failure above.
- When the project provisions per-worktree resources (ports, a compose project name, an environment file), use those, not the defaults, and release them with the project's cleanup command when the branch is done.
- Integrate lanes in their own worktree and branch (`git worktree add <dir> -b integrate/<run> <base>`), never in the main checkout or on the default branch, then run the full suite there. Resume an interrupted lane only through parallel-lanes' Resume mode; otherwise start a fresh, smaller one.
