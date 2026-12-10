#!/usr/bin/env python3
"""A silent except handler says why (D6, error-handling-conventions).

Run with the Python files to scan. Fails, with file:line, on an `except` handler whose body is only `pass` or `...`
and that carries no `#` comment on its `except` line or inside its body: a fail-open swallow is the design here, and
the comment is what tells a deliberate one from a lost error.
"""
import ast
import io
import sys
import tokenize


def comment_lines(source):
    lines = set()
    try:
        for tok in tokenize.generate_tokens(io.StringIO(source).readline):
            if tok.type == tokenize.COMMENT:
                lines.add(tok.start[0])
    except (tokenize.TokenError, IndentationError, SyntaxError):
        pass  # ast.parse below reports a file that does not tokenize
    return lines


def silent(handler):
    return all(isinstance(s, ast.Pass) or (isinstance(s, ast.Expr) and isinstance(s.value, ast.Constant)
                                           and s.value.value is Ellipsis) for s in handler.body)


def check(path, source):
    try:
        tree = ast.parse(source, path)
    except SyntaxError as e:
        return ["swallow: %s:%s: does not parse: %s" % (path, e.lineno, e.msg)]
    comments = comment_lines(source)
    errs = []
    for node in ast.walk(tree):
        if isinstance(node, ast.ExceptHandler) and silent(node):
            end = max(getattr(s, "end_lineno", s.lineno) for s in node.body)
            if not any(n in comments for n in range(node.lineno, end + 1)):
                errs.append("swallow: %s:%d: an except handler that only passes, without a comment saying why "
                            "the error is safe to drop" % (path, node.lineno))
    return errs


def main(paths):
    if not paths:
        print("swallow: no Python file to scan", file=sys.stderr)
        return 1
    errs = []
    for p in paths:
        with open(p, encoding="utf-8") as fh:
            errs += check(p, fh.read())
    for e in errs:
        print(e, file=sys.stderr)
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
