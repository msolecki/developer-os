# Parallel lanes: Clean

For a run the user is done with: integrated, or abandoned with lanes left in Needs you, failed or stopped.

In a repository that is not trusted ([integrate.md](integrate.md) step 1 says how to read that), first run `python3 -I "${CLAUDE_PLUGIN_ROOT}/skills/parallel-lanes/lanes.py" programs "<repository root>"`: when it prints a line (a config key, a hook file or a nested repository) the user has not said yes to in this session, show every line and stop for a yes before any other git command, the script's `clean` included. On any other failure, stop too.

Print the plan, which changes nothing:

```bash
python3 -I "${CLAUDE_PLUGIN_ROOT}/skills/parallel-lanes/lanes.py" clean "<run dir>"
```

It prints one line per lane worktree under `.worktrees/<run>/`. A `keep` line names its reason: a running lane (stop it first), a HEAD that is not on the lane's branch (detached or switched; commits made there may be on no branch once the worktree is gone, so keep them on a branch first), uncommitted changes, a `.git` file that is not the one `git worktree add` wrote, or another registered worktree inside it (where its directory is ignored, its uncommitted files do not show in `git status`; remove the inner worktree first). A `remove` line says whether the lane's branch is deleted (it has no commit past the base commit) or kept (it has commits past the base, which stay on the branch), and whether the lane could still be resumed (a `BLOCKED` or `REVIEW` one with `--unblocked`; a lane `resume` would refuse, such as one never launched or with a changed prompt, gets no such note). The integration worktree is never removed here; remove it as [merge.md](merge.md) says.

Show the plan, then ask once: **Remove these N worktrees? A: yes  C: no.** Name the lanes that could still be resumed, because removing their worktrees ends them. Run only after A:

```bash
python3 -I "${CLAUDE_PLUGIN_ROOT}/skills/parallel-lanes/lanes.py" clean "<run dir>" --apply
```

It works out the plan again and acts on that result. Before it removes a worktree, it copies the lane's report into the run directory as `REPORT-<lane>.md`. It removes with `git worktree remove`, never `--force`, so a worktree that changed since the plan stays. It deletes only the empty branches. The run directory stays. A line on stderr and exit 1 name what it could not remove; list those under Needs you.

After a successful `--apply` of a finished or abandoned run (nothing left to resume), delete the `## parallel-lanes` section of `docs/plans/.devos-state.md`, and the file only when no section is left. When a `keep` line or an error leaves a lane that could still be resumed, keep the section and say so.
