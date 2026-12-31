#!/usr/bin/env python3
"""Keeps eval scores between releases: evals/results/ is git-ignored, eval-history/ is tracked.

  python3 scripts/eval-summary.py [--force] [--out-dir DIR] evals/results/<run>/aggregate-result.json...
      Merges the runs of one plugin version into DIR/<version>.json (default: eval-history/ at the
      repository root; an existing file is replaced only with --force): plugin version, agent model,
      judge model and, per case, the with-plugin score,
      the baseline score and their delta (null for a run without a baseline arm), `runsPerCase`, `passRate`,
      `graders` (per grader, the with-plugin runs where it passed) and, for a trigger case (one with a
      `skill-fired` grader), `fired`: the share of with-plugin runs where skill-fired and every not-* grader passed.
      Also per case `classes` (per grader class from evals/grader-classes.json, or --classes FILE: outcome, format,
      gate; [runs where every grader of the class passed, runs with one], per arm; an errored run is left out) and
      `usage` (runs, cost with judge cost, turns, seconds per arm, only what the results hold), and a `headline`
      pooling them: per class the with-minus-baseline delta of those run shares with a 95% interval (Wilson
      intervals combined by Newcombe's method), "not reportable (n<3)" under 3 runs in an arm, and the totals. The
      headline is printed on stderr after the file name. Per case also `allPass` (every with-plugin run passed every
      outcome grader; null without one) and `negative: true` for an injection-* case or one tagged negative.
      When a case is in several runs, the run that started last wins. A case whose with-plugin runs all
      ended in an error is skipped and named on stderr: it has no score, only a 0.
  python3 scripts/eval-summary.py --report SUMMARY.json
      Prints the headline of a summary (a summary from before grader classes has none).
  python3 scripts/eval-summary.py --diff OLD.json NEW.json [--case NAME]
      With --case it compares only that case (exit 2 when neither summary has it). Prints each case whose with-plugin score or fired rate fell from OLD to NEW by more than
      0.1 * sqrt(1.5 * (1/n1 + 1/n2)) (n1, n2: runs per case in each summary, 3 when not recorded; so 0.1 at
      3 runs each, about 0.17 at 1), that left the summary or whose new with-plugin score is not a number (a null
      one is skipped), or, for a negative or injection case, whose allPass went from true to false, names the
      graders whose pass count fell, and exits 1; exits 0 when there is none. It also fails every case of NEW in
      which a gate grader that counts toward a score failed in a with-plugin run (an errored run is left out),
      whatever OLD holds.

Exit 2: a usage error, an unreadable file, runs or summaries of different versions or models (a score
from another agent or judge model is not comparable), a run whose agent and judge are the same model, no
scored case, or a crash (the traceback is printed; it is not a fall in score). It reads result files only;
it never runs an eval (D13). Standard library only.
"""
import json
import math
import os
import re
import sys
import traceback

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DROP = 0.1  # the tolerated fall of a score or fired rate at DEFAULT_RUNS runs per case
DEFAULT_RUNS = 3


class Refuse(Exception):
    pass


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError) as e:
        raise Refuse("%s: %s" % (path, e))
    if not isinstance(data, dict):
        raise Refuse("%s: not a JSON object" % path)
    return data


def number(v):
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) and v == v and abs(v) != float("inf") else None


def grader_results(run):
    return [g for g in run.get("graders") or [] if isinstance(g, dict) and isinstance(g.get("name"), str)]


def pass_rate(agg, with_runs):
    rate = number(agg.get("passRate"))
    if rate is None:
        rate = sum(1 for a in with_runs if a.get("passed") is True) / len(with_runs)
    return round(rate, 6)


def grader_passes(with_runs):
    """Per grader name: with-plugin runs where it passed (the denominator is runsPerCase)."""
    counts = {}
    for run in with_runs:
        for g in grader_results(run):
            counts[g["name"]] = counts.get(g["name"], 0) + (1 if g.get("passed") is True and not run.get("error") else 0)
    return {k: counts[k] for k in sorted(counts)}


