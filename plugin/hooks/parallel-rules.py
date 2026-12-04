#!/usr/bin/env python3
"""SessionStart hook (startup, clear, compact, resume): prints rules/parallel.md when the session's repository has
more than one git worktree, so the parallel-agent rules load where they apply instead of in every session's core.
Prints nothing outside a git repository or with a single worktree. Every error exits 0 with no output.
Off with DEVELOPER_OS_PARALLEL_RULES=off.
"""
import os
import re
import subprocess
import sys

CAP = 1800


def field(text, key):
    m = re.search(r'"%s"\s*:\s*"([^"]*)"' % key, text)
    return m.group(1) if m else ""


def worktrees():
    r = subprocess.run(("git", "worktree", "list", "--porcelain"), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    if r.returncode != 0:
        return 0
    return sum(1 for line in r.stdout.splitlines() if line.startswith(b"worktree "))


def main():
    if os.environ.get("DEVELOPER_OS_PARALLEL_RULES") == "off":
        return
    text = sys.stdin.buffer.read().decode("utf-8", "replace").replace("\n", " ")
    cwd = field(text, "cwd")
    if cwd:
        os.chdir(cwd)
    if worktrees() < 2:
        return
    root = os.environ.get("CLAUDE_PLUGIN_ROOT") or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    with open(os.path.join(root, "rules", "parallel.md"), "rb") as f:
        body = f.read(CAP + 1)
    if len(body) > CAP:
        return  # check.sh keeps the file under CAP; a larger one is a packaging error, not something to cut
    sys.stdout.buffer.write(body)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass
    sys.exit(0)
