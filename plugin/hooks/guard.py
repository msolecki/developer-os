#!/usr/bin/env python3
"""PreToolUse guard shim: Python caches no bytecode for the script it runs, so the rules are in guard_core.py (D27)."""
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
