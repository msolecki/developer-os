#!/usr/bin/env python3
"""D2 for the plugin's Python files, named as arguments: the standard library only, no network, Python 3.8.

docs/development.md, the Imports stage, lists the rules. The calls in NEWER_CALLS are valid 3.8 syntax and fail only
when run there. A call through the script's own wrapper (setup-check's run(["gh", "auth", "status"])) is not traced.
"""
import ast
import os
import re
import shlex
import sys

# Add a standard-library module here deliberately.
ALLOWED = {"__future__", "calendar", "datetime", "glob", "hashlib", "itertools", "json", "os", "re", "shlex", "stat",
           "subprocess", "sys", "time", "traceback"}
# urllib.parse holds pure string functions, while urllib and its other submodules (urllib.request) reach the network.
ALLOWED_SUBMODULES = {"urllib.parse"}
# lanes.py reads the kernel's process table through ctypes where a sandbox denies the exec of `ps` (D41).
# expired.py, note_keys.py and garden.py import the hooks' own _notes.py (the one copy of the note frontmatter and expiry
# rules),
# own_file.py and lanes.py their _devos.py (the one test of whether a file came with the repository, which state-card.py
# uses too).
ALLOWED_IN = {"plugin/skills/parallel-lanes/lanes.py": {"ctypes", "_devos"},
              "plugin/skills/brain-search/expired.py": {"_notes"},
              "plugin/skills/brain-search/note_keys.py": {"_notes"},
              "plugin/skills/brain-garden/garden.py": {"_notes"},
              "plugin/skills/implement-backlog/own_file.py": {"_devos"}}


def allowed(name, path=""):
    return (name.split(".")[0] in ALLOWED or name in ALLOWED_SUBMODULES
            or name in ALLOWED_IN.get(os.path.normpath(path).replace(os.sep, "/"), ()))
NETWORK_TOOLS = {"curl", "wget", "ssh", "scp", "sftp", "rsync", "nc", "ncat", "telnet", "ftp", "gh", "http", "https",
                 "pip", "pip3", "npm", "npx", "pnpm", "yarn", "brew", "apt", "apt-get", "claude"}
GIT_NETWORK = {"fetch", "pull", "push", "clone", "ls-remote"}
# git options that take the next word as their value.
GIT_VALUE_OPTS = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path", "--config-env"}
RUNNERS = {("subprocess", n) for n in ("run", "call", "check_call", "check_output", "Popen", "getoutput",
                                       "getstatusoutput")}
RUNNERS |= {("os", n) for n in ("system", "popen", "execv", "execve", "execvp", "execvpe", "execl", "execlp",
                                "execle", "execlpe", "spawnv", "spawnvp", "spawnl", "spawnlp", "posix_spawn",
                                "posix_spawnp")}
NEWER_CALLS = {"removeprefix": "3.9", "removesuffix": "3.9", "is_relative_to": "3.9", "with_stem": "3.9",
               "pairwise": "3.10", "bit_count": "3.10"}
PEP585 = {"list", "dict", "tuple", "set", "frozenset", "type"}
# Commands that run the command after their own options and NAME=value words.
WRAPPERS = {"env", "sudo", "nohup", "command", "time", "nice", "exec", "timeout", "xargs"}
# A wrapper's options that take the next word as their value.
WRAPPER_VALUE_OPTS = {"sudo": {"-u", "-g", "-C", "-h", "-p", "-r", "-t", "-U"}, "nice": {"-n"}, "env": {"-u", "-C"},
                      "timeout": {"-s", "-k", "--signal", "--kill-after"},
                      "xargs": {"-I", "-L", "-n", "-P", "-s", "-d", "-E", "-a"}}
ASSIGNMENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*=")
SHELLS = tuple(name for shell in ("sh", "bash", "zsh", "dash", "ksh")
               for name in (shell, "/bin/" + shell, "/usr/bin/" + shell))
# A shell option cluster that holds -c (`-c`, `-lc`, `-ec`): the next word is a command string.
SHELL_C = re.compile(r"-[A-Za-z]*c[A-Za-z]*$")
SEPARATORS = set(";&|()\n`")
# Stands for a formatted value of an f-string in the text split_command reads.
HOLE = "\x00"


