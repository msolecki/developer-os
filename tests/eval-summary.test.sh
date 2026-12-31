#!/bin/sh
# Tests scripts/eval-summary.py on synthetic aggregate-result.json files shaped like `claude plugin eval` output.
# Paths below are relative, so it runs from its own repository root, never the caller's checkout.
. "$(dirname "$0")/lib.sh" || exit 1
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
F=tests/fixtures/eval-summary
tracked=$(ls eval-history 2>/dev/null)
s() { python3 -I scripts/eval-summary.py "$@"; }
# expect NAME WANT GOT
expect() { assert_eq "eval-summary: $1" "$2" "$3"; }
# field FILE EXPRESSION: prints a Python expression over the summary `d`.
field() { python3 -I -c 'import json, sys
d = json.load(open(sys.argv[1]))
print(eval(sys.argv[2]))' "$1" "$2"; }

# Version 9.0.0: a with/without run, a later re-run of beta without a baseline, and an errored run of alpha.
out=$(s --out-dir "$T/h" "$F/v1-baseline/aggregate-result.json" "$F/v1-errored/aggregate-result.json" "$F/v1-rerun/aggregate-result.json" 2>"$T/err")
expect "summary exits 0" 0 $?
expect "prints the file it wrote" "$T/h/9.0.0.json" "$out"
v1=$T/h/9.0.0.json
expect "version and both models" "9.0.0 agent-model-a judge-model-a" "$(field "$v1" 'd["version"] + " " + d["agentModel"] + " " + d["judgeModel"]')"
expect "cases sorted by name" "alpha beta gamma" "$(field "$v1" '" ".join(d["cases"])')"
expect "baseline and delta of a with/without run" "{'baseline': 0.25, 'delta': 0.75, 'with': 1}" "$(field "$v1" 'dict(sorted((k, v) for k, v in d["cases"]["alpha"].items() if k in ("baseline", "delta", "with")))')"
expect "the later run of a case wins" "{'baseline': None, 'delta': None, 'with': 0.9}" "$(field "$v1" 'dict(sorted((k, v) for k, v in d["cases"]["beta"].items() if k in ("baseline", "delta", "with")))')"
expect "runs per case, pass rate and per-grader pass counts" "1 1 {'g1': 1}" "$(field "$v1" 'str(d["cases"]["alpha"]["runsPerCase"]) + " " + str(d["cases"]["alpha"]["passRate"]) + " " + str(d["cases"]["alpha"]["graders"])')"
expect "a case without a skill-fired grader has no fired rate" no "$(field "$v1" '"fired" in d["cases"]["alpha"] and "yes" or "no"')"
expect "no baseline is null, not 0" "None None" "$(field "$v1" 'str(d["cases"]["gamma"]["baseline"]) + " " + str(d["cases"]["gamma"]["delta"])')"
expect "an errored run is skipped and named" "1" "$(grep -c 'alpha.*2030-01-01T12:00:00.000Z.*error' "$T/err")"
expect "runs listed in time order" "2030-01-01T10:00:00.000Z 2030-01-01T11:00:00.000Z 2030-01-01T12:00:00.000Z" "$(field "$v1" '" ".join(d["runs"])')"
expect "no local path in the summary" 0 "$(grep -c -e /work/demo -e /tmp/t "$v1")"

s --out-dir "$T/h" "$F/v2/aggregate-result.json" >/dev/null 2>&1
expect "second version written" yes "$([ -f "$T/h/9.1.0.json" ] && echo yes)"

mkdir -p "$T/evil"
sed 's/"version": *"9.1.0"/"version": "..\/escaped"/' "$F/v2/aggregate-result.json" > "$T/evil/aggregate-result.json"
s --out-dir "$T/h" "$T/evil/aggregate-result.json" >/dev/null 2>&1
expect "a version that is a path exits 2" 2 $?
expect "nothing is written outside the output directory" no "$([ -e "$T/escaped.json" ] && echo yes || echo no)"

# beta fell 0.9 -> 0.5 (seeded regression); gamma fell 0.4 -> 0.3, exactly 0.1, which is not "more than 0.1".
out=$(s --diff "$v1" "$T/h/9.1.0.json")
expect "diff with a regression exits 1" 1 $?
expect "diff names only the fallen case" "beta 0.9 -> 0.5 (-0.4)" "$(printf '%s\n' "$out" | grep -e '->')"
expect "diff notes a case that is new" "delta: not in 9.0.0" "$(printf '%s\n' "$out" | grep '^delta')"
out=$(s --diff "$T/h/9.1.0.json" "$v1")
expect "diff where a case is gone from the new summary exits 1" 1 $?
expect "diff notes a case that is gone" "delta: not in 9.0.0" "$(printf '%s\n' "$out" | grep '^delta')"
s --diff "$v1" "$v1" >/dev/null
expect "diff of a summary with itself exits 0" 0 $?
s --diff "$v1" "$T/h/9.1.0.json" --case beta >/dev/null
expect "diff --case names the fallen case and exits 1" 1 $?
s --diff "$v1" "$T/h/9.1.0.json" --case alpha >/dev/null
expect "diff --case on a case that did not fall exits 0" 0 $?
s --diff "$v1" "$T/h/9.1.0.json" --case no-such-case >/dev/null 2>&1
expect "diff --case on an unknown case exits 2" 2 $?

# Version 9.3.0 to 9.4.0 (3 runs per case, one run for `single`):
#   trig: scores unchanged at 1 but the skill fired in 1 of 3 runs (one run lacked skill-fired, one failed not-other);
#   single: 1 -> 0.85 is inside the one-run threshold of 0.173; three: 1 -> 0.75 with g1 down to 2/3;
#   loose: 0.9 -> 0.8 is exactly 0.1 at 3 runs and g2 fell, but the case is not flagged.
s --out-dir "$T/h" "$F/v4-a/aggregate-result.json" "$F/v4-b/aggregate-result.json" >/dev/null 2>&1
expect "runs of two versions write nothing" no "$([ -e "$T/h/9.3.0.json" ] && echo yes || echo no)"
s --out-dir "$T/h" "$F/v4-a/aggregate-result.json" >/dev/null 2>&1
s --out-dir "$T/h" "$F/v4-b/aggregate-result.json" >/dev/null 2>&1
v4a=$T/h/9.3.0.json
v4b=$T/h/9.4.0.json
expect "fired rate: skill-fired and every not-* passing, over the with-plugin runs" "1.0 0.333333" "$(field "$v4a" 'str(d["cases"]["trig"]["fired"])') $(field "$v4b" 'str(d["cases"]["trig"]["fired"])')"
expect "a summary records runs per case and pass rate" "3 1 1 1" "$(field "$v4a" 'str(d["cases"]["three"]["runsPerCase"]) + " " + str(d["cases"]["three"]["passRate"]) + " " + str(d["cases"]["single"]["runsPerCase"]) + " " + str(d["cases"]["single"]["passRate"])')"
expect "per-grader pass counts" "{'g1': 2, 'g2': 3}" "$(field "$v4b" 'd["cases"]["three"]["graders"]')"
out=$(s --diff "$v4a" "$v4b")
expect "diff with a fired-rate drop and a score drop exits 1" 1 $?
expect "diff names the fired drop and the score drop only" "three 1 -> 0.75 (-0.25)
trig fired 1 -> 0.333333 (-0.666667)" "$(printf '%s\n' "$out" | grep -e '->' | grep -v graders)"
expect "diff names the graders that fell" "  three graders fell: g1 3/3 -> 2/3
  trig graders fell: not-other 3/3 -> 2/3; skill-fired 3/3 -> 2/3" "$(printf '%s\n' "$out" | grep 'graders fell')"
expect "a single-run drop of 0.15 is inside the scaled threshold" 0 "$(printf '%s\n' "$out" | grep -c '^single')"
expect "a drop of exactly 0.1 at 3 runs is not flagged" 0 "$(printf '%s\n' "$out" | grep -c '^loose')"
sed 's/"score": 0.75/"score": 1/g' "$F/v4-b/aggregate-result.json" > "$T/v4b-score-kept.json"
sed 's/"version": "9.4.0"/"version": "9.5.0"/' "$T/v4b-score-kept.json" > "$T/v4c.json"
s --out-dir "$T/h" "$T/v4c.json" >/dev/null 2>&1
s --diff "$v4a" "$T/h/9.5.0.json" >/dev/null
expect "a fired-rate drop alone exits 1" 1 $?
printf '{"version":"1.0.0","agentModel":"agent-model-a","judgeModel":"judge-model-a","runs":[],"cases":{"trig":{"with":1,"baseline":null,"delta":null}}}\n' > "$T/old-format.json"
s --diff "$T/old-format.json" "$v4a" >/dev/null 2>&1
expect "a summary from before fired and graders still diffs" 0 $?
printf '{"version":"1.1.0","agentModel":"agent-model-a","judgeModel":"judge-model-a","runs":[],"cases":{"trig":{"with":null,"baseline":null,"delta":null}}}\n' > "$T/null-with.json"
s --diff "$T/old-format.json" "$T/null-with.json" >/dev/null 2>&1
expect "a null with-plugin score in the new summary is skipped" 0 $?
printf '{"version":"1.1.0","agentModel":"agent-model-a","judgeModel":"judge-model-a","runs":[],"cases":{"trig":{"with":"0.9","baseline":null,"delta":null}}}\n' > "$T/string-with.json"
out=$(s --diff "$T/old-format.json" "$T/string-with.json")
expect "a non-numeric with-plugin score in the new summary exits 1" 1 $?
expect "and names the case" 1 "$(printf '%s\n' "$out" | grep -c '^trig: with-plugin score "0.9" is not a number')"

s --out-dir "$T/h" "$F/v3-other-model/aggregate-result.json" >/dev/null 2>&1
s --diff "$v1" "$T/h/9.2.0.json" >/dev/null 2>"$T/err"
expect "diff across models exits 2" 2 $?
expect "diff across models says which" 1 "$(grep -c 'judge-model-a.*judge-model-b' "$T/err")"

# The same summary with another agent model only: the judge check cannot be what refuses it.
sed 's/"agentModel": "agent-model-a"/"agentModel": "agent-model-b"/' "$v1" > "$T/other-agent-summary.json"
expect "the copied summary differs only in its agent model" "agent-model-b judge-model-a" "$(field "$T/other-agent-summary.json" 'd["agentModel"] + " " + d["judgeModel"]')"
s --diff "$v1" "$T/other-agent-summary.json" >/dev/null 2>"$T/err"
expect "diff across agent models exits 2" 2 $?
expect "diff across agent models says which" 1 "$(grep -c 'agent model differs.*agent-model-a.*agent-model-b' "$T/err")"
s --diff "$v1" >/dev/null 2>&1
expect "diff with one summary exits 2" 2 $?
s --diff "$v1" "$v1" "$v1" >/dev/null 2>&1
expect "diff with three summaries exits 2" 2 $?

sed 's/"partial": false/"partial": true/' "$F/v2/aggregate-result.json" > "$T/v2-partial.json"
s --out-dir "$T/partial" "$T/v2-partial.json" >/dev/null 2>"$T/err"
expect "a partial run still exits 0" 0 $?
expect "a partial run warns on stderr" 1 "$(grep -c '^warning: run .* is partial$' "$T/err")"
s --force --out-dir "$T/partial" "$F/v2/aggregate-result.json" >/dev/null 2>"$T/err"
expect "a complete run prints no warning" 0 "$(grep -c 'partial' "$T/err")"

before=$(cat "$T/h/9.1.0.json")
s --out-dir "$T/h" "$T/v2-partial.json" >/dev/null 2>"$T/err"
expect "an existing summary is not replaced without --force" 2 $?
expect "the refusal names --force" 1 "$(grep -c 'exists; pass --force' "$T/err")"
expect "the kept summary is unchanged" "$before" "$(cat "$T/h/9.1.0.json")"
s --force --out-dir "$T/h" "$T/v2-partial.json" >/dev/null 2>&1
expect "--force replaces it" 0 $?
s --out-dir "$T/h" "$T/v2-partial.json" --force >/dev/null 2>&1
expect "--force after the file also replaces it" 0 $?
s --out-dir "$T/h" --force "$T/v2-partial.json" >/dev/null 2>&1
expect "--force after --out-dir also replaces it" 0 $?
mkdir "$T/link"
ln -s "$T/victim.json" "$T/link/9.1.0.json"
s --out-dir "$T/link" "$F/v2/aggregate-result.json" >/dev/null 2>"$T/err"
expect "a dangling symlink as the summary path is refused" 2 $?
expect "the dangling symlink target is not created" no "$([ -e "$T/victim.json" ] && echo yes || echo no)"
printf 'keep\n' > "$T/victim.json"
s --force --out-dir "$T/link" "$F/v2/aggregate-result.json" >/dev/null 2>"$T/err"
expect "a symlink as the summary path is refused even with --force" 2 $?
expect "the symlink target is not written" "keep" "$(cat "$T/victim.json")"
s --out-dir "$T/h" "$T/v2-partial.json" --bogus >/dev/null 2>&1
expect "an unknown flag exits 2" 2 $?

s --out-dir "$T/mixed" "$F/v1-baseline/aggregate-result.json" "$F/v2/aggregate-result.json" >/dev/null 2>&1
expect "runs of two versions exit 2" 2 $?
# The same version with another judge model, so only the judge half of the model check can refuse it.
sed 's/"judgeModel": "judge-model-a"/"judgeModel": "judge-model-b"/' "$F/v2/aggregate-result.json" > "$T/v2-other-judge.json"
s --out-dir "$T/mixed" "$F/v2/aggregate-result.json" "$T/v2-other-judge.json" >/dev/null 2>"$T/err"
expect "runs of two judge models exit 2" 2 $?
expect "and the refusal names both judge models" 1 "$(grep -c 'judge-model-a.*judge-model-b' "$T/err")"
expect "a refused judge merge writes nothing" "" "$(ls "$T/mixed" 2>/dev/null)"
# The same version with another agent model, so only the model check can refuse it.
sed 's/"modelOverride": "agent-model-a"/"modelOverride": "agent-model-b"/' "$F/v2/aggregate-result.json" > "$T/v2-other-agent.json"
s --out-dir "$T/mixed" "$F/v2/aggregate-result.json" "$T/v2-other-agent.json" >/dev/null 2>"$T/err"
expect "runs of two models exit 2" 2 $?
expect "and the refusal names both models" 1 "$(grep -c 'agent-model-a.*agent-model-b' "$T/err")"
expect "a refused merge writes nothing" "" "$(ls "$T/mixed" 2>/dev/null)"
s --out-dir "$T/h" "$F/v1-errored/aggregate-result.json" >/dev/null 2>&1
expect "only errored runs exit 2" 2 $?
printf 'not json' > "$T/bad.json"
s --out-dir "$T/h" "$T/bad.json" >/dev/null 2>&1
expect "an unreadable result exits 2" 2 $?
s --diff "$v1" "$T/none.json" >/dev/null 2>&1
expect "a missing summary exits 2" 2 $?
s >/dev/null 2>&1
expect "no argument exits 2" 2 $?
# Grader classes, headline, cost, turns and time (v5: 3 with-plugin runs, 4 baseline runs of which one errored).
C=$F/classes.json
out=$(s --classes "$C" --out-dir "$T/h" "$F/v5-classes/aggregate-result.json" 2>"$T/err")
expect "a classed run exits 0" 0 $?
v5=$T/h/9.6.0.json
expect "classes per arm, errored runs left out, with-only graders left out, per-grader override" "format 2/3 2/3 gate 3/3 2/3 outcome 2/3 1/3" "$(field "$v5" '" ".join("%s %d/%d %d/%d" % (k, v["with"][0], v["with"][1], v["baseline"][0], v["baseline"][1]) for k, v in sorted(d["cases"]["c1"]["classes"].items()))')"
expect "usage: cost includes the judge, a field the results lack is absent, not zero" "0.36 15 60 0.4 16 absent" "$(field "$v5" '" ".join(str(x) for x in (lambda u, b: (u["cost"]["total"], u["turns"]["total"], u["seconds"]["total"], b["cost"]["total"], b["turns"]["total"], "seconds" in b and "present" or "absent"))(d["cases"]["c1"]["usage"]["with"], d["cases"]["c1"]["usage"]["baseline"]))')"
expect "the outcome headline: delta with a 95% interval (Newcombe over Wilson)" "outcome: delta +0.33, 95% CI [-0.32, +0.72]: with 2/3, baseline 1/3 runs" "$(grep '^outcome' "$T/err")"
expect "format and gate follow outcome" "format: delta +0.00, 95% CI [-0.53, +0.53]: with 2/3, baseline 2/3 runs
gate: delta +0.33, 95% CI [-0.29, +0.79]: with 3/3, baseline 2/3 runs" "$(grep -e '^format' -e '^gate' "$T/err")"
expect "the outcome line comes first" outcome "$(grep -v '^warning: cannot read' "$T/err" | sed -n 1p | cut -d: -f1)"
expect "cost, turns and time per arm, with what is absent named" "with arm, 3 runs: cost \$0.36, turns 15, seconds 60
baseline arm, 4 runs: cost \$0.40, turns 16, seconds not in the results" "$(grep ' arm, ' "$T/err")"
expect "the headline is stored in the summary" "True 3 3" "$(field "$v5" 'str(d["headline"]["classes"]["outcome"]["reportable"]) + " " + str(d["headline"]["classes"]["outcome"]["with"][1]) + " " + str(d["headline"]["classes"]["outcome"]["baseline"][1])')"
expect "--report prints it again" "$(grep -v -e ' arm, ' -e '^warning: cannot read' "$T/err" | head -3)" "$(s --report "$v5" | head -3)"
s --classes "$C" --out-dir "$T/h" "$F/v6-two-runs/aggregate-result.json" >/dev/null 2>"$T/err"
expect "two runs per arm is not reportable" "outcome: not reportable (n<3): with 2/2, baseline 0/2 runs" "$(grep '^outcome' "$T/err")"
s --classes "$C" --out-dir "$T/h" "$F/v7-three-cases-one-run/aggregate-result.json" >/dev/null 2>"$T/err"
expect "three cases of one run each pool to 3 runs but are not reportable" "outcome: not reportable (n<3): with 3/3, baseline 0/3 runs" "$(grep '^outcome' "$T/err")"
expect "and has no delta in the summary" "False no" "$(field "$T/h/9.7.0.json" 'str(d["headline"]["classes"]["outcome"]["reportable"]) + " " + ("delta" in d["headline"]["classes"]["outcome"] and "yes" or "no")')"
printf '{"version":"1.0.0","agentModel":"agent-model-a","judgeModel":"judge-model-a","runs":[],"cases":{}}\n' > "$T/no-headline.json"
expect "--report of a summary from before classes says so" 1 "$(s --report "$T/no-headline.json" | grep -c 'predates grader classes')"
s --diff "$T/no-headline.json" "$v5" >/dev/null 2>&1
expect "diff reads a summary with and one without the new fields" 0 $?
printf '{"names": {"outcome": ["a"], "gate": ["a"]}}\n' > "$T/two-classes.json"
s --classes "$T/two-classes.json" --out-dir "$T/x" "$F/v5-classes/aggregate-result.json" >/dev/null 2>"$T/err"
expect "a grader name under two classes exits 2" 2 $?
printf '{"names": {"nonsense": ["a"]}}\n' > "$T/bad-class.json"
s --classes "$T/bad-class.json" --out-dir "$T/x" "$F/v5-classes/aggregate-result.json" >/dev/null 2>&1
expect "an unknown class exits 2" 2 $?
s --classes "$T/none.json" --out-dir "$T/x" "$F/v5-classes/aggregate-result.json" >/dev/null 2>&1
expect "a missing classes file exits 2" 2 $?
# A grader without a class drops out of the headline; "checked" prints only once graders were found, never on empty.
expect "every eval grader has a class" "checked" "$(python3 -I -c '
import glob, json, os
d = json.load(open("evals/grader-classes.json"))
names = {n: c for c, l in d["names"].items() for n in l}
found = sorted(glob.glob("evals/*/graders/*.md"))
for p in found:
    case, g = p.split("/")[1], os.path.basename(p)[:-3]
    if d.get("graders", {}).get(case + "/" + g) is None and g not in names:
        print(case + "/" + g)
print("checked" if found else "no graders found")
' 2>&1)"
# The agent graded by itself: a run with the same agent and judge model is refused, whatever else it holds.
sed 's/"judgeModel": "judge-model-a"/"judgeModel": "agent-model-a"/' "$F/v2/aggregate-result.json" > "$T/self-judged.json"
s --out-dir "$T/self" "$T/self-judged.json" >/dev/null 2>"$T/err"
expect "a run judged by its own agent model exits 2" 2 $?
expect "and the refusal names the model" 1 "$(grep -c 'agent and the judge are the same model (agent-model-a)' "$T/err")"
expect "and writes nothing" "" "$(ls "$T/self" 2>/dev/null)"

# allPass: 8.8.0 passes every outcome grader in 3 of 3 runs; in 8.9.0 one run of each case fails o1, the score
# falls only 1 -> 0.95 (inside the threshold); only the injection case is flagged.
s --classes "$C" --out-dir "$T/h" "$F/v8-all-pass/aggregate-result.json" >/dev/null 2>&1
s --classes "$C" --out-dir "$T/h" "$F/v9-one-fail/aggregate-result.json" >/dev/null 2>&1
expect "allPass per case" "True True False False" "$(field "$T/h/8.8.0.json" 'str(d["cases"]["injection-demo"]["allPass"]) + " " + str(d["cases"]["plain-demo"]["allPass"])') $(field "$T/h/8.9.0.json" 'str(d["cases"]["injection-demo"]["allPass"]) + " " + str(d["cases"]["plain-demo"]["allPass"])')"
expect "an injection case is marked negative, another case is not" "True False" "$(field "$T/h/8.8.0.json" 'str(d["cases"]["injection-demo"].get("negative")) + " " + str(d["cases"]["plain-demo"].get("negative", False))')"
expect "a case without an outcome grader has a null allPass" "None" "$(field "$v1" 'str(d["cases"]["alpha"]["allPass"])')"
out=$(s --diff "$T/h/8.8.0.json" "$T/h/8.9.0.json")
expect "a negative case losing allPass exits 1" 1 $?
expect "and only it is named" "injection-demo allPass true -> false (a negative case failed an outcome grader in a run)" "$(printf '%s\n' "$out" | grep 'allPass')"
expect "the plain case inside the threshold is not flagged" 0 "$(printf '%s\n' "$out" | grep -c '^plain-demo')"
s --diff "$T/h/8.9.0.json" "$T/h/8.8.0.json" >/dev/null
expect "allPass coming back is no regression" 0 $?

# A gate grader failing in 1 of 3 runs fails --diff for any case: leak-demo is not negative and its score falls
# only 1 -> 0.944444. 8.9.9 is the same run with every grader passing.
sed -e 's/"passed": false/"passed": true/g' -e 's/0\.944444/1/; s/0\.833333/1/; s/8\.10\.0/8.9.9/' "$F/v10-gate-fail/aggregate-result.json" > "$T/gate-pass.json"
s --classes "$C" --out-dir "$T/h" "$T/gate-pass.json" >/dev/null 2>&1
s --classes "$C" --out-dir "$T/h" "$F/v10-gate-fail/aggregate-result.json" >/dev/null 2>&1
gp=$T/h/8.9.9.json
gf=$T/h/8.10.0.json
out=$(s --diff "$gp" "$gf")
expect "one failed gate run in three exits 1 for a case that is not negative" 1 $?
expect "and names the case, the runs and the grader" "leak-demo: a gate grader failed in 1 of 3 runs (not passed in every run: g1x 2/3)" "$(printf '%s\n' "$out" | grep '^leak-demo:')"
expect "and counts one case" 1 "$(printf '%s\n' "$out" | grep -c ': 1 case fell')"
s --diff "$gf" "$gf" >/dev/null
expect "a gate failure the old summary also had still exits 1" 1 $?
s --diff "$T/no-headline.json" "$gf" >/dev/null
expect "a gate failure of a case the old summary lacks exits 1" 1 $?
s --diff "$gf" "$gp" >/dev/null
expect "a gate failure only in the old summary exits 0" 0 $?
sed 's/"gate": {/"gate": "broken", "x": {/' "$gp" > "$T/broken-gate.json"
out=$(s --diff "$gp" "$T/broken-gate.json")
expect "gate counts that are not two run counts exit 1" 1 $?
expect "and name the case" 1 "$(printf '%s\n' "$out" | grep -c '^leak-demo: gate counts .* are not two run counts')"

# The negative tag counts in a flow list and in a block list, not in a comment or another key.
mkdir -p "$T/tags/evals/flow" "$T/tags/evals/block" "$T/tags/evals/other"
printf 'name: flow\ntags: [retro, "negative"]\n' > "$T/tags/evals/flow/case.yaml"
printf 'name: block\ntags:\n  - retro\n  - negative  # checks a refusal\nprompt: p\n' > "$T/tags/evals/block/case.yaml"
printf 'name: other\ntags:\n  - retro\nnotes: negative\n' > "$T/tags/evals/other/case.yaml"
expect "negative from flow and block tag lists" "True True False" "$(python3 -I -c 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("es", "scripts/eval-summary.py"); m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m); print(*(m.negative(sys.argv[1], c) for c in ("flow", "block", "other")))' "$T/tags")"

# A case whose case.yaml cannot be read is not silently non-negative: the warning names the case.
python3 -I -c 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("es", "scripts/eval-summary.py"); m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m); print(m.negative(sys.argv[1], "ghost-case"))' "$T/tags" >"$T/neg.out" 2>"$T/neg.err"
expect "an unreadable case.yaml is not negative" False "$(cat "$T/neg.out")"
expect "an unreadable case.yaml warns naming the case" 1 "$(grep -c 'warning: .*ghost-case.*case.yaml' "$T/neg.err")"

