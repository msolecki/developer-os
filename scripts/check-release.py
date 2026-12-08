#!/usr/bin/env python3
"""Release consistency: one version in the manifests, the changelog and the tag, and no unbumped plugin change.

Run from the repository root (or pass --root DIR):
- versions [--tag vX.Y.Z]: plugin/.claude-plugin/plugin.json, every developer-os entry in
  .claude-plugin/marketplace.json and the first released section of CHANGELOG.md ("## [X.Y.Z] - date", the
  first after [Unreleased]) carry the same version; with --tag, the tag is "v" plus that version.
- notes X.Y.Z: prints that CHANGELOG.md section's body, the release notes .github/workflows/release.yml publishes.
- bump BASE: fails when plugin/ differs between the git revision BASE and HEAD while plugin.json's version
  does not. Claude Code caches an install by that version, so an unbumped change never reaches users. CI runs it
  on a push to main with BASE the latest v* tag; on development an unreleased change is the normal state.
Exit 0 when consistent, 1 with one message per problem otherwise.
"""
import argparse
import json
import os
import re
import subprocess
import sys

PLUGIN = "plugin/.claude-plugin/plugin.json"
MARKET = ".claude-plugin/marketplace.json"
HEADING = re.compile(r"^## \[([^\]]+)\]")


def sections(text):
    """[(name, body)] for each "## [name]" heading of a Keep a Changelog file, in order."""
    out = []
    for line in text.splitlines():
        m = HEADING.match(line)
        if m:
            out.append([m.group(1), []])
        elif out:
            out[-1][1].append(line)
    return [(n, "\n".join(b).strip("\n")) for n, b in out]


def released(text):
    return next((n for n, _ in sections(text) if n.lower() != "unreleased"), None)


def read(root, rel):
    with open(os.path.join(root, rel), encoding="utf-8") as f:
        return f.read()


def versions(root, tag):
    errs = []
    version = json.loads(read(root, PLUGIN)).get("version")
    if not version:
        return ["%s: no version" % PLUGIN]
    entries = [p for p in json.loads(read(root, MARKET)).get("plugins", []) if p.get("name") == "developer-os"]
    if not entries:
        errs.append("%s: no developer-os entry" % MARKET)
    for p in entries:
        if p.get("version") != version:
            errs.append("%s: version %s, %s has %s" % (MARKET, p.get("version"), PLUGIN, version))
    top = released(read(root, "CHANGELOG.md"))
    if top != version:
        errs.append("CHANGELOG.md: the first released section is [%s], %s has %s" % (top, PLUGIN, version))
    if tag is not None and tag != "v" + version:
        errs.append("tag %s: %s has %s, so the tag must be v%s" % (tag, PLUGIN, version, version))
    return errs


def notes(root, version):
    for n, body in sections(read(root, "CHANGELOG.md")):
        if n == version:
            if not body.strip():
                return None, "CHANGELOG.md: section [%s] is empty" % version
            return body + "\n", None
    return None, "CHANGELOG.md: no section [%s]" % version


def git(root, *args):
    return subprocess.run(["git", "-C", root] + list(args), capture_output=True, text=True)


def bump(root, base):
    if git(root, "rev-parse", "--verify", "--quiet", base + "^{commit}").returncode != 0:
        return ["bump: %s is no commit" % base]
    if git(root, "diff", "--quiet", base, "HEAD", "--", "plugin/").returncode == 0:
        return []
    old = git(root, "show", "%s:%s" % (base, PLUGIN))
    old_version = json.loads(old.stdout).get("version") if old.returncode == 0 else None
    new_version = json.loads(read(root, PLUGIN)).get("version")
    if old_version == new_version:
        return ["bump: plugin/ changed since %s but %s still has version %s; bump it in both manifests"
                % (base, PLUGIN, new_version)]
    return []


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=".")
    sub = ap.add_subparsers(dest="cmd", required=True)
    v = sub.add_parser("versions")
    v.add_argument("--tag")
    n = sub.add_parser("notes")
    n.add_argument("version")
    b = sub.add_parser("bump")
    b.add_argument("base")
    a = ap.parse_args()
    if a.cmd == "notes":
        text, err = notes(a.root, a.version)
        if err:
            print("release: " + err, file=sys.stderr)
            return 1
        sys.stdout.write(text)
        return 0
    errs = versions(a.root, a.tag) if a.cmd == "versions" else bump(a.root, a.base)
    for e in errs:
        print("release: " + e, file=sys.stderr)
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main())