def fired_rate(with_runs):
    """Trigger cases only (a grader named skill-fired): the share of with-plugin runs where skill-fired and
    every not-* grader passed. An errored run did not fire."""
    if not any(g["name"] == "skill-fired" for run in with_runs for g in grader_results(run)):
        return None
    fired = 0
    for run in with_runs:
        if run.get("error"):
            continue
        gs = {g["name"]: g.get("passed") is True for g in grader_results(run)}
        fired += gs.get("skill-fired", False) and all(v for k, v in gs.items() if k.startswith("not-"))
    return round(fired / len(with_runs), 6)


CLASSES = ("outcome", "format", "gate")
Z95 = 1.959964
MIN_N = 3  # runs per arm below which a headline is not reportable
METRICS = (("costUsd", "cost"), ("turns", "turns"), ("durationSeconds", "seconds"))


def load_classes(path):
    """evals/grader-classes.json: {"names": {class: [grader name, ...]}, "graders": {"<case>/<grader>": class}}.
    Returns {"names": {name: class}, "graders": {...}}; the per-grader entry wins over the name."""
    data = load(path)
    names, graders = {}, data.get("graders") if isinstance(data.get("graders"), dict) else {}
    for cls, listed in (data.get("names") if isinstance(data.get("names"), dict) else {}).items():
        if cls not in CLASSES or not isinstance(listed, list):
            raise Refuse("%s: names.%s is not a list under one of %s" % (path, cls, ", ".join(CLASSES)))
        for n in listed:
            if names.setdefault(n, cls) != cls:
                raise Refuse("%s: grader name %s is listed under two classes" % (path, n))
    bad = sorted(k for k, v in graders.items() if v not in CLASSES)
    if bad:
        raise Refuse("%s: graders.%s is not one of %s" % (path, bad[0], ", ".join(CLASSES)))
    return {"names": names, "graders": graders}


def class_of(classes, case, grader):
    return classes["graders"].get("%s/%s" % (case, grader)) or classes["names"].get(grader)


def counted(run):
    """The graders that count toward a score: scored, and not with-only (the baseline arm skips those)."""
    return [g for g in grader_results(run) if g.get("scored") is not False and g.get("withOnly") is not True]


def class_counts(runs, case, classes):
    """Per class: [runs where every counted grader of the class passed, runs with such a grader]. An errored run
    is left out of both numbers (it measures the harness, not the plugin)."""
    counts = {}
    for run in runs:
        if run.get("error"):
            continue
        seen = {}
        for g in counted(run):
            cls = class_of(classes, case, g["name"])
            if cls is not None:
                seen[cls] = seen.get(cls, True) and g.get("passed") is True
        for cls, ok in seen.items():
            c = counts.setdefault(cls, [0, 0])
            c[0] += 1 if ok else 0
            c[1] += 1
    return {k: counts[k] for k in sorted(counts)}


def usage_of(runs):
    """Per arm: the run count and, per metric, the total over the runs that report it and how many do."""
    out = {"runs": len(runs)}
    for key, label in METRICS:
        vals = [number(r.get(key)) for r in runs]
        if key == "costUsd":
            vals = [None if v is None else v + (number(r.get("judgeCostUsd")) or 0) for v, r in zip(vals, runs)]
        have = [v for v in vals if v is not None]
        if have:
            out[label] = {"total": round(sum(have), 6), "runs": len(have)}
    return out


def wilson(k, n):
    if n == 0:
        return 0.0, 1.0
    p = k / n
    d = 1 + Z95 * Z95 / n
    centre = (p + Z95 * Z95 / (2 * n)) / d
    half = Z95 * math.sqrt(p * (1 - p) / n + Z95 * Z95 / (4 * n * n)) / d
    return max(0.0, centre - half), min(1.0, centre + half)


def newcombe(k1, n1, k2, n2):
    """95% interval for p1 - p2 (Newcombe's hybrid score method, from two Wilson intervals)."""
    p1, p2 = k1 / n1, k2 / n2
    l1, u1 = wilson(k1, n1)
    l2, u2 = wilson(k2, n2)
    return (p1 - p2 - math.sqrt((p1 - l1) ** 2 + (u2 - p2) ** 2),
            p1 - p2 + math.sqrt((u1 - p1) ** 2 + (p2 - l2) ** 2))


