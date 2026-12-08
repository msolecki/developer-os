#!/usr/bin/env python3
"""Ties each agent's `tools:` line to the guard's agent sets, so a new agent cannot ship outside them.

Run from the repository root (or name it). The guard's READ_ONLY set is the one module-level assignment of that name
in plugin/hooks/*.py; WRITERS is optional, and checked only when defined. Fails when
- an agent with Bash and no file-writing tool (Edit, Write, MultiEdit, NotebookEdit) is not in READ_ONLY: the guard
  then lets it change git state or write files through Bash (decision #117);
- an agent in READ_ONLY has a file-writing tool;
- WRITERS is defined and an agent with Bash and a file-writing tool is not in it;
- a name in READ_ONLY or WRITERS has no plugin/agents/<name>.md;
- the "read-only agents (...)" list in that file's docstring differs from READ_ONLY.
An agent without a `tools:` line inherits every tool, so it counts as having Bash and the file-writing tools.
"""
import ast
import glob
import os
import re
import sys

WRITE_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit"}
ALL = {"Bash"} | WRITE_TOOLS


def tools(path):
    """The tool names of the `tools:` field (a comma list, a [flow] list or a block list; `Bash(git log:*)` counts
    as Bash), every tool when there is no field, None when the field holds no readable name."""
    with open(path, encoding="utf-8") as fh:
        lines = fh.read().splitlines()
    if not lines or lines[0] != "---":
        return ALL
    body = lines[1:lines.index("---", 1)] if "---" in lines[1:] else lines[1:]
    for i, line in enumerate(body):
        if not line.startswith("tools:"):
            continue
        items = line[len("tools:"):].strip().strip("[]").split(",")
        for more in body[i + 1:]:
            if not more.lstrip().startswith("- "):
                break
            items.append(more.lstrip()[2:])
        found = {t.strip().strip("'\"").split("(")[0].strip() for t in items}
        return found - {""} or None
    return ALL


def names(node):
    """The strings of a set, list or tuple literal (or frozenset(...) of one), or None."""
    if isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id == "frozenset" and node.args:
        node = node.args[0]
    if isinstance(node, (ast.Set, ast.List, ast.Tuple)) and all(
            isinstance(e, ast.Constant) and isinstance(e.value, str) for e in node.elts):
        return {e.value for e in node.elts}
    return None


def sets(hooks):
    """{"READ_ONLY": [(file, names, docstring)], "WRITERS": [...]} from module-level assignments."""
    found = {"READ_ONLY": [], "WRITERS": []}
    for p in sorted(glob.glob(os.path.join(hooks, "*.py"))):
        with open(p, encoding="utf-8") as fh:
            tree = ast.parse(fh.read(), p)
        for node in tree.body:
            if isinstance(node, ast.Assign):
                for t in node.targets:
                    if isinstance(t, ast.Name) and t.id in found:
                        found[t.id].append((p, names(node.value), ast.get_docstring(tree) or ""))
    return found


def main(root):
    errs = []
    agents = {os.path.basename(p)[:-3]: tools(p) for p in sorted(glob.glob(os.path.join(root, "plugin/agents/*.md")))}
    found = sets(os.path.join(root, "plugin/hooks"))
    if len(found["READ_ONLY"]) != 1 or found["READ_ONLY"][0][1] is None:
        print("agents: plugin/hooks: want one READ_ONLY = {\"name\", ...} set literal, found %d"
              % len(found["READ_ONLY"]), file=sys.stderr)
        return 1
    where, read_only, doc = found["READ_ONLY"][0]
    writers = None
    if found["WRITERS"]:
        if len(found["WRITERS"]) != 1 or found["WRITERS"][0][1] is None:
            print("agents: plugin/hooks: want at most one WRITERS = {\"name\", ...} set literal", file=sys.stderr)
            return 1
        writers = found["WRITERS"][0][1]
    for set_name, members in (("READ_ONLY", read_only), ("WRITERS", writers or set())):
        for n in sorted(members - set(agents)):
            errs.append("agents: %s: %s names %s, which has no plugin/agents/%s.md" % (where, set_name, n, n))
    for a, t in agents.items():
        f = "plugin/agents/%s.md" % a
        if t is None:
            errs.append("agents: %s: the tools: field names no tool this check can read" % f)
            continue
        if "Bash" in t and not t & WRITE_TOOLS and a not in read_only:
            errs.append("agents: %s: has Bash and no file-writing tool, so it belongs in READ_ONLY in %s" % (f, where))
        if a in read_only and t & WRITE_TOOLS:
            errs.append("agents: %s: is in READ_ONLY but has %s" % (f, ", ".join(sorted(t & WRITE_TOOLS))))
        if writers is not None and "Bash" in t and t & WRITE_TOOLS and a not in writers:
            errs.append("agents: %s: has Bash and a file-writing tool, so it belongs in WRITERS" % f)
    m = re.search(r"read-only agents \(([^;)]*)", doc)
    listed = set(re.split(r"[,\s]+", m.group(1).strip())) - {"", "and"} if m else None
    if listed is None:
        errs.append("agents: %s: the docstring has no \"read-only agents (...)\" list" % where)
    elif listed != read_only:
        errs.append("agents: %s: the docstring's read-only agents (%s) differ from READ_ONLY (%s)"
                    % (where, ", ".join(sorted(listed)), ", ".join(sorted(read_only))))
    for e in errs:
        print(e, file=sys.stderr)
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "."))