def split_command(text):
    """A shell command string as words, with each run of `;&|()`, newlines and backticks a word of its own; None
    when it does not parse."""
    try:
        lex = shlex.shlex(text, posix=True, punctuation_chars="();<>|&\n`")
        lex.whitespace = " \t\r"
        lex.whitespace_split = True
        # shlex's comment handling swallows the newline that ends it, hiding the next command; a `#` word stays.
        lex.commenters = ""
        return list(lex)
    except ValueError:
        return None


def segments(argv):
    seg = []
    for w in argv:
        if w is not None and w and set(w) <= SEPARATORS:
            yield seg
            seg = []
        else:
            seg.append(w)
    yield seg


def unwrap(argv):
    """argv without leading NAME=value words and WRAPPERS with their options: the command they run."""
    argv = list(argv)
    while argv and argv[0] is not None:
        if ASSIGNMENT.match(argv[0]):
            argv.pop(0)
        elif argv[0].rsplit("/", 1)[-1] in WRAPPERS:
            wrapper = argv.pop(0).rsplit("/", 1)[-1]
            # `command -v curl` and `command -V curl` only look the name up.
            if wrapper == "command" and argv and argv[0] in ("-v", "-V"):
                return []
            while argv and argv[0] is not None and argv[0].startswith("-"):
                if argv.pop(0) in WRAPPER_VALUE_OPTS.get(wrapper, ()) and argv:
                    argv.pop(0)
            # timeout's first word after its options is the duration.
            if wrapper == "timeout" and argv:
                argv.pop(0)
        else:
            break
    return argv


def words(node):
    """The command as a list of strings, None where a word is not a literal; None for a non-literal command."""
    if isinstance(node, ast.Constant) and isinstance(node.value, str):
        return split_command(node.value)
    if isinstance(node, (ast.List, ast.Tuple)):
        return [e.value if isinstance(e, ast.Constant) and isinstance(e.value, str) else None for e in node.elts]
    if isinstance(node, ast.JoinedStr):
        # Constant parts as they are, each formatted value as a placeholder; a word holding one is not a literal.
        text = "".join(p.value if isinstance(p, ast.Constant) else HOLE for p in node.values)
        parts = split_command(text)
        return None if parts is None else [None if w is not None and HOLE in w else w for w in parts]
    if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Mod):
        return words(node.left)
    if (isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute) and node.func.attr == "format"
            and isinstance(node.func.value, ast.Constant) and isinstance(node.func.value.value, str)):
        return words(node.func.value)
    if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add):
        left = words(node.left)
        return left + [None] if left else None
    return None


def network(argv):
    """The reason a segment of argv opens a network connection, or None; `sh -c` and the like are followed."""
    for seg in segments(argv or []):
        seg = unwrap(seg)
        if seg and seg[0] in SHELLS and len(seg) > 2 and seg[1] is not None and SHELL_C.match(seg[1]) and seg[2]:
            why = network(split_command(seg[2]))
        else:
            why = tool_network(seg)
        if why:
            return why
    return None


def tool_network(argv):
    """The reason one command's argv opens a network connection, or None."""
    if not argv or argv[0] is None:
        return None
    tool = argv[0].rsplit("/", 1)[-1]
    if tool in NETWORK_TOOLS:
        return "runs " + tool
    if tool != "git":
        return None
    rest = argv[1:]
    while rest and rest[0] is not None and rest[0].startswith("-"):
        opt = rest.pop(0)
        if opt in GIT_VALUE_OPTS and rest:
            rest.pop(0)
    if rest and rest[0] in GIT_NETWORK:
        return "runs git " + rest[0]
    return None