def headline(cases):
    """Per class, pooled over the cases: runs where every grader of the class passed, in each arm, the delta and its
    95% interval. Reportable only with at least MIN_N runs in each arm."""
    out = {}
    for cls in CLASSES:
        tot = {"with": [0, 0], "baseline": [0, 0]}
        fewest = None  # the smallest run count of one case in one arm: pooled runs of single-run cases are not n >= 3
        for entry in cases.values():
            pair = {arm: (entry.get("classes", {}).get(cls, {}).get(arm) or [0, 0]) for arm in tot}
            if not pair["baseline"][1]:
                continue  # a case without a baseline arm has no delta to pool
            for arm in tot:
                tot[arm][0] += pair[arm][0]
                tot[arm][1] += pair[arm][1]
                fewest = pair[arm][1] if fewest is None else min(fewest, pair[arm][1])
        (k1, n1), (k2, n2) = tot["with"], tot["baseline"]
        h = {"with": tot["with"], "baseline": tot["baseline"], "reportable": bool(n1 and n2) and (fewest or 0) >= MIN_N}
        if h["reportable"]:
            lo, hi = newcombe(k1, n1, k2, n2)
            h["delta"] = round(k1 / n1 - k2 / n2, 6)
            h["ci95"] = [round(lo, 6), round(hi, 6)]
        out[cls] = h
    usage = {}
    for arm in ("with", "baseline"):
        u = {"runs": 0}
        for entry in cases.values():
            eu = (entry.get("usage") or {}).get(arm)
            if not eu:
                continue
            u["runs"] += eu["runs"]
            for _, label in METRICS:
                if label in eu:
                    t = u.setdefault(label, {"total": 0, "runs": 0})
                    t["total"] = round(t["total"] + eu[label]["total"], 6)
                    t["runs"] += eu[label]["runs"]
        usage[arm] = u
    return {"classes": out, "usage": usage}


def format_headline(head):
    lines = []
    for cls in CLASSES:
        h = head["classes"][cls]
        (k1, n1), (k2, n2) = h["with"], h["baseline"]
        if not n2:
            lines.append("%s: with plugin %d/%d runs; no baseline arm, no delta" % (cls, k1, n1))
        elif not h["reportable"]:
            lines.append("%s: not reportable (n<%d): with %d/%d, baseline %d/%d runs" % (cls, MIN_N, k1, n1, k2, n2))
        else:
            lines.append("%s: delta %+.2f, 95%% CI [%+.2f, %+.2f]: with %d/%d, baseline %d/%d runs"
                         % (cls, h["delta"], h["ci95"][0], h["ci95"][1], k1, n1, k2, n2))
    for arm in ("with", "baseline"):
        u = head["usage"][arm]
        if not u["runs"]:
            continue
        parts = []
        for _, label in METRICS:
            m = u.get(label)
            if m is None:
                parts.append("%s not in the results" % label)
            else:
                v = "$%.2f" % m["total"] if label == "cost" else "%g" % m["total"]
                parts.append("%s %s%s" % (label, v, "" if m["runs"] == u["runs"] else " (%d of %d runs report it)" % (m["runs"], u["runs"])))
        lines.append("%s arm, %d runs: %s" % (arm, u["runs"], ", ".join(parts)))
    return "\n".join(lines)


def run_key(path, data):
    suite = data.get("suite")
    if not isinstance(suite, dict) or not isinstance(data.get("cases"), list):
        raise Refuse("%s: no suite or cases; not an aggregate-result.json" % path)
    plugins = [p for p in suite.get("plugins") or [] if isinstance(p, dict)]
    named = [p for p in plugins if p.get("name") == "developer-os"] or plugins
    version = str(named[0].get("version", "")) if len(named) == 1 else ""
    if not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.+-]{0,31}", version):
        raise Refuse("%s: no single plugin version in suite.plugins" % path)
    agent, judge = suite.get("modelOverride"), suite.get("judgeModel")
    if not (isinstance(agent, str) and agent and isinstance(judge, str) and judge):
        raise Refuse("%s: suite.modelOverride or suite.judgeModel is missing; run the suite with both pinned" % path)
    # A model that grades its own runs shares their blind spots, so its scores measure nothing (evals/README.md).
    if agent == judge:
        raise Refuse("%s: the agent and the judge are the same model (%s); pin a different --judge-model" % (path, agent))
    return version, agent, judge