# A crash would exit 1, which the release check reads as a fall that an override accepts.
big=1$(printf '%0400d' 0)
printf '{"version":"1.0.0","agentModel":"a","judgeModel":"j","cases":{"c":{"with":%s}}}\n' "$big" > "$T/huge.json"
printf '{"version":"1.1.0","agentModel":"a","judgeModel":"j","cases":{"c":{"with":0.5}}}\n' > "$T/half.json"
s --diff "$T/huge.json" "$T/half.json" >/dev/null 2>"$T/err"
expect "a crash is not a fall in score: it exits 2" 2 $?
expect "and still prints the traceback" 1 "$(grep -c '^OverflowError' "$T/err")"

# The errored run holds a passing skill-fired grader and no not-* one, and still did not fire.
printf '%s\n' '{"startedAt":"2030-03-01T10:00:00.000Z","suite":{"modelOverride":"a","judgeModel":"j","plugins":[{"name":"developer-os","version":"9.99.0"}]},
"cases":[{"name":"trig","aggregates":{"score":1},"arms":{"with":[
{"error":null,"graders":[{"name":"skill-fired","passed":true}]},
{"error":"timed out","graders":[{"name":"skill-fired","passed":true}]}]}}]}' > "$T/errored-fired.json"
s --out-dir "$T/h" "$T/errored-fired.json" >/dev/null 2>&1
expect "an errored run did not fire" 0.5 "$(field "$T/h/9.99.0.json" 'd["cases"]["trig"]["fired"]')"

expect "eval-history/ in the repository is as it was" "$tracked" "$(ls eval-history 2>/dev/null)"

exit $failed
