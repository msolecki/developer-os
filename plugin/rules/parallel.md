# developer-os parallel-agent rules

Printed at session start because this repository has more than one worktree.

- Run every parallel agent in its own git worktree (`git worktree add`, or the project's worktree script). Two sessions in one checkout corrupt each other's staging, and one's push restarts CI on the other's older state.
- Stage explicit paths, never `git add -A` or `git add .`; if a checkout is shared anyway, commit with `git commit -F <msg-file> -- <paths>`. Re-run `git status` right before the first edit.
- Two sessions share a checkout anyway: before a commit, a branch switch or an edit of a file the other may hold, tell that session (`ListAgents`, `SendMessage`) and wait for its answer before a commit or switch. If the message cannot be delivered: for an edit, check `git status` right before and after it and tell the user which session you could not reach; for a commit or switch, stop and ask the user.
- No `git stash` in a lane: worktrees share one stash; compare with `git show HEAD:<path>` instead.
- One orchestrator owns push and integrate. Lanes produce commits inside their worktree and stop there; they do not push, merge, or rebase shared branches.
- Before dispatching parallel agents, state which worktree each one gets; "both in the main repository" is the failure above.
- When the project provisions per-worktree resources (ports, a compose project name, an environment file), use those, not the defaults, and release them with the project's cleanup command when the branch is done.
- After integrating lanes, run the repository-wide gate on the result. Resume an interrupted lane only through parallel-lanes' Resume mode; otherwise start a fresh, smaller one.

