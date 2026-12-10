#!/usr/bin/env python3
"""PreToolUse guard for Bash, Monitor, PowerShell, Edit, Write, MultiEdit, NotebookEdit and WebFetch: the rules are
in guard_core.py.

Python never caches the bytecode of the script it runs, and this hook runs before nearly every tool call, so this
file only imports guard_core (whose bytecode is cached in __pycache__) and runs it. The hook directory is put on
sys.path by hand, since `python3 -I` leaves the script's own directory out. Fail-open: an import or run error
prints nothing on stdout and exits 0, so the normal permission flow applies; _devos.crashed() leaves a trace of it
(`${CLAUDE_PLUGIN_DATA}/errors.jsonl`, DEVELOPER_OS_HOOK_TRACE=1 for the traceback, DEVELOPER_OS_GUARD_LOG=off).
"""
import os
import sys

if __name__ == "__main__":
    try:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import guard_core
        guard_core.main()
    except Exception:
        try:
            import _devos
            _devos.crashed("guard")
        except Exception:  # no _devos either: the trace still reaches a test that asks for it
            if os.environ.get("DEVELOPER_OS_HOOK_TRACE") == "1":
                import traceback
                sys.stderr.write(traceback.format_exc())
    sys.exit(0)
