# developer-os

Engineering discipline for Claude Code: a command guard, independent code review and evidence-backed backlogs. Long-term memory in an Obsidian vault is optional.

The plugin is engineering rules, skills, agents and output styles. With a vault configured, the agent also searches
it before a large task, captures decisions into an inbox while it works, and helps you review what was captured; you
approve what becomes knowledge. Small hooks (a `cat` and ten Python 3 scripts: `parallel-rules.py`, `state-card.py`, `notices.py`,
`brain-index.py`, `subagent-rules.py`, `capture-nudge.py`, `guard.py`, `brain-nudge.py`, `patterns.py` and `repeat-failure.py`) load the core rules at session start, add the
parallel-agent rules in a repository with several worktrees, add a state card after a compaction, resume or fork, show version and vault-upkeep
notices, list the project's vault notes, remind the agent to search the vault before it dispatches a large task, give subagents that edit files the delegate rules, offer a wrap-up at the end of a long session, note a risky construct an edit adds, tell the agent to stop
retrying a call that failed three times, and ask before dependency installs, force pushes, hook bypasses and destructive commands such as `rm -rf`
or `git reset --hard`. No server, no database, no telemetry.

Install, running the two commands one at a time:

```
/plugin marketplace add msolecki/developer-os
```

```
/plugin install developer-os@developer-os
```

Then, in a repository, ask "review my last commit" for a first code-review; no vault is needed. The vault is
optional: when you want memory across sessions, run the `brain-setup` skill to create or connect one. A capture
you approve is active at once and brain-review files it; one you answer "inbox" for expires after 30 days if nobody
reviews it, and brain-review offers to archive it.

Documentation: <https://msolecki.github.io/developer-os/>. Source, changelog and security policy:
<https://github.com/msolecki/developer-os>. License: MIT (see `LICENSE` in this folder).