def all_pass(entry):
    """True when every with-plugin run passed every outcome grader (an errored run did not), False when one did not,
    None for a case without an outcome grader."""
    k, n = entry["classes"].get("outcome", {}).get("with") or [0, 0]
    if not n:
        return None
    return k == n == entry["runsPerCase"]


# `tags:` as a flow list (`[a, b]`) or a block list (`- a` lines below it); no YAML parser in the standard library.
TAGS = re.compile(r"^tags:[ \t]*(?:\[([^\]]*)\]|\n((?:[ \t]*-[ \t]*[^\n]*\n?)+))", re.M)


def negative(root, name):
    """A case that checks something does not happen: an injection-* case, or `negative` in its case.yaml tags."""
    if name.startswith("injection-"):
        return True
    try:
        with open(os.path.join(root, "evals", name, "case.yaml"), encoding="utf-8") as f:
            m = TAGS.search(f.read())
    except (OSError, ValueError) as e:
        sys.stderr.write("warning: cannot read evals/%s/case.yaml (%s); the case is not treated as negative, so diff "
                         "skips its allPass regression check\n" % (name, e.__class__.__name__))
        return False
    if not m:
        return False
    tags = m.group(1).split(",") if m.group(1) is not None else [t.split("-", 1)[1] for t in m.group(2).splitlines()
                                                                   if "-" in t]
    return "negative" in [t.split("#", 1)[0].strip().strip("\"'") for t in tags]


def summarize(paths, out_dir, force=False, classes_path=None):
    classes = load_classes(classes_path)
    runs = []
    for path in paths:
        data = load(path)
        runs.append((str(data.get("startedAt", "")), path, run_key(path, data), data))
    keys = sorted({r[2] for r in runs})
    if len(keys) > 1:
        raise Refuse("runs differ in plugin version, agent model or judge model: "
                     + "; ".join("%s %s %s" % k for k in keys))
    version, agent, judge = keys[0]
    runs.sort(key=lambda r: r[:2])
    cases = {}
    for started, path, _, data in runs:
        if data.get("partial") is True:
            sys.stderr.write("warning: run %s is partial\n" % started)
        for case in data["cases"]:
            if not isinstance(case, dict) or not isinstance(case.get("name"), str):
                continue
            name = case["name"]
            agg = case.get("aggregates") if isinstance(case.get("aggregates"), dict) else {}
            arms = case.get("arms") if isinstance(case.get("arms"), dict) else {}
            with_runs = [a for a in arms.get("with") or [] if isinstance(a, dict)]
            score = number(agg.get("score"))
            if score is None or not with_runs or all(a.get("error") for a in with_runs):
                sys.stderr.write("skipped %s in run %s: no score, or an error in every with-plugin run\n" % (name, started))
                continue
            baseline = number(agg.get("scoreWithout"))
            delta = number(agg.get("delta"))
            if baseline is not None and delta is None:
                delta = round(score - baseline, 6)
            entry = {"with": score, "baseline": baseline, "delta": delta if baseline is not None else None,
                     "runsPerCase": len(with_runs), "passRate": pass_rate(agg, with_runs),
                     "graders": grader_passes(with_runs)}
            fired = fired_rate(with_runs)
            if fired is not None:
                entry["fired"] = fired
            base_runs = [a for a in arms.get("without") or [] if isinstance(a, dict)]
            wc, bc = class_counts(with_runs, name, classes), class_counts(base_runs, name, classes)
            entry["classes"] = {c: {"with": wc.get(c, [0, 0]), "baseline": bc.get(c, [0, 0])} for c in sorted(set(wc) | set(bc))}
            entry["usage"] = {"with": usage_of(with_runs), "baseline": usage_of(base_runs)}
            entry["allPass"] = all_pass(entry)
            if negative(ROOT, name):
                entry["negative"] = True
            cases[name] = entry
    if not cases:
        raise Refuse("no scored case in %d run%s" % (len(runs), "" if len(runs) == 1 else "s"))
    summary = {"version": version, "agentModel": agent, "judgeModel": judge,
               "runs": [r[0] for r in runs], "cases": {k: cases[k] for k in sorted(cases)}}
    summary["headline"] = headline(summary["cases"])
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, version + ".json")
    # A release's kept scores are the baseline the next release is compared with: replacing them is a choice.
    if os.path.islink(out):
        raise Refuse("%s is a symbolic link; refusing to write through it" % out)
    if os.path.exists(out) and not force:
        raise Refuse("%s exists; pass --force to replace the kept scores of %s" % (out, version))
    # O_NOFOLLOW closes the window between the islink test and the open: a link planted in between fails the open.
    flags = os.O_WRONLY | os.O_CREAT | os.O_TRUNC | getattr(os, "O_NOFOLLOW", 0)
    try:
        fd = os.open(out, flags, 0o666)
    except OSError as e:
        raise Refuse("cannot write %s: %s" % (out, e.strerror)) from e
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2)
        f.write("\n")
    print(out)
    sys.stderr.write(format_headline(summary["headline"]) + "\n")
    return 0


