# Parallel lanes: Stop

Only for a running lane the user asked to stop by name. Run this first, always, before any other command (it runs no git):

```bash
python3 -I "${CLAUDE_PLUGIN_ROOT}/skills/parallel-lanes/lanes.py" stop "<run dir>" <lane>
```

The PID in `pids.txt` is the `sh` wrapper, which leads its own process group; `claude` and everything it started run in that group. The script sends SIGTERM to the group, SIGKILL to what is still alive after 10 s and once more to the whole group (a member that ignored SIGTERM and works outside the worktree is in no listing), and then appends `--- stopped <time>` to the lane's log. It signals only a group it can tie to the lane, through a process whose command line has `claude -p` and the lane's session id or one whose working directory is the lane's worktree. It refuses a lane that is not running, and a `pids.txt` line without a session id. Never `kill` the recorded PID yourself: `claude` would keep editing the worktree, Status would still show the lane as running, and Resume would refuse it.

Then, before the Status row, follow the paragraph of [status.md](status.md) on a repository that is not trusted: the row needs git. Without its yes, say that the lane is stopped and show no row. Otherwise answer with the lane's new Status row: `stopped`, ⚠ `stopped with lanes.py stop`. The lane keeps its worktree, branch and session, so **Resume** can continue it later and **Clean** can remove it.
