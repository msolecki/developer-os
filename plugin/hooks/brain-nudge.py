#!/usr/bin/env python3
"""PreToolUse hook: at the first Agent or Workflow dispatch of a session without a brain-search, reminds the agent to
run it; fails open. See docs/reference/hooks.md."""
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import _devos
    import _vault
except ImportError:
    sys.exit(0)

TOOLS = {"Agent": "an Agent dispatch", "Workflow": "a Workflow run"}
# Look-ups and reviews of finished work start no large task: they neither get the reminder nor spend the session's one marker.
LOOKUPS = {"Explore", "claude-code-guide", "statusline-setup", "web-fetch",
           "developer-os:scout", "developer-os:research-analyst",
           "developer-os:architecture-reviewer", "developer-os:code-reviewer", "developer-os:database-reviewer",
           "developer-os:frontend-reviewer", "developer-os:infra-reviewer", "developer-os:performance-engineer",
           "developer-os:security-auditor", "developer-os:verifier"}


def main():
    # The vault reminders share brain-index's switch.
    if _devos.off("DEVELOPER_OS_BRAIN_INDEX", "brain_index"):
        return 0
    data = _devos.read_input()
    why = TOOLS.get(_devos.field(data, "tool_name"))
    if not why:
        return 0
    args = data.get("tool_input")
    kind = args.get("subagent_type") if isinstance(args, dict) else None
    if isinstance(kind, str) and kind in LOOKUPS:
        return 0
    msg = _vault.search_nudge(data, why)
    if msg:
        # additionalContext alone: the tool runs with no prompt and the text reaches the model (D6).
        _devos.emit_context("PreToolUse", msg)
    return 0


if __name__ == "__main__":
    try:
        code = main()
    except Exception:
        code = 0
        try:
            _devos.crashed("brain-nudge")
        except Exception:
            pass  # the crash record is best effort; the hook still fails open (D6)
    sys.exit(code)
