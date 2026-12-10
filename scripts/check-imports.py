#!/usr/bin/env python3
"""D2 for the plugin's Python files, named as arguments: the standard library only, no network, Python 3.8.

Fails, with file:line, on
- an import (every name of every import statement) whose top-level module is outside ALLOWED, is not exactly a
  module in ALLOWED_SUBMODULES or in the importing file's ALLOWED_IN entry, and is not a .py file next to the
  importing one;
- a dynamic import: __import__ or importlib, however it is reached;
- a direct subprocess or os call whose literal command (positional or args=) is a network tool, or git with a network
  verb, in any segment of a command string (`;`, `&&`, `||`, `|`, a newline, a backtick), behind env, sudo, nohup,
  nice, timeout, xargs and NAME=value words (with their options' values), and inside `sh -c` or `bash -lc`;
  `command -v` and `command -V` only look a name up;
- syntax newer than Python 3.8 (the floor README.md promises), and the 3.9+ calls in NEWER_CALLS, which are
  valid 3.8 syntax and fail only when run there;
- a file that does not parse.
A call through the script's own wrapper (setup-check's run(["gh", "auth", "status"])) is not traced.
"""
import ast
import os
import re
import shlex
import sys

# Add a standard-library module here deliberately.
ALLOWED = {"__future__", "calendar", "datetime", "glob", "hashlib", "itertools", "json", "os", "re", "shlex", "stat",
           "subprocess", "sys", "time", "traceback"}
# Allowed dotted modules whose package is not in ALLOWED: urllib.parse holds pure string functions, while urllib and
# its other submodules (urllib.request) reach the network.
ALLOWED_SUBMODULES = {"urllib.parse"}
# Modules allowed in one file only, named by its path from the repository root. lanes.py reads the kernel's process
# table through ctypes where a sandbox denies the exec of `ps` (D41); no hook may load ctypes.
ALLOWED_IN = {"plugin/skills/parallel-lanes/lanes.py": {"ctypes"}}


def allowed(name, path=""):
    """Whether importing the module named name is allowed: its top-level package, the exact allowed submodule, or a
    module allowed in the file at path."""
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
SHELLS = ("sh", "bash", "/bin/sh", "/bin/bash")
# A shell option cluster that holds -c (`-c`, `-lc`, `-ec`): the next word is a command string.
SHELL_C = re.compile(r"-[A-Za-z]*c[A-Za-z]*$")
SEPARATORS = set(";&|()\n`")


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
    """argv cut at its separator words (`;`, `&&`, `||`, `|`, parentheses, newlines, backticks)."""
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
    if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add):
        left = words(node.left)
        return left + [None] if left else None
    return None


def network(argv):
    """The reason a segment of argv opens a network connection, or None; `sh -c`, `bash -lc` and the like are
    followed."""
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
    for node in ast.walk(tree):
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
