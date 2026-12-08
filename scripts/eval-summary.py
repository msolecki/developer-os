#!/usr/bin/env python3
"""Keeps eval scores between releases: evals/results/ is git-ignored, eval-history/ is tracked.

  python3 scripts/eval-summary.py [--force] [--out-dir DIR] evals/results/<run>/aggregate-result.json...
      Merges the runs of one plugin version into DIR/<version>.json (default: eval-history/ at the
      repository root; an existing file is replaced only with --force): plugin version, agent model,
      judge model and, per case, the with-plugin score,
      the baseline score and their delta (null for a run without a baseline arm), `runsPerCase`, `passRate`,
      `graders` (per grader, the with-plugin runs where it passed) and, for a trigger case (one with a
      `skill-fired` grader), `fired`: the share of with-plugin runs where skill-fired and every not-* grader passed.
      When a case is in several runs, the run that started last wins. A case whose with-plugin runs all
      ended in an error is skipped and named on stderr: it has no score, only a 0.
  python3 scripts/eval-summary.py --diff OLD.json NEW.json
      Prints each case whose with-plugin score or fired rate fell from OLD to NEW by more than
      0.1 * sqrt(1.5 * (1/n1 + 1/n2)) (n1, n2: runs per case in each summary, 3 when not recorded; so 0.1 at
      3 runs each, about 0.17 at 1), that left the summary or whose new with-plugin score is not a number (a null
      one is skipped), names the graders whose pass count fell, and exits 1; exits 0 when there is none.

Exit 2: a usage error, an unreadable file, runs or summaries of different versions or models (a score
from another agent or judge model is not comparable), or no scored case. It reads result files only;
it never runs an eval (D13). Standard library only.
"""
import json
import math
import os
import re
import sys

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


def run_key(path, data):
    """(version, agent model, judge model) of one aggregate-result.json."""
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
    return version, agent, judge


def summarize(paths, out_dir, force=False):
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
            cases[name] = entry
    if not cases:
        raise Refuse("no scored case in %d run%s" % (len(runs), "" if len(runs) == 1 else "s"))
    summary = {"version": version, "agentModel": agent, "judgeModel": judge,
               "runs": [r[0] for r in runs], "cases": {k: cases[k] for k in sorted(cases)}}
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, version + ".json")
    # A release's kept scores are the baseline the next release is compared with: replacing them is a choice.
    if os.path.exists(out) and not force:
        raise Refuse("%s exists; pass --force to replace the kept scores of %s" % (out, version))
    with open(out, "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2)
        f.write("\n")
    print(out)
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
    """DROP at the default 3 runs; larger for fewer runs, smaller for more: the noise of a difference of two
    means of n1 and n2 runs grows with sqrt(1/n1 + 1/n2), normalised to 1 at n1 = n2 = 3."""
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


def diff(old_path, new_path):
    old, old_cases = read_summary(old_path)
    new, new_cases = read_summary(new_path)
    for key, label in (("agentModel", "agent"), ("judgeModel", "judge")):
        if old[key] != new[key]:
            raise Refuse("%s model differs (%s, %s): the scores are not comparable" % (label, old[key], new[key]))
    fell = 0
    for name in sorted(set(old_cases) | set(new_cases)):
        oc, nc = old_cases.get(name), new_cases.get(name)
        if oc is None or nc is None:
            print("%s: not in %s" % (name, (old if oc is None else new)["version"]))
            # A case that errored or was dropped in the new run must not look like a pass.
            fell += nc is None
            continue
        limit = threshold(oc, nc)
        flagged = False
        raw = nc.get("with")
        if raw is not None and number(raw) is None:
            # A null score has nothing to compare and is skipped; a string or an object is a broken summary, which
            # must not read as a pass.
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
        if flagged:
            fell += 1
            names = fallen_graders(oc, nc)
            if names:
                print("  %s graders fell: %s" % (name, "; ".join(names)))
    print("%s to %s: %d case%s fell by more than the threshold (%g at %d runs) or left the summary"
          % (old["version"], new["version"], fell, "" if fell == 1 else "s", DROP, DEFAULT_RUNS))
    return 1 if fell else 0


def main(argv):
    if argv[:1] == ["--diff"]:
        if len(argv) != 3:
            raise Refuse("usage: eval-summary.py --diff OLD.json NEW.json")
        return diff(argv[1], argv[2])
    out_dir = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "eval-history")
    usage = "usage: eval-summary.py [--force] [--out-dir DIR] aggregate-result.json... | --diff OLD.json NEW.json"
    force, paths, k = False, [], 0
    # The flags may stand anywhere among the result files.
    while k < len(argv):
        a = argv[k]
        if a == "--force":
            force = True
        elif a == "--out-dir":
            if k + 1 >= len(argv):
                raise Refuse(usage)
            out_dir, k = argv[k + 1], k + 1
        elif a.startswith("--"):
            raise Refuse(usage)
        else:
            paths.append(a)
        k += 1
    if not paths:
        raise Refuse(usage)
    return summarize(paths, out_dir, force)


if __name__ == "__main__":
    try:
        code = main(sys.argv[1:])
    except Refuse as e:
        sys.stderr.write("eval-summary: %s\n" % e)
        code = 2
    sys.exit(code)
