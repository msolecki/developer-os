---
name: testing-conventions
description: Use when about to write tests or cover code with tests (*.test.*, *.spec.*, *_test.go, test_*.py, tests/, e2e/); load it first, also to review tests. Pin the contract, absolute-instant fixtures.
license: MIT
compatibility: "Claude Code"
paths:
  - "**/*.test.*"
  - "**/*.spec.*"
  - "**/*_test.go"
  - "**/test_*.py"
  - "**/*_test.py"
  - "**/*_test.ts"
  - "**/*Test.php"
  - "__tests__/**"
  - "**/__tests__/**"
  - "tests/**"
  - "**/tests/**"
  - "e2e/**"
  - "**/e2e/**"
---

# Tests - pin the contract, remove the ambient dependency

- A test pins the contract, not current behavior. If a test "passes after fixing the test," verify that you did not encode a bug; a red test may describe the correct contract.
- A fixture must pin an absolute instant (`2030-01-01T08:00:00Z`), never a local-time literal. An ambient-timezone fixture hides a contract mismatch until CI runs in a different timezone from your machine.
- An absolute instant that the code compares with the real clock expires on that date: pin the clock (`vi.setSystemTime`, an injected `now`) or make it relative to now. When a suite turns red on a date and not on a change, grep the fixtures for dates near today.
- A test that fails only in the full run on a shared database is order-dependent, not flaky: reproduce it with a forced `--testSequencer` order, fix the leaking suite, confirm under the same order.
- A handler captured from `process.once` ignores a second call by itself: assert registration through `process.on` before testing re-entry.
- Do not edit source while e2e runs against a `next dev` webServer; every save recompiles the server under test.
- Mock a module with a partial built on the original (the real module with only the faked member replaced), never an exhaustive hand-written stub. A stub with fixed bounds is a latent failure that fires the day the module gains a member, and one new member can break every suite that stubs it.
- A regression test must fail on the unfixed code: run it before the fix and see it red. A test written after the fix and only ever seen green may not exercise the bug at all.
- Do not fake the boundary that could be wrong. A fake database that returns ready records hides a broken query; test that path against a real test database or the real call.
- A failure message names the missing record or shows the actual response, so the next reader can fix it without rerunning. Never raise retries or timeouts to hide a flaky test; find the race instead.
- A test of new behavior is seen red by writing it first and running it against the unchanged code; this order needs no breaking edit. A test that pins existing behavior is seen red by mutating the code with one edit, running the test, then undoing that same edit by hand. Never revert with `git checkout`, `git restore` or `git stash`: they discard or hide other uncommitted work, and a command guard may block them. In auto mode the classifier may refuse the breaking edit; then do not retry it in another shape, but ask the user to allow it or to run it.
- A convention the project documents (its `docs/reference/conventions.md`, a decision record) wins over a rule here on layout and tooling: file names, the mock library, the fixture format. It never permits a regression test that was not seen red, a skipped test or a raised retry to hide a flake.

Examples and probes for your language: `references/<lang>.md` beside this file (`typescript`, `python`, `go`, `php`); read the one for the code at hand.
