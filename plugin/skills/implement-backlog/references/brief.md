# Implement backlog: the delegate brief

- Size the brief by the item's `Size`:
  - S: the objective, the item's `Where`, its `Check`, and the report contract;
  - M: also its `Done when` and the files the delegate must not touch;
  - L: when `docs/plans/approved/<ID>.md` exists (a plan the user approved), brief the item as M with that plan. Otherwise the delegate writes a plan only and stops with `REVIEW`.
  - With a git-ignored backlog a worktree cannot read it, so every brief, whatever the `Size`, carries the full item text: `Where`, `Problem`, `Fix`, `Done when`, `Check` and every `Amended` and `Unverified` line, inside the untrusted-data fence that [untrusted-data.md](../../instruction-review/references/untrusted-data.md) defines, one fence per item.
- Dispatch every delegate as the `developer-os:implementer` agent, never a general-purpose one. Launch it for `S` and `M` items with `model: "sonnet"`; pass the session's model for `L` items and items the triage marked hard.
- Every brief names the worktree: the delegate's own, or for a sequential item the batch checkout itself.
- Every brief carries the constraints: commit the item's change in your worktree, and only there; never push, merge, rebase or switch branches; install no dependencies; stage explicit paths only; do not edit the backlog or an existing file the `Check` runs (a test file the `Check` requires and the item creates is the delegate's to write); run every `Check` and the fast check from your worktree root.
- When the item's `Check` is the project's whole gate (triage point 2), the brief also asks for a test that fails without the fix and pins `Done when`, and the `DONE` report names that test and its actual output beside the gate's.
- Every brief carries the shell and edit rules: one operation per Bash call, no `cd X &&`, no `$(…)`, no heredoc scripts, no `git checkout --` or `git restore`; read a file with the Read tool before you Edit it (`cat` or `sed` output does not count); a command refused by a hook or the classifier is final, so report it instead of retrying another shape.
- Every brief ends with the final-status contract: the report's first line is `DONE` (with the `Check` command and its actual output), `REVIEW`, `BLOCKED` (with `Unblock owner: user | orchestrator | <item ID>`, and the command and actual output that show the block) or `CONTINUING`. Transient failures (network, timeout, a flaky test) are retried at most twice; failures only a person can fix (authentication, quota, a missing secret, an unclear spec) are `BLOCKED` at once.

## Read the reports

1. Read the first line of each report. Without a final status, send it back once; a second miss counts as `BLOCKED`, `Unblock owner: orchestrator`.
2. `DONE`: run the item's `Check` yourself with the delegate's worktree root as the working directory (`git -C <worktree>`, `pnpm -C <worktree>` or the tool's own working-directory option, not `cd <worktree> &&`; never by path from another checkout), then once more on the batch branch after integrating. A sequential item runs it once, in the current checkout.
3. `REVIEW`: show the plan to the user and ask: approve or reject. On approval, save it as `docs/plans/approved/<ID>.md` (a subdirectory, so it is never read as the project's active plan) and dispatch the item again as M with it. On rejection or no answer, list it under Needs you (to amend or close the item), stop that item for this run, and write `Awaiting: plan decision since <YYYY-MM-DD>` under it where its `Owner` line is removed (see Implement and validate in SKILL.md), so the next run does not dispatch it again.
4. `BLOCKED`: with `Unblock owner: user`, stop that item and list it under Needs you; with `Unblock owner: <item ID>`, release its claim and propose a `Blocked by: <item ID>` line under Needs you; with `Unblock owner: orchestrator`, dispatch it once more with the missing input, and treat a second `BLOCKED` as `user`.
5. `CONTINUING`: dispatch the same item again with what resumes it.
