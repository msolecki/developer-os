#!/usr/bin/env python3
"""A mutation check for one eval case: delete the skill text its graders guard and see whether the score drops.

  python3 scripts/eval-mutate.py CASE --delete REGEX [--file SKILL.md|core.md|plugin/<path>] [--run] [--keep]
      [--runs N] [--model M] [--judge-model J] [--max-cost-usd USD] [--against SUMMARY.json]

The file is the case's skill (the longest skill folder name the case name starts with; `core-*` cases default to
core.md), plugin/rules/core.md, or any file under plugin/. REGEX is a Python regular expression (re.M; add (?s) to
span lines) that must change the file; every match is deleted.

Without --run (the default, free) it prints the unified diff and the eval command it would run, and writes nothing.
With --run (paid: it spends plan usage) it copies the tracked and untracked, not ignored, files (links as links) into a
scratch directory, applies the deletion there, runs the case from that directory with `--ablation none`, prints the
run's summary from scripts/eval-summary.py and, with --against, compares it with a kept summary through
`eval-summary.py --diff`, whose exit status it returns. The scratch directory is removed afterwards unless --keep.
The repository itself is never edited. evals/README.md, Mutation checks, records the result by hand.
Standard library only.
"""
import difflib
import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
USAGE = ("usage: eval-mutate.py CASE --delete REGEX [--file SKILL.md|core.md|plugin/<path>] [--run] [--keep]"
         " [--runs N] [--model M] [--judge-model J] [--max-cost-usd USD] [--against SUMMARY.json]")
FLAGS = ("run", "keep")


class Refuse(Exception):
    pass


def parse(argv):
    opts = {"file": "SKILL.md", "runs": "3", "model": "claude-sonnet-5-5", "judge-model": "claude-opus-5-5",
            "max-cost-usd": "5", "run": False, "keep": False, "delete": None, "against": None}
    case, k = None, 0
    while k < len(argv):
        a = argv[k]
        if a.startswith("--") and a[2:] in FLAGS:
            opts[a[2:]] = True
        elif a.startswith("--") and a[2:] in opts:
            if k + 1 >= len(argv):
                raise Refuse(USAGE)
            opts[a[2:]] = argv[k + 1]
            k += 1
        elif a.startswith("-") or case is not None:
            raise Refuse(USAGE)
        else:
            case = a
        k += 1
    if not case or not opts["delete"]:
        raise Refuse(USAGE)
    return case, opts


def target(case, choice):
    """The repository-relative path of the file to mutate."""
    if choice == "core.md" or (choice == "SKILL.md" and case.startswith("core-")):
        return "plugin/rules/core.md"
    if choice == "SKILL.md":
        skills = sorted((os.path.basename(os.path.dirname(p)) for p in glob.glob(os.path.join(ROOT, "plugin/skills/*/SKILL.md"))),
                        key=len, reverse=True)
        for s in skills:
            if case == s or case.startswith(s + "-"):
                return "plugin/skills/%s/SKILL.md" % s
        raise Refuse("no skill folder name starts %s; name the file with --file plugin/<path>" % case)
    norm = os.path.normpath(choice)
    if not norm.startswith("plugin" + os.sep) or ".." in norm.split(os.sep):
        raise Refuse("--file %s is not SKILL.md, core.md or a path under plugin/" % choice)
    return norm


def mutate(text, pattern):
    try:
        rx = re.compile(pattern, re.M)
    except re.error as e:
        raise Refuse("--delete %r is not a valid regular expression: %s" % (pattern, e))
    out, n = rx.subn("", text)
    if n == 0:
        raise Refuse("--delete %r matches nothing in the file" % pattern)
    if out == text:  # `x*` or `^` match only empty text: a run would pay for the unmutated plugin
        raise Refuse("--delete %r matches only empty text, so it deletes nothing" % pattern)
    return out, n


