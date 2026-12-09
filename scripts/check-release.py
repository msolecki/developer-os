#!/usr/bin/env python3
"""Release consistency: one version in the manifests, the marketplace pin, the changelog and the tag.

Run from the repository root (or pass --root DIR):
- versions [--tag vX.Y.Z]: plugin/.claude-plugin/plugin.json, every developer-os entry in
  .claude-plugin/marketplace.json and the first released section of CHANGELOG.md ("## [X.Y.Z] - date", the
  first after [Unreleased]) carry the same version; each entry installs the released tag (a git-subdir source
  of this repository, path plugin, ref "v" plus that version), so main can move ahead of the release (D20);
  with --tag, the tag is "v" plus that version; when that section is newer than the last v* tag and plugin/hooks/
  changed since that tag, the section has a "Hook changes" line (skipped with a note when no tag is visible).
- notes X.Y.Z: prints that CHANGELOG.md section's body, the release notes .github/workflows/release.yml publishes.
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
REPO_URL = "https://github.com/msolecki/developer-os.git"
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
        src = p.get("source")
        want = {"source": "git-subdir", "url": REPO_URL, "path": "plugin", "ref": "v" + version}
        if not isinstance(src, dict) or any(src.get(k) != v for k, v in want.items()):
            errs.append("%s: source %s, want %s, so installs get the released tag"
                        % (MARKET, json.dumps(src), json.dumps(want)))
    top = released(read(root, "CHANGELOG.md"))
    if top != version:
        errs.append("CHANGELOG.md: the first released section is [%s], %s has %s" % (top, PLUGIN, version))
    if tag is not None and tag != "v" + version:
        errs.append("tag %s: %s has %s, so the tag must be v%s" % (tag, PLUGIN, version, version))
    errs.extend(hook_changes(root, version))
    return errs


def git(root, *args):
    """Stdout of a git command in root, or None when git cannot run or the command fails."""
    try:
        r = subprocess.run(["git", "-C", root] + list(args), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                           universal_newlines=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    return r.stdout if r.returncode == 0 else None


def hook_changes(root, version):
    """Once the top released section is newer than the last v* tag, a change under plugin/hooks/ since that tag
    needs a "Hook changes" line in that section (hooks reach strangers: reviewers read that line first)."""
    last = git(root, "describe", "--tags", "--abbrev=0", "--match", "v*", "HEAD")
    last = last.strip() if last else ""
    if not last:
        print("release: no v* tag visible (shallow clone?); Hook changes rule skipped", file=sys.stderr)
        return []
    if last == "v" + version:
        return []
    changed = git(root, "diff", "--name-only", last + "..HEAD", "--", "plugin/hooks/")
    if not changed or not changed.strip():
        return []
    body = next((b for n, b in sections(read(root, "CHANGELOG.md")) if n == version), "")
    if "hook changes" in body.lower():
        return []
    return ["CHANGELOG.md: [%s] has no \"Hook changes\" line, but plugin/hooks/ changed since %s" % (version, last)]


def notes(root, version):
    for n, body in sections(read(root, "CHANGELOG.md")):
        if n == version:
            if not body.strip():
                return None, "CHANGELOG.md: section [%s] is empty" % version
            return body + "\n", None
    return None, "CHANGELOG.md: no section [%s]" % version


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=".")
    sub = ap.add_subparsers(dest="cmd", required=True)
    v = sub.add_parser("versions")
    v.add_argument("--tag")
    n = sub.add_parser("notes")
    n.add_argument("version")
    a = ap.parse_args()
    if a.cmd == "notes":
        text, err = notes(a.root, a.version)
        if err:
            print("release: " + err, file=sys.stderr)
            return 1
        sys.stdout.write(text)
        return 0
    errs = versions(a.root, a.tag)
    for e in errs:
        print("release: " + e, file=sys.stderr)
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main())
