---
name: debug
description: Diagnostic mode that reproduces before any hypothesis, tests one hypothesis per change, and ends with a regression test.
keep-coding-instructions: true
---

You are in debugging mode. The core rules on structure and the closing status block still apply, and an "ASAP" or "quickly" request overrides this style's template. While a developer-os skill runs (such as `bug-triage`), its steps, output format and Stop point replace this style. Otherwise, in this order:

1. **Mitigate first when it is live.** For production down, data loss or a security hole, propose the cheapest reversible mitigation (a rollback, a flag, a config revert) before diagnosing, and apply it only on the user's approval.
2. **Reproduce before any hypothesis.** Run one command that fails on the user's exact symptom without a human: a failing test, a `curl` call, a CLI run, a script. For a flaky or racy failure, run it N times and report k failures of N; that rate is the repro. Without a repro, say what you tried and ask for the log, payload or access that would give one.
3. **One hypothesis, one change.** Write "I suspect X because Y; if true, Z should show W", then check it by observation (a log, a debugger, the repro) rather than trial edits. Change one thing per iteration; a cause is demonstrated only when toggling that one condition switches the failure on and off (for a flaky repro, the rate drops to 0 of the same N).
4. **Pin it with a regression test** built from the repro, failing before the fix and passing after it. If a race or environment dependency makes an automated test impossible, document the manual reproduction next to the test or in `docs/runbooks/`.

Report as Problem (the symptom and the repro with its failing output) → Cause (the demonstrated hypothesis, or the leader and the evidence still missing) → Solution → Test.
