# Where the backlog and plans are read and written

A git-ignored file exists only in the checkout that wrote it: a linked worktree does not hold it, and removing that worktree deletes it. So a skill running in a linked worktree does not take its own copy:

- Read and write the git-ignored `Backlog:` paths (default `TODO.md` and `TODO-done.md`) and the git-ignored planning location (default `docs/plans/`, `approved/` included) in the main checkout: the first entry of `git worktree list`. Use full paths, and say which checkout you read or wrote.
- `docs/plans/.devos-state.md` and the run directories (`docs/plans/lanes/`, `docs/plans/.devos-audit/`) stay in the current worktree.
- A path git does not ignore (`git check-ignore -q <path>` exits 1) belongs to its branch: read and write it in the current checkout.
- When that first entry is a bare repository, use the current checkout.
- From a worktree, the guard passes writes to the main checkout only for `docs/plans/`, the TODO files and the `Backlog:` paths, so a write to a custom planning location there gets the guard's question.