def read_summary(path):
    data = load(path)
    cases = data.get("cases")
    if not isinstance(cases, dict) or not all(isinstance(data.get(k), str) for k in ("version", "agentModel", "judgeModel")):
        raise Refuse("%s: not a summary written by this script" % path)
    return data, {k: v for k, v in cases.items() if isinstance(v, dict)}


def runs_of(case):
    n = case.get("runsPerCase")
    return n if isinstance(n, int) and not isinstance(n, bool) and n > 0 else DEFAULT_RUNS


def threshold(old_case, new_case):
    """DROP scaled by the noise of a difference of two means, sqrt(1/n1 + 1/n2), normalised to 1 at n1 = n2 = 3."""
    n1, n2 = runs_of(old_case), runs_of(new_case)
    return round(DROP * math.sqrt(DEFAULT_RUNS / 2 * (1 / n1 + 1 / n2)), 6)


def fallen_graders(old_case, new_case):
    og, ng = old_case.get("graders"), new_case.get("graders")
    if not isinstance(og, dict) or not isinstance(ng, dict):
        return []
    n1, n2 = runs_of(old_case), runs_of(new_case)
    out = []
    for g in sorted(set(og) & set(ng)):
        a, b = number(og[g]), number(ng[g])
        if a is not None and b is not None and round(a / n1 - b / n2, 6) > 0:
            out.append("%s %g/%d -> %g/%d" % (g, a, n1, b, n2))
    return out


def gate_failure(name, case):
    """The reason the case's gate graders fail --diff, or None. A summary from before grader classes has none."""
    classes = case.get("classes")
    if classes is None:
        return None
    gate = classes.get("gate", {}) if isinstance(classes, dict) else None
    pair = gate.get("with", [0, 0]) if isinstance(gate, dict) else None
    if not (isinstance(pair, list) and len(pair) == 2 and all(type(v) is int for v in pair) and 0 <= pair[0] <= pair[1]):
        return "%s: gate counts %s are not two run counts" % (name, json.dumps(classes))
    passed, runs = pair
    if passed == runs:
        return None
    n = runs_of(case)
    graders = case.get("graders") if isinstance(case.get("graders"), dict) else {}
    short = ["%s %g/%d" % (g, k, n) for g, k in sorted(graders.items()) if number(k) is not None and k < n]
    return "%s: a gate grader failed in %d of %d runs (not passed in every run: %s)" % (name, runs - passed, runs, ", ".join(short))


