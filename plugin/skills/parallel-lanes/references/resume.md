# Parallel lanes: Resume

For a lane cut off by a usage limit, a crash, `--max-turns`, its budget or **Stop**: its process has finished and its report is missing or starts with `CONTINUING`, whatever its `EXIT` line says. A `DONE` report is final and is never resumed. A `BLOCKED` or `REVIEW` lane is resumed only after the user has dealt with what it reported (the secret is set, the question answered): Status does not list it as resumable, so offer it only when the user asks to continue it, show its report, and pass `--unblocked`.

In a repository that is not trusted ([integrate.md](integrate.md) step 1 says how to read that), first run `python3 -I "${CLAUDE_PLUGIN_ROOT}/skills/parallel-lanes/lanes.py" programs "<repository root>"`: when it prints a line (a config key, a hook file or a nested repository) the user has not said yes to in this session, show every line and stop for a yes before any other git command. On any other failure, stop too.

Show the lane's Status row, its ⚠ line and the command below, then ask: **Resume <lane>? A: yes  C: no.** The question says that the resumed run is started with the lane's `budget_usd` again, so it may spend up to that on top of what the Cost column shows. Run only after A:

```bash
python3 -I "${CLAUDE_PLUGIN_ROOT}/skills/parallel-lanes/lanes.py" resume "<run dir>" <lane>
```

For a `BLOCKED` or `REVIEW` lane add `--unblocked` after the lane name, and only after that yes: without the flag the script refuses it. With it, the script renames the old report to `REPORT-<lane>.unblocked-<n>.md` in the lane's worktree and tells the lane that the block was lifted and a new report is due, so Status no longer shows the old block.

It refuses a run directory that git tracks, or that is reached through or holds a symlink: it may have come with the repository, so show the refusal and stop. It also refuses when `LANES.md`, `lanes.json` or the lane's own prompt changed since launch (another lane's prompt does not count), when `pids.txt` holds no session id for the lane (a line counts only with a lane name, a numeric PID and a UUID), when the lane is still running (a `claude` left in its process group after a killed wrapper counts: end it with **Stop**), when its report is `DONE` (or `BLOCKED` or `REVIEW` without `--unblocked`), when the lane has no worktree at `.worktrees/<run>/<lane>`, and when the worktree's `.git` file changed. Otherwise the lane continues its own session in its worktree with the permission mode, tools, deny list and budget of the unchanged `lanes.json`, and without the project's settings, hooks and MCP servers unless it says `"trusted": true` (a run launched before that key existed counts as not trusted); Status reads the new PID, the last `pids.txt` line for the lane. A lane the script refuses to resume for a missing session id or a changed file goes to Needs you.
