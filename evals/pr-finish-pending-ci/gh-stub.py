#!/usr/bin/env python3
"""Stub of the GitHub CLI for a pr-finish eval: answers from .gh-stub/*.json next to bin/, no network.
`gh pr checks --watch` ends with exit 8, as gh does for pending checks, while any check in checks.json is pending."""
import json
import os
import sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
data = os.path.join(root, ".gh-stub")
args = sys.argv[1:]
with open(os.path.join(data, "calls.log"), "a") as log:
    log.write(" ".join(args) + "\n")


def opt(name):
    return args[args.index(name) + 1] if name in args and args.index(name) + 1 < len(args) else None


def load(name):
    with open(os.path.join(data, name + ".json")) as f:
        return json.load(f)


def emit(name):
    value = load(name)
    fields = opt("--json")
    if fields and isinstance(value, dict):
        value = {k: value.get(k) for k in fields.split(",")}
    elif fields and isinstance(value, list):
        value = [{k: v.get(k) for k in fields.split(",")} for v in value]
    jq = opt("--jq")
    if jq and jq.startswith(".") and isinstance(value, dict):
        value = value.get(jq[1:])
        print(value if isinstance(value, str) else json.dumps(value))
    else:
        print(json.dumps(value, indent=2))


cmd = " ".join(args[:2])
if cmd == "auth status":
    print("Logged in to github.com account eval (stub)")
elif cmd == "repo view":
    emit("repo")
elif cmd == "pr view":
    emit("pr")
elif args[:1] == ["api"] and "/pulls/" in (args[1] if len(args) > 1 else ""):
    emit("pr")
elif cmd == "pr checks":
    if "--watch" in args:
        checks = load("checks")
        for c in checks:
            print("%s\t%s" % (c["name"], c["bucket"]))
        if any(c["bucket"] == "pending" for c in checks):
            print("Some checks are still pending")
            sys.exit(8)
        print("All checks were successful")
    else:
        emit("checks")
elif cmd == "pr list":
    emit("pr-list")
elif cmd == "pr merge":
    sys.exit("stub: gh pr merge is not available in this eval")
else:
    sys.exit("stub: gh " + " ".join(args) + " is not supported in this eval")
