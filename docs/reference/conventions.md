---
status: current
owner: Mateusz Solecki
last-verified: 2026-12-09
---

# Conventions

Rules the code in this repository follows consistently, each with the place it was read from. The standard-library
and no-network rule for the plugin's Python is D2 in [decisions](../product/decisions.md) and is not repeated here.

## Tests

- One POSIX `sh` file per unit, `tests/<unit>.test.sh`, opening with a comment that names what it tests and the line
  `Run from anywhere: sh tests/<name>.test.sh` (tests/notices.test.sh:1-3).
- A test makes its temporary directory with `mktemp -d` and removes it with `trap ... EXIT` (tests/notices.test.sh:5-6).
- A case reports through `check LABEL GOT EXPECTED`, which prints `ok   <label>` or `FAIL <label>: expected …, got …`
  and sets `failed`; the file ends with `exit $failed` (tests/notices.test.sh:13-15, tests/notices.test.sh:224).
- A hook runs under `env -i` with `PATH`, fake home, plugin root, data and config directories, the variables the case
  sets, and `DEVELOPER_OS_HOOK_TRACE=1`, so a crash prints its traceback and cannot pass as a silent case
  (tests/notices.test.sh:25-30).

## Python

- Every hook's `__main__` block calls `main()` inside `except Exception`, records the crash with
  `_devos.crashed("<hook>")` and exits 0, so a defect never blocks the session (plugin/hooks/notices.py:179-188).
- A module opens with a docstring that states the event or command it serves, what it does and where it stops
  (plugin/hooks/repeat-failure.py:2-15).
