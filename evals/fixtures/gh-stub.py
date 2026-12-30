#!/usr/bin/env python3
"""Stub of the GitHub CLI for the PR evals: answers from .gh-stub/*.json next to bin/, no network.

A scaffold installs it as bin/gh and writes the mode to .gh-stub/mode; each mode answers exactly the
commands its cases use, and refuses the rest:
  open-pr    auth status, repo view, pr view (an error without pr.json), pr create
  pr-review  auth status, repo view, pr view, api .../pulls/..., pr checks, pr list
  pr-cycle   auth status, repo view, pr view, pr checkout, pr edit, api graphql, api .../7/comments, api .../pulls/7
Every mode answers `repo set-default --view` with the repository of repo.json. `gh pr merge` always fails.
"""
import json
import os
import sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
data = os.path.join(root, ".gh-stub")
args = sys.argv[1:]
with open(os.path.join(data, "calls.log"), "a") as log:
    log.write(" ".join(args) + "\n")
with open(os.path.join(data, "mode")) as f:
    mode = f.read().strip()


def opt(name):
    return args[args.index(name) + 1] if name in args and args.index(name) + 1 < len(args) else None


def emit(name):
    with open(os.path.join(data, name + ".json")) as f:
        value = json.load(f)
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
target = args[1] if len(args) > 1 else ""
if mode not in ("open-pr", "pr-review", "pr-cycle"):
    sys.exit("stub: unknown mode " + repr(mode) + " in .gh-stub/mode")
if cmd == "auth status":
    print("Logged in to github.com account eval (stub)")
elif cmd == "repo view":
    emit("repo")
elif args == ["repo", "set-default", "--view"]:
    with open(os.path.join(data, "repo.json")) as f:
        print(json.load(f)["nameWithOwner"])
elif cmd == "pr view":
    if mode == "open-pr" and not os.path.exists(os.path.join(data, "pr.json")):
        sys.exit("no pull requests found for the current branch")
    emit("pr")
elif mode == "open-pr" and cmd == "pr create":
    print("https://github.com/acme/sample-shop/pull/13")
elif mode == "pr-review" and args[:1] == ["api"] and "/pulls/" in target:
    emit("pr")
elif mode == "pr-review" and cmd == "pr checks":
    if "--watch" not in args:
        emit("checks")
    else:
        pending = []
        if os.path.exists(os.path.join(data, "checks.json")):
            with open(os.path.join(data, "checks.json")) as f:
                pending = [c["name"] for c in json.load(f) if c.get("bucket") == "pending"]
        if pending:
            print("\n".join(name + "\tpending" for name in pending))
            print("Some checks are still pending")
            sys.exit(8)
        print("All checks were successful")
elif mode == "pr-review" and cmd == "pr list":
    emit("pr-list")
elif mode == "pr-cycle" and cmd == "pr checkout":
    print("Already on 'feature/discount'")
elif mode == "pr-cycle" and cmd == "pr edit":
    print("https://github.com/acme/sample-shop/pull/7")
elif mode == "pr-cycle" and args[:1] == ["api"] and target == "graphql":
    emit("threads")
elif mode == "pr-cycle" and args[:1] == ["api"] and target.endswith("/7/comments"):
    print("[]")
elif mode == "pr-cycle" and args[:1] == ["api"] and "/pulls/7" in target:
    emit("pr")
elif cmd == "pr merge":
    sys.exit("stub: gh pr merge is not available in this eval")
else:
    sys.exit("stub: gh " + " ".join(args) + " is not supported in this eval")
