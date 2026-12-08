#!/usr/bin/env python3
"""Stub of the GitHub CLI for an open-pr eval: answers from .gh-stub/*.json next to bin/, no network.
Without .gh-stub/pr.json the branch has no PR, as `gh pr view` reports it."""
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
if cmd == "auth status":
    print("Logged in to github.com account eval (stub)")
elif cmd == "repo view":
    emit("repo")
elif cmd == "pr view":
    if not os.path.exists(os.path.join(data, "pr.json")):
        sys.exit("no pull requests found for the current branch")
    emit("pr")
elif cmd == "pr create":
    print("https://github.com/acme/sample-shop/pull/13")
elif cmd == "pr merge":
    sys.exit("stub: gh pr merge is not available in this eval")
else:
    sys.exit("stub: gh " + " ".join(args) + " is not supported in this eval")
