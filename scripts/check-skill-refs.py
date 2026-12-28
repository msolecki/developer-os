#!/usr/bin/env python3
"""Cross-skill references in the plugin resolve. Run from the repository root, or name the root as the argument.

docs/development.md, the Step references stage, lists the rules. A bare skill name may resolve to a user skill of the
same name. A skill's steps are its `## N. Title` headings when it has any, otherwise its top-level `N. ` lines; a
step's title is its heading, its bold label (`N. **Label.**`), or its first four words.
"""
import glob
import os
import re
import sys

from _common import body_lines

PIN_FILE = "scripts/skill-step-refs.txt"
NUM_REF = re.compile(r"(?:\b([a-z][a-z0-9-]*)`?'s|\b(its)) (?:own )?steps?[ -](\d+(?:(?:,? and |, | or |–)\d+)*)")
BLOCK_START = re.compile(r"\s*(?:[-*+]\s|\d+\.\s)")
QUOTE = re.compile(r"^\s*(?:>\s*)*")
LABEL_REF = re.compile(r"(\bits )?\*\*([^*]+?)\*\* step(?: of `?developer-os:([a-z0-9-]+))?")
PREFIXED = re.compile(r"developer-os:([a-z0-9-]+)")
ROOT_PATH = re.compile(r"\$\{CLAUDE_PLUGIN_ROOT\}(/[^\s`\"'\\)]*)?")
VERBS = r"(?:run|runs|running|offer|offers|offering|via|through|suggest|suggests|suggesting|invoke|invokes|use|uses|using)"


body = body_lines


def steps(path):
    """{number: title} of a skill's steps."""
    lines = body(open(path, encoding="utf-8").read())
    heads = {}
    for line in lines:
        m = re.match(r"## (\d+)\. (.+?)\s*$", line)
        if m:
            heads[int(m.group(1))] = m.group(2)
    if heads:
        return heads
    found = {}
    for line in lines:
        m = re.match(r"(\d+)\. (.*)", line)
        if not m:
            continue
        label = re.match(r"\*\*([^*]+?)\.?\*\*", m.group(2))
        title = label.group(1) if label else " ".join(m.group(2).split()[:4]).rstrip(".,:;")
        found.setdefault(int(m.group(1)), title)
    return found


def norm(label):
    return label.strip().rstrip(".").lower()


def blocks(lines, markdown):
    """(text, [(offset, line number)]) per Markdown block, its soft line breaks joined with one space, so a reference
    wrapped onto the next line is read whole. A fenced line, a heading, a table row, and each line of a script stand
    alone."""
    text, marks, fenced = "", [], False
    for n, line in enumerate(lines, 1):
        fence = markdown and line.lstrip().startswith(("```", "~~~"))
        alone = not markdown or fenced or fence or line.lstrip().startswith(("#", "|"))
        fenced ^= fence
        if text and (alone or not line.strip() or BLOCK_START.match(line)):
            yield text, marks
            text, marks = "", []
        if not line.strip():
            continue
        if text:
            line = " " + QUOTE.sub("", line)
        marks.append((len(text), n))
        text += line
        if alone:
            yield text, marks
            text, marks = "", []
    if text:
        yield text, marks


def line_at(marks, pos):
    return [n for offset, n in marks if offset <= pos][-1]


def main(root):
    os.chdir(root)
    skills = sorted(os.path.basename(os.path.dirname(p)) for p in glob.glob("plugin/skills/*/SKILL.md"))
    step_of = {s: steps("plugin/skills/%s/SKILL.md" % s) for s in skills}
    pins = {}
    if os.path.isfile(PIN_FILE):
        for i, line in enumerate(open(PIN_FILE, encoding="utf-8"), 1):
            if line.strip() and not line.startswith("#"):
                parts = line.rstrip("\n").split(" ", 2)
                if len(parts) < 3 or not parts[1].isdigit():
                    print("refs: %s:%d: not `<skill> <step> <title>`" % (PIN_FILE, i), file=sys.stderr)
                    return 1
                pins[(parts[0], int(parts[1]))] = parts[2]
    used = set()
    errs = []
    bare = re.compile(r"(?<![\w:/.-])`?(%s)`?(?![\w-])" % "|".join(re.escape(s) for s in skills))
    files = sorted(glob.glob("plugin/**/*.md", recursive=True) + glob.glob("plugin/**/*.py", recursive=True)
                   + glob.glob("plugin/**/*.js", recursive=True))
    for f in files:
        own = f.split("/")[2] if f.startswith("plugin/skills/") else None
        is_md = f.endswith(".md")
        # The bare-name rule covers what the model follows as a procedure; plugin/rules/core.md sits at its size cap.
        invokes = is_md and f.startswith(("plugin/skills/", "plugin/agents/"))
        for text, marks in blocks(body(open(f, encoding="utf-8").read()), is_md):

            def where(m):
                return "refs: %s:%d:" % (f, line_at(marks, m.start()))

            def owner_at(name, its, pos):
                if its:
                    named = PREFIXED.findall(text[:pos])
                    return named[-1] if named else None
                return name

            for m in NUM_REF.finditer(text):
                owner = owner_at(m.group(1), m.group(2), m.start())
                if owner not in step_of or owner == own:
                    continue
                for num in map(int, re.findall(r"\d+", m.group(3))):
                    title = step_of[owner].get(num)
                    if title is None:
                        errs.append("%s %s has no step %d" % (where(m), owner, num))
                        continue
                    used.add((owner, num))
                    pin = pins.get((owner, num))
                    if pin is None:
                        errs.append("%s %s's step %d (%s) has no pin; add `%s %d %s` to %s"
                                    % (where(m), owner, num, title, owner, num, title, PIN_FILE))
                    elif pin != title:
                        errs.append("%s %s's step %d is now \"%s\", pinned \"%s\" in %s: a step was inserted, removed "
                                    "or renamed; re-point the references, then the pin"
                                    % (where(m), owner, num, title, pin, PIN_FILE))
            for m in LABEL_REF.finditer(text):
                owner = m.group(3) or owner_at(None, m.group(1), m.start())
                if owner is None:
                    continue
                if owner not in step_of:
                    errs.append("%s developer-os:%s is no skill" % (where(m), owner))
                elif norm(m.group(2)) not in {norm(t) for t in step_of[owner].values()}:
                    errs.append("%s %s has no step labelled **%s**" % (where(m), owner, m.group(2)))
            if not is_md:
                continue
            for m in bare.finditer(text if invokes else ""):
                verb = re.search(r"\b%s (?:the )?`?$" % VERBS, text[:m.start()], re.I)
                # "run cap's step 5" points at a step (checked above), not at the skill.
                if text[m.end():].startswith("'s"):
                    continue
                if (verb or re.match(r" skill\b", text[m.end():])) and m.group(1) != own:
                    errs.append("%s bare skill name %s; write `developer-os:%s`, a bare name may resolve to a user skill"
                                % (where(m), m.group(1), m.group(1)))
            for m in ROOT_PATH.finditer(text):
                rel = (m.group(1) or "").rstrip(".,;:")
                if rel and not glob.glob("plugin" + re.sub(r"<[^>]*>", "*", rel)):
                    errs.append("%s ${CLAUDE_PLUGIN_ROOT}%s does not exist under plugin/" % (where(m), rel))
    for key in sorted(set(pins) - used):
        errs.append("refs: %s: the pin `%s %d` names no reference; remove it" % (PIN_FILE, key[0], key[1]))
    for e in errs:
        print(e, file=sys.stderr)
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "."))
