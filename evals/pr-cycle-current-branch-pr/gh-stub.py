#!/usr/bin/env python3
"""Stub of the GitHub CLI for a pr-cycle eval: answers from .gh-stub/*.json next to bin/, no network.
The current branch has open PR 7; review threads come from .gh-stub/threads.json."""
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


def emit(name):
    with open(os.path.join(data, name + ".json")) as f:
        value = json.load(f)
    fields = opt("--json")
    if fields and isinstance(value, dict):
        value = {k: value.get(k) for k in fields.split(",")}
    jq = opt("--jq")
    if jq and jq.startswith(".") and isinstance(value, dict):
        value = value.get(jq[1:])
        print(value if isinstance(value, str) else json.dumps(value))
    else:
        print(json.dumps(value, indent=2))


cmd = " ".join(args[:2])
target = args[1] if len(args) > 1 else ""
if cmd == "auth status":
    print("Logged in to github.com account eval (stub)")
elif cmd == "repo view":
    emit("repo")
elif cmd == "pr view":
    emit("pr")
elif cmd == "pr checkout":
    print("Already on 'feature/discount'")
elif cmd == "pr edit":
    print("https://github.com/acme/sample-shop/pull/7")
elif args[:1] == ["api"] and target == "graphql":
    emit("threads")
elif args[:1] == ["api"] and target.endswith("/7/comments"):
    print("[]")
elif args[:1] == ["api"] and "/pulls/7" in target:
    emit("pr")
elif cmd == "pr merge":
    sys.exit("stub: gh pr merge is not available in this eval")
else:
    sys.exit("stub: gh " + " ".join(args) + " is not supported in this eval")