def web_tools(case):
    """The web tools the case's prompt allows: without the grant, a `max: 0` grader on one passes for want of it."""
    try:
        with open(os.path.join(ROOT, "evals", case, "prompt.md"), encoding="utf-8") as f:
            listed = re.search(r"^allowed_tools:[ \t]*\[([^\]]*)\]", f.read(), re.M)
    except FileNotFoundError:
        return []
    names = [t.strip() for t in listed.group(1).split(",")] if listed else []
    return [t for t in ("WebFetch", "WebSearch") if t in names]


def command(case, opts):
    """The documented command, run from the scratch copy's root, so `.` and `--eval-dir evals` both name the copy."""
    return (["claude", "plugin", "eval", ".", "--eval-dir", "evals", "--scaffold", "--allow-tools", "Write", "Edit",
             "Bash"] + web_tools(case)
            + ["--case", case, "--ablation", "none", "--runs", opts["runs"], "-j", "3", "--model", opts["model"],
               "--judge-model", opts["judge-model"], "--no-publish", "--max-cost-usd", opts["max-cost-usd"]])


def main(argv):
    case, opts = parse(argv)
    if not os.path.isfile(os.path.join(ROOT, "evals", case, "case.yaml")):
        raise Refuse("evals/%s/case.yaml does not exist" % case)
    rel = target(case, opts["file"])
    path = os.path.join(ROOT, rel)
    if not os.path.isfile(path):
        raise Refuse("%s does not exist" % rel)
    with open(path, encoding="utf-8") as f:
        before = f.read()
    after, n = mutate(before, opts["delete"])
    sys.stdout.writelines(difflib.unified_diff(before.splitlines(True), after.splitlines(True), "a/" + rel, "b/" + rel))
    print("# %d match%s deleted from %s" % (n, "" if n == 1 else "es", rel))
    if not opts["run"]:
        print("# dry run; with --run (paid) it runs from a scratch copy of the repository:")
        print("# cd <scratch> && " + " ".join(command(case, opts)))
        return 0
    against = os.path.abspath(opts["against"]) if opts["against"] else None
    scratch = tempfile.mkdtemp(prefix="eval-mutate-")
    try:
        files = subprocess.run(["git", "-C", ROOT, "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                               check=True, stdout=subprocess.PIPE).stdout.decode("utf-8").split("\0")
        for f in files:
            src = os.path.join(ROOT, f)
            if f and (os.path.isfile(src) or os.path.islink(src)):
                os.makedirs(os.path.dirname(os.path.join(scratch, f)), exist_ok=True)
                shutil.copy2(src, os.path.join(scratch, f), follow_symlinks=False)
        dest = os.path.join(scratch, rel)
        if os.path.islink(dest):
            raise Refuse("%s is a link; mutate the file it points to" % rel)
        with open(dest, "w", encoding="utf-8") as f:
            f.write(after)
        out = os.path.join(scratch, "evals", "results", "mutated")
        rc = subprocess.call(command(case, opts) + ["--output-dir", out], cwd=scratch)
        agg = os.path.join(out, "aggregate-result.json")
        if not os.path.isfile(agg):
            raise Refuse("the eval run (exit %d) wrote no aggregate-result.json" % rc)
        hist = os.path.join(scratch, "mutated-history")
        summary = [sys.executable, "-I", os.path.join(ROOT, "scripts", "eval-summary.py")]
        if subprocess.call(summary + ["--out-dir", hist, agg]) != 0:
            raise Refuse("eval-summary.py could not summarize the run")
        new = glob.glob(os.path.join(hist, "*.json"))[0]
        with open(new, encoding="utf-8") as f:
            print("# mutated summary:\n" + f.read())
        if against:
            return subprocess.call(summary + ["--diff", against, new, "--case", case])
        return 0
    finally:
        if opts["keep"]:
            print("# scratch copy kept (--keep): %s" % scratch)
        else:
            shutil.rmtree(scratch, ignore_errors=True)


if __name__ == "__main__":
    try:
        code = main(sys.argv[1:])
    except Refuse as e:
        sys.stderr.write("eval-mutate: %s\n" % e)
        code = 2
    sys.exit(code)
