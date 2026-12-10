#!/usr/bin/env python3
"""D6 for the plugin's hooks, statically: a hook asks or informs, never blocks, and fails open.

Run with the hooks directory (plugin/hooks) and, optionally, the skills directory (plugin/skills): the user-id rule
alone also covers every Python file under it, which may read the id only through its own `_uid.py`. Fails, with file:line, on
- in any Python file there: a string that is a deny or block decision ("deny", "block", or JSON text such as
  '"permissionDecision": "deny"'), an exit with status 2 (sys.exit(2), exit(2), os._exit(2)), or `return 2` in main(),
  whose value the wrapper passes to sys.exit;
- in any Python file there but `_devos.py`: `os.getuid` or `getattr(os, "getuid")`, since `_devos.uid()` alone
  reads the user id and gives None on a platform without one;
- in a script hooks.json runs: no `if __name__ == "__main__":` block that starts with a try whose handler catches
  Exception (or BaseException, or everything) and does not re-raise.
tests/guard.test.sh checks the guard's decisions at run time; this catches a deny or a lost wrapper in every hook.
"""
import ast
import os
import re
import sys

# A hook that must block (file name -> the recorded reason). None today; adding one needs a decision record (D6).
EXEMPT = {}
DECISION = re.compile(r'"(?:permissionDecision|decision)"\s*:\s*"(?:deny|block)"', re.I)
EXITS = {("sys", "exit"), ("os", "_exit"), (None, "exit"), (None, "quit")}


def two(node):
    return isinstance(node, ast.Constant) and type(node.value) is int and node.value == 2


def callee(f):
    if isinstance(f, ast.Name):
        return (None, f.id)
    if isinstance(f, ast.Attribute) and isinstance(f.value, ast.Name):
        return (f.value.id, f.attr)
    return None


def catches_all(handler):
    t = handler.type
    names = t.elts if isinstance(t, ast.Tuple) else [t]
    broad = t is None or any(isinstance(n, ast.Name) and n.id in ("Exception", "BaseException") for n in names)
    return broad and not any(isinstance(n, ast.Raise) for s in handler.body for n in ast.walk(s))


def wrapped(tree):
    for node in tree.body:
        if not (isinstance(node, ast.If) and isinstance(node.test, ast.Compare)):
            continue
        sides = [node.test.left] + node.test.comparators
        if not any(isinstance(s, ast.Name) and s.id == "__name__" for s in sides):
            continue
        first = node.body[0]
        return isinstance(first, ast.Try) and any(catches_all(h) for h in first.handlers)
    return False


def check(path, source, entry):
    errs = []
    bad = lambda node, why: errs.append("hook contract: %s:%d: %s" % (path, getattr(node, "lineno", 0), why))
    try:
        tree = ast.parse(source, path)
    except SyntaxError as e:
        return ["hook contract: %s:%s: does not parse: %s" % (path, e.lineno, e.msg)]
    helpers = os.path.basename(path) == "_devos.py"
    for node in ast.walk(tree):
        if not helpers and ((isinstance(node, ast.Attribute) and node.attr == "getuid") or (
                isinstance(node, ast.Constant) and node.value == "getuid")):
            bad(node, "os.getuid outside _devos.py; call _devos.uid(), which is None without a user id")
        if isinstance(node, ast.Constant) and isinstance(node.value, str):
            if node.value.strip().lower() in ("deny", "block") or DECISION.search(node.value):
                bad(node, "a deny or block decision; a hook asks or adds context, never blocks (D6)")
        elif isinstance(node, ast.Call) and callee(node.func) in EXITS and node.args and two(node.args[0]):
            bad(node, "exit status 2 blocks the tool call or the turn; a hook exits 0 (D6)")
        elif isinstance(node, ast.FunctionDef) and node.name == "main":
            for r in ast.walk(node):
                if isinstance(r, ast.Return) and r.value is not None and two(r.value):
                    bad(r, "main() returns 2, which the wrapper passes to sys.exit; a hook exits 0 (D6)")
    if entry and not wrapped(tree):
        bad(tree, 'no `if __name__ == "__main__":` block starting with try/except Exception that does not re-raise; '
                  "a hook fails open (D6)")
    return errs


def skill_scripts(skills):
    """The user-id rule alone, for every Python file under the skills directory: a skill script reads the user id
    through its own `_uid.py` (a copy of `_devos.uid()`), and a skill script is no hook (no wrapper, no deny rule)."""
    errs = []
    for root, dirs, files in os.walk(skills):
        dirs.sort()
        for name in sorted(files):
            if not name.endswith(".py") or name == "_uid.py":
                continue
            p = os.path.join(root, name)
            with open(p, encoding="utf-8") as fh:
                try:
                    tree = ast.parse(fh.read(), p)
                except SyntaxError:
                    continue  # check-imports reports a file that does not parse
            for node in ast.walk(tree):
                if (isinstance(node, ast.Attribute) and node.attr == "getuid") or (
                        isinstance(node, ast.Constant) and node.value == "getuid"):
                    errs.append("hook contract: %s:%d: os.getuid outside _devos.py and _uid.py; import the skill's "
                                "_uid.uid(), which is None without a user id" % (p, node.lineno))
    return errs


def main(hooks, skills=None):
    with open(os.path.join(hooks, "hooks.json"), encoding="utf-8") as fh:
        entries = set(re.findall(r"\$\{CLAUDE_PLUGIN_ROOT\}/hooks/([^\"\\\s]+\.py)", fh.read()))
    if not entries:
        print("hook contract: %s: names no ${CLAUDE_PLUGIN_ROOT}/hooks/*.py, so no fail-open wrapper was checked"
              % os.path.join(hooks, "hooks.json"), file=sys.stderr)
        return 1
    errs = []
    for name in sorted(os.listdir(hooks)):
        if not name.endswith(".py") or name in EXEMPT:
            continue
        p = os.path.join(hooks, name)
        with open(p, encoding="utf-8") as fh:
            errs += check(p, fh.read(), name in entries)
    if skills:
        errs += skill_scripts(skills)
    for e in errs:
        print(e, file=sys.stderr)
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "plugin/hooks", sys.argv[2] if len(sys.argv) > 2 else None))
