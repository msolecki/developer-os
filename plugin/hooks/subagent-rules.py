#!/usr/bin/env python3
"""SubagentStart hook: gives a subagent that can change files rules/delegate.md as additionalContext, since a
subagent never sees the core rules the SessionStart hook prints. Skips the read-only built-in agents (Explore, Plan,
claude-code-guide) and every developer-os agent whose inline `tools:` line names none of Edit, Write, MultiEdit and
NotebookEdit; an agent file with no inline list, or with a YAML block list, gets the rules. Prints nothing
when the file is over CAP. Every error exits 0 with no output. Off with DEVELOPER_OS_DELEGATE_RULES=off or the delegate_rules option set to false.
"""
import json
import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import _devos
except ImportError:
    sys.exit(0)

CAP = 1200
# Claude Code's own read-only agents; not guard_core.READ_ONLY, which scripts/check-agents.py ties to plugin/agents/.
BUILTIN_READ_ONLY = {"Explore", "Plan", "claude-code-guide"}


def read_only(agent, root):
    if agent in BUILTIN_READ_ONLY:
        return True
    m = re.fullmatch(r"developer-os:([a-z0-9-]{1,64})", agent)
    if not m:
        return False
    with open(os.path.join(root, "agents", m.group(1) + ".md"), "rb") as f:
        head = f.read(4096).decode("utf-8", "replace")
    # Only an inline `tools:` list can be read; none, or a YAML block list, reads as an agent that may write.
    tools = re.search(r"^tools:[ \t]*(\S.*)$", head, re.M)
    return bool(tools) and not re.search(r"(?<![A-Za-z])(Edit|Write|MultiEdit|NotebookEdit)\b", tools.group(1))


def main():
    if _devos.off("DEVELOPER_OS_DELEGATE_RULES", "delegate_rules"):
        return
    agent = _devos.field(_devos.read_input(), "agent_type")
    root = os.environ.get("CLAUDE_PLUGIN_ROOT") or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    try:
        if read_only(agent, root):
            return
    except OSError:
        pass  # an unknown developer-os agent gets the rules
    with open(os.path.join(root, "rules", "delegate.md"), "rb") as f:
        body = f.read(CAP + 1)
    if len(body) > CAP:
        return  # check.sh keeps the file under CAP; a larger one is a packaging error, not something to cut
    sys.stdout.write(json.dumps({"hookSpecificOutput": {"hookEventName": "SubagentStart",
                                                        "additionalContext": body.decode("utf-8", "replace")}}))


if __name__ == "__main__":
    try:
        main()
    except Exception:
        try:
            _devos.crashed("subagent-rules")
        except Exception:
            pass  # the crash record is best effort; the hook still fails open (D6)
    sys.exit(0)