def check(path, source):
    errs = []
    bad = lambda node, why: errs.append("imports: %s:%d: %s" % (path, getattr(node, "lineno", 0), why))
    try:
        tree = ast.parse(source, path)
    except SyntaxError as e:
        return ["imports: %s:%s: does not parse: %s" % (path, e.lineno, e.msg)]
    try:
        ast.parse(source, path, feature_version=(3, 8))
    except SyntaxError as e:
        errs.append("imports: %s:%s: syntax newer than Python 3.8, the floor README.md states: %s" % (path, e.lineno, e.msg))
    except ValueError:
        print("warning: imports: this Python cannot parse as 3.8; the syntax floor is not checked", file=sys.stderr)
    # A module next to the file (a hook's shared helper) is checked as a file of its own, so importing it is allowed.
    here = os.path.dirname(path) or "."
    siblings = {n[:-3] for n in os.listdir(here) if n.endswith(".py")}
    # Local names bound to the modules and functions RUNNERS lists: `import subprocess as sp`, `from os import system`.
    modules, funcs = {}, {}
    # `X | Y` in an annotation parses on 3.8 and fails only when evaluated, which `from __future__ import annotations`
    # defers.
    deferred = any(isinstance(n, ast.ImportFrom) and n.module == "__future__"
                   and any(a.name == "annotations" for a in n.names) for n in tree.body)
    for node in ast.walk(tree):
        if not deferred:
            notes = []
            if isinstance(node, ast.AnnAssign):
                notes.append(node.annotation)
            elif isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
                notes.append(node.returns)
                args = node.args
                notes += [a.annotation for a in args.posonlyargs + args.args + args.kwonlyargs + [args.vararg, args.kwarg]
                          if a is not None]
            for note in notes:
                for sub in ast.walk(note) if note is not None else ():
                    if isinstance(sub, ast.BinOp) and isinstance(sub.op, ast.BitOr):
                        bad(sub, "X | Y in an annotation needs Python 3.10, newer than the 3.8 floor; use typing.Optional "
                                 "or Union, or add `from __future__ import annotations`")
                        break
        if isinstance(node, ast.Import):
            for a in node.names:
                top = a.name.split(".")[0]
                if not allowed(a.name, path) and top not in siblings:
                    bad(node, "import %s is outside the standard-library allowlist in scripts/check-imports.py" % a.name)
                if top == "importlib":
                    bad(node, "network module or dynamic import: %s" % a.name)
                if a.name in ("subprocess", "os"):
                    modules[a.asname or a.name] = a.name
        elif isinstance(node, ast.ImportFrom):
            top = (node.module or "").split(".")[0]
            if node.level == 0 and not allowed(node.module or "", path) and top not in siblings:
                bad(node, "import from %s is outside the standard-library allowlist in scripts/check-imports.py"
                    % node.module)
            for a in node.names:
                if top == "importlib" or a.name in ("__import__", "import_module"):
                    bad(node, "network module or dynamic import: from %s import %s" % (node.module, a.name))
                if (node.module, a.name) in RUNNERS:
                    funcs[a.asname or a.name] = (node.module, a.name)
        elif isinstance(node, ast.Name) and node.id in ("__import__", "importlib"):
            bad(node, "network module or dynamic import: %s" % node.id)
        elif isinstance(node, ast.Attribute) and node.attr == "__import__":
            bad(node, "network module or dynamic import: .__import__")
        elif isinstance(node, ast.Subscript) and isinstance(node.value, ast.Name) and node.value.id in PEP585:
            bad(node, "%s[...] needs Python 3.9, newer than the 3.8 floor; use typing" % node.value.id)
        if not isinstance(node, ast.Call):
            continue
        f = node.func
        if isinstance(f, ast.Attribute) and f.attr in NEWER_CALLS:
            bad(node, ".%s() needs Python %s, newer than the 3.8 floor" % (f.attr, NEWER_CALLS[f.attr]))
        if isinstance(f, ast.Name) and f.id == "zip" and any(k.arg == "strict" for k in node.keywords):
            bad(node, "zip(strict=) needs Python 3.10, newer than the 3.8 floor")
        target = None
        if isinstance(f, ast.Attribute) and isinstance(f.value, ast.Name) and f.value.id in modules:
            target = (modules[f.value.id], f.attr)
        elif isinstance(f, ast.Name) and f.id in funcs:
            target = funcs[f.id]
        if target not in RUNNERS:
            continue
        # The command is the first argument, or the args= (subprocess) or command= (os.system) keyword.
        cmd = node.args[0] if node.args else next(
            (k.value for k in node.keywords if k.arg in ("args", "command", "cmd")), None)
        if cmd is None:
            continue
        argv = words(cmd)
        # os.spawn*(mode, path, ...) names the program after the first argument.
        if target[1].startswith("spawn") and len(node.args) > 1:
            argv = words(node.args[1])
        why = network(argv)
        if why:
            bad(node, "network module or dynamic import: %s.%s %s" % (target[0], target[1], why))
    return errs


def main(paths):
    errs = []
    for p in paths:
        with open(p, encoding="utf-8") as fh:
            errs += check(p, fh.read())
    for e in errs:
        print(e, file=sys.stderr)
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
