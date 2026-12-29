#!/usr/bin/env python3
"""D10, the per-session budget: what this plugin puts in every session's context, capped and printed.

Run from the repository root (or name it); docs/development.md, the Session budget stage, lists the caps.
Claude Code caps each hook's output at 10,000 characters on its own, even when several hooks run for one event (D30).
subagent-rules.py loads into subagents, so the printed session total leaves it out; it counts notices.py's CAP and
the longest output style (a session runs at most one).

check-budget.py [ROOT] [--skill-warn N]: a warning, not a failure, when the model-visible skill descriptions total
more than N characters (default SKILL_WARN, 90% of the 12000 cap scripts/check.sh enforces).
"""
import ast
import glob
import os
import re
import sys

from _common import frontmatter as frontmatter_pairs
from _common import frontmatter_header, tools_field

META_FIELD = re.compile(r"""^  (name|description|whenToUse): '((?:[^'\\\n]|\\.)*)',?$""", re.M)
HOOK_LIMIT = 10000
CORE_CAP = 7100
AGENT_CAP = 450
SKILL_WARN = 10800  # 90% of the 12000 cap; scripts/check.sh warns at the same figure


def cap(path):
    """The module-level CAP of a hook, also from a tuple assignment (CAP, X = 3000, 25), or None."""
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
    """The one-line `key: value` pairs of a file's frontmatter, quotes removed; a block scalar marker stays as written."""
    with open(path, encoding="utf-8") as fh:
        return frontmatter_pairs(fh.read(), fold=False)[0]


def description(path, errs):
    d = frontmatter(path).get("description", "")
    if not d or d[0] in ">|":
        errs.append("size: %s: description is not on one line, so the budget cannot count it" % path)
        return 0
    return len(d)


def listing_extra(kind, path, name):
    """What Claude Code lists around a skill's or agent's description: `- developer-os:<name>: ` and the newline, and
    for an agent ` (Tools: <names>)`."""
    extra = len("- developer-os:%s: \n" % name)
    if kind == "agent":
        with open(path, encoding="utf-8") as fh:
            tools = tools_field(frontmatter_header(fh.read()))
        extra += len(" (Tools: %s)" % (", ".join(sorted(tools)) if tools is not None else "*"))
    return extra


def workflow_entry(path, errs):
    """The listing line of a Workflow script, `- developer-os:<name>: <description> - <whenToUse>`, from its meta."""
    with open(path, encoding="utf-8") as fh:
        meta = fh.read().split("\n}", 1)[0]
    fields = {k: v.replace("\\'", "'") for k, v in META_FIELD.findall(meta)}
    if "name" not in fields or "description" not in fields:
        errs.append("size: %s: no one-line name and description in meta, so the budget cannot count it" % path)
        return 0
    when = " - %s" % fields["whenToUse"] if "whenToUse" in fields else ""
    return len("- developer-os:%s: %s%s\n" % (fields["name"], fields["description"], when))


def main(root, skill_warn=SKILL_WARN):
    os.chdir(root)
    errs = []
    core = os.path.getsize("plugin/rules/core.md")
    if core > CORE_CAP:
        errs.append("size: plugin/rules/core.md: %d bytes, limit %d; move a conditional rule out (see rules/parallel.md)"
                    % (core, CORE_CAP))
    caps = {}
    for hook in ("parallel-rules", "state-card", "brain-index", "subagent-rules", "notices"):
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
    agents = listing = 0
    for p in sorted(glob.glob("plugin/agents/*.md")):
        n = description(p, errs)
        agents += n
        listing += listing_extra("agent", p, os.path.basename(p)[:-len(".md")])
        if n > AGENT_CAP:
            errs.append("size: %s: description is %d characters, limit %d" % (p, n, AGENT_CAP))
    skills = 0
    for p in sorted(glob.glob("plugin/skills/*/SKILL.md")):
        if frontmatter(p).get("disable-model-invocation") != "true":
            skills += description(p, errs)
            listing += listing_extra("skill", p, os.path.basename(os.path.dirname(p)))
    workflows = sum(workflow_entry(p, errs) for p in sorted(glob.glob("plugin/workflows/*.js")))
    style = max([os.path.getsize(p) for p in glob.glob("plugin/output-styles/*.md")] or [0])
    for e in errs:
        print(e, file=sys.stderr)
    if errs:
        return 1
    session = (core + caps["parallel-rules"] + caps["state-card"] + caps["brain-index"] + caps["notices"] + style
               + skills + agents + listing + workflows)
    print("budget: a session loads at most %d characters, about %d tokens: core rules %d bytes (cap %d), parallel rules"
          " <= %d, state card <= %d, brain index <= %d, notices <= %d, output style <= %d, skill descriptions %d, agent"
          " descriptions %d, listing names and agent tools %d, workflow entries %d"
          % (session, session // 4, core, CORE_CAP, caps["parallel-rules"], caps["state-card"], caps["brain-index"],
             caps["notices"], style, skills, agents, listing, workflows), file=sys.stderr)
    if skills > skill_warn:
        print("warning: budget: skill descriptions total %d characters, over %d (90%% of the 12000 cap);"
              " give manual skills disable-model-invocation: true or shorten a description" % (skills, skill_warn),
              file=sys.stderr)
    return 0


def args(argv):
    root, warn, k = ".", SKILL_WARN, 0
    while k < len(argv):
        if argv[k] == "--skill-warn" and k + 1 < len(argv) and argv[k + 1].isdigit():
            warn, k = int(argv[k + 1]), k + 2
        elif not argv[k].startswith("--"):
            root, k = argv[k], k + 1
        else:
            sys.exit("usage: check-budget.py [ROOT] [--skill-warn N]")
    return root, warn


if __name__ == "__main__":
    sys.exit(main(*args(sys.argv[1:])))
