#!/usr/bin/env python3
"""D10, the per-session budget: what this plugin puts in every session's context, capped and printed.

Run from the repository root (or name it). Claude Code caps each hook's output at 10,000 characters on its own, even
when several hooks run for the same event (D30), so every SessionStart output is checked against that limit alone:
core.md at most CORE_CAP bytes, rules/parallel.md at most parallel-rules.py's CAP, and the CAP of parallel-rules.py,
state-card.py and brain-index.py each at most HOOK_LIMIT. The SubagentStart hook subagent-rules.py is checked the same
way (rules/delegate.md at most its CAP, the CAP at most HOOK_LIMIT); it loads into subagents, so the session budget
leaves it out. Each agent description is at most AGENT_CAP characters:
all of them load into every session's Agent tool listing. The skill descriptions' own caps are in the Frontmatter
stage of scripts/check.sh; their model-visible total is only counted here.

Prints one budget line on stderr: the most a session loads (core, parallel rules, the brain index and the state card,
which both run on compact, the skill and agent descriptions) and about a quarter of that in tokens.
notices.py is not counted: it has no cap and prints a few lines.
"""
import ast
import glob
import os
import sys

HOOK_LIMIT = 10000
CORE_CAP = 7100
AGENT_CAP = 450


def cap(path):
    """The module-level CAP constant of a hook, also from a tuple assignment (CAP, X = 3000, 25), or None."""
    with open(path, encoding="utf-8") as fh:
        tree = ast.parse(fh.read(), path)
    for node in tree.body:
        if not isinstance(node, ast.Assign) or len(node.targets) != 1:
            continue
        t, v = node.targets[0], node.value
        pairs = zip(t.elts, v.elts) if isinstance(t, ast.Tuple) and isinstance(v, ast.Tuple) else [(t, v)]
        for name, value in pairs:
            if isinstance(name, ast.Name) and name.id == "CAP" and isinstance(value, ast.Constant) \
                    and type(value.value) is int:
                return value.value
    return None


def frontmatter(path):
    """The one-line `key: value` pairs of a file's frontmatter, quotes removed."""
    with open(path, encoding="utf-8") as fh:
        lines = fh.read().splitlines()
    out = {}
    if not lines or lines[0] != "---":
        return out
    for line in lines[1:]:
        if line == "---":
            break
        key, sep, value = line.partition(":")
        if not sep or line[:1].isspace():
            continue
        value = value.strip()
        if len(value) > 1 and value[0] == value[-1] == "'":
            value = value[1:-1].replace("''", "'")
        elif len(value) > 1 and value[0] == value[-1] == '"':
            value = value[1:-1].replace('\\"', '"')
        out[key.strip()] = value
    return out


def description(path, errs):
    d = frontmatter(path).get("description", "")
    if not d or d[0] in ">|":
        errs.append("size: %s: description is not on one line, so the budget cannot count it" % path)
        return 0
    return len(d)


def main(root):
    os.chdir(root)
    errs = []
    core = os.path.getsize("plugin/rules/core.md")
    if core > CORE_CAP:
        errs.append("size: plugin/rules/core.md: %d bytes, limit %d; move a conditional rule out (see rules/parallel.md)"
                    % (core, CORE_CAP))
    caps = {}
    for hook in ("parallel-rules", "state-card", "brain-index", "subagent-rules"):
        p = "plugin/hooks/%s.py" % hook
        caps[hook] = cap(p)
        if caps[hook] is None:
            errs.append("size: %s: no module-level CAP = <int>" % p)
        elif caps[hook] > HOOK_LIMIT:
            errs.append("size: %s: CAP %d is over Claude Code's %d-character limit on one hook's output"
                        % (p, caps[hook], HOOK_LIMIT))
    parallel = os.path.getsize("plugin/rules/parallel.md")
    if caps["parallel-rules"] is not None and parallel > caps["parallel-rules"]:
        errs.append("size: plugin/rules/parallel.md: %d bytes, parallel-rules.py cap %d" % (parallel, caps["parallel-rules"]))
    delegate = os.path.getsize("plugin/rules/delegate.md")
    if caps["subagent-rules"] is not None and delegate > caps["subagent-rules"]:
        errs.append("size: plugin/rules/delegate.md: %d bytes, subagent-rules.py cap %d" % (delegate, caps["subagent-rules"]))
    agents = 0
    for p in sorted(glob.glob("plugin/agents/*.md")):
        n = description(p, errs)
        agents += n
        if n > AGENT_CAP:
            errs.append("size: %s: description is %d characters, limit %d" % (p, n, AGENT_CAP))
    skills = 0
    for p in sorted(glob.glob("plugin/skills/*/SKILL.md")):
        if frontmatter(p).get("disable-model-invocation") != "true":
            skills += description(p, errs)
    for e in errs:
        print(e, file=sys.stderr)
    if errs:
        return 1
    session = core + caps["parallel-rules"] + caps["state-card"] + caps["brain-index"] + skills + agents
    print("budget: a session loads at most %d characters, about %d tokens: core rules %d bytes (cap %d), parallel rules"
          " <= %d, state card <= %d, brain index <= %d, skill descriptions %d, agent descriptions %d; notices.py not"
          " counted" % (session, session // 4, core, CORE_CAP, caps["parallel-rules"], caps["state-card"],
                        caps["brain-index"], skills, agents), file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "."))