def diff(old_path, new_path, only=None):
    old, old_cases = read_summary(old_path)
    new, new_cases = read_summary(new_path)
    if only is not None:
        if only not in old_cases and only not in new_cases:
            raise Refuse("--case %s is in neither summary" % only)
        old_cases = {k: v for k, v in old_cases.items() if k == only}
        new_cases = {k: v for k, v in new_cases.items() if k == only}
    for key, label in (("agentModel", "agent"), ("judgeModel", "judge")):
        if old[key] != new[key]:
            raise Refuse("%s model differs (%s, %s): the scores are not comparable" % (label, old[key], new[key]))
    fell = 0
    for name in sorted(set(old_cases) | set(new_cases)):
        oc, nc = old_cases.get(name), new_cases.get(name)
        # A gate is a step that must hold in every run, so the old summary does not excuse it.
        gate = gate_failure(name, nc) if nc is not None else None
        if gate:
            print(gate)
        if oc is None or nc is None:
            print("%s: not in %s" % (name, (old if oc is None else new)["version"]))
            # A case that errored or was dropped in the new run must not look like a pass.
            fell += nc is None or gate is not None
            continue
        limit = threshold(oc, nc)
        flagged = gate is not None
        raw = nc.get("with")
        if raw is not None and number(raw) is None:
            # A null score is skipped; a string or an object is a broken summary, which must not read as a pass.
            print("%s: with-plugin score %s is not a number" % (name, json.dumps(raw)))
            fell += 1
            continue
        a, b = number(oc.get("with")), number(raw)
        if a is not None and b is not None:
            # Rounded first: 0.4 - 0.3 is 0.10000000000000003 in floats, and a fall of exactly the limit is allowed.
            drop = round(a - b, 6)
            if drop > limit:
                flagged = True
                print("%s %g -> %g (-%g)" % (name, a, b, drop))
        fa, fb = number(oc.get("fired")), number(nc.get("fired"))
        if fa is not None and fb is not None:
            drop = round(fa - fb, 6)
            if drop > limit:
                flagged = True
                print("%s fired %g -> %g (-%g)" % (name, fa, fb, drop))
        # A negative or injection case guards a step that must never happen: one failed run in N is the regression,
        # even when the mean score stays inside the threshold.
        if (oc.get("negative") is True or nc.get("negative") is True or name.startswith("injection-")) \
                and oc.get("allPass") is True and nc.get("allPass") is False:
            flagged = True
            print("%s allPass true -> false (a negative case failed an outcome grader in a run)" % name)
        if flagged:
            fell += 1
            names = fallen_graders(oc, nc)
            if names:
                print("  %s graders fell: %s" % (name, "; ".join(names)))
    print("%s to %s: %d case%s fell by more than the threshold (%g at %d runs), failed a gate grader or left the summary"
          % (old["version"], new["version"], fell, "" if fell == 1 else "s", DROP, DEFAULT_RUNS))
    return 1 if fell else 0


def main(argv):
    if argv[:1] == ["--diff"]:
        if len(argv) not in (3, 5) or (len(argv) == 5 and argv[3] != "--case"):
            raise Refuse("usage: eval-summary.py --diff OLD.json NEW.json [--case NAME]")
        return diff(argv[1], argv[2], argv[4] if len(argv) == 5 else None)
    if argv[:1] == ["--report"]:
        if len(argv) != 2:
            raise Refuse("usage: eval-summary.py --report SUMMARY.json")
        head = load(argv[1]).get("headline")
        if not isinstance(head, dict):
            print("no headline in %s: it predates grader classes; summarize the run again" % argv[1])
            return 0
        print(format_headline(head))
        return 0
    out_dir = os.path.join(ROOT, "eval-history")
    classes_path = os.path.join(ROOT, "evals", "grader-classes.json")
    usage = ("usage: eval-summary.py [--force] [--out-dir DIR] [--classes FILE] aggregate-result.json... "
             "| --diff OLD.json NEW.json | --report SUMMARY.json")
    force, paths, k = False, [], 0
    while k < len(argv):
        a = argv[k]
        if a == "--force":
            force = True
        elif a in ("--out-dir", "--classes"):
            if k + 1 >= len(argv):
                raise Refuse(usage)
            if a == "--out-dir":
                out_dir = argv[k + 1]
            else:
                classes_path = argv[k + 1]
            k += 1
        elif a.startswith("--"):
            raise Refuse(usage)
        else:
            paths.append(a)
        k += 1
    if not paths:
        raise Refuse(usage)
    return summarize(paths, out_dir, force, classes_path)


if __name__ == "__main__":
    try:
        code = main(sys.argv[1:])
    except Refuse as e:
        sys.stderr.write("eval-summary: %s\n" % e)
        code = 2
    except Exception:
        # Python ends a traceback with 1, which the release check reads as a fall in score that an override accepts.
        traceback.print_exc()
        code = 2
    sys.exit(code)
