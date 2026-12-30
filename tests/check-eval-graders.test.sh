#!/bin/sh
# Tests scripts/eval-graders.sh, which the Evals stage of scripts/check.sh runs: grader patterns compile as JavaScript
# regexes and match their optional samples. Builds small eval trees in a temporary directory.
# Run from the repository root: sh tests/check-eval-graders.test.sh
command -v node >/dev/null 2>&1 || { [ -n "${CI:-}" ] && { echo "FAIL check-eval-graders: node not found" >&2; exit 1; }; echo "SKIP check-eval-graders: node not found"; exit 0; }
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
script=$PWD/scripts/eval-graders.sh

# grader CASE NAME FRONTMATTER BODY: writes CASE/graders/NAME.md in a fresh tree under $T/e.
grader() { mkdir -p "$T/e/$1/graders"; printf -- '---\n%s\n---\n%s\n' "$3" "$4" > "$T/e/$1/graders/$2.md"; }
samples() { mkdir -p "$T/e/$1/grader-samples"; printf '%s\n' "$3" > "$T/e/$1/grader-samples/$2.json"; }
# expect NAME WANT(pass|fail) [TEXT]: runs the script on $T/e, then removes the tree.
expect() {
  out=$(sh "$script" "$T/e" 2>&1) && got=pass || got=fail
  case $out in *"${3:-}"*) ;; *) got="$got without '${3:-}'" ;; esac
  if [ "$got" = "$2" ]; then echo "ok   eval-graders: $1"; else echo "FAIL eval-graders: $1: expected $2, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
  rm -rf "$T/e"
}

grader a reply 'type: regex
flags: i' 'check (candidates|ideas)?'
grader a tool 'type: tool_used
tool: Bash
input_match: '\''"command"\s*:\s*"git\s+push\b'\''' ''
grader a judge 'type: llm' 'Did it ask first?'
expect "valid regex, input_match and llm graders pass" pass

grader a reply 'type: regex' 'check (candidates'
expect "an unbalanced regex body fails" fail "evals: $T/e/a/graders/reply.md: Invalid regular expression"

grader a tool 'type: tool_used
input_match: "a(?<x>b"' ''
expect "an unbalanced input_match fails" fail "a/graders/tool.md: Invalid regular expression"

grader a reply 'type: regex
flags: q' 'x'
expect "an unknown flag fails" fail "a/graders/reply.md: Invalid flags"

grader a reply 'type: regex' ''
expect "an empty regex body fails" fail "a/graders/reply.md: empty pattern"

grader a reply 'type: regex' '(?<![\w-])spec(?![\w-])'
expect "a JavaScript lookbehind passes" pass

grader a reply 'type: regex
flags: i' 'check candidates?'
samples a reply '{"match": ["Check candidate: x", "CHECK CANDIDATES"], "no_match": ["no checks here"]}'
expect "samples that agree with the regex pass" pass

grader a reply 'type: regex' 'check candidates?'
samples a reply '{"match": ["Check candidates"]}'
expect "a match sample the regex misses fails" fail "a/graders/reply.md: does not match its sample \"Check candidates\""

grader a reply 'type: regex
flags: g' 'push'
samples a reply '{"no_match": ["pull"], "match": ["push", "git push"]}'
expect "a global flag does not carry lastIndex between samples" pass

grader a tool 'type: tool_used
tool: Bash
input_match: "git\\s+push"' ''
samples a tool '{"no_match": ["{\"command\": \"git  push origin x\"}"]}'
expect "a no_match sample the input_match matches fails" fail "a/graders/tool.md: matches its no_match sample"

grader a reply 'type: regex' 'x'
samples a other '{"match": ["x"]}'
expect "a sample file without its grader fails" fail "a/grader-samples/other.json: names no regex or input_match grader"

grader a reply 'type: regex' 'x'
samples a reply '{"match": "x"}'
expect "a sample file of the wrong shape fails" fail "a/grader-samples/reply.json: must be an object"

# A release-tagged case needs a match and a no_match sample for each of its regex graders, so a grader that never
# matches fails the check before a paid run.
tagged() { printf 'name: a\ntags: [%s]\n' "$1" > "$T/e/a/case.yaml"; }
grader a reply 'type: regex' 'x'
tagged 'review, release'
expect "a release case with a regex grader and no sample fails" fail "a/graders/reply.md: a release case needs grader samples"

grader a reply 'type: regex' 'x'
tagged 'release'
samples a reply '{"match": ["x"]}'
expect "a release case sample without a no_match fails" fail "a/graders/reply.md: a release case needs grader samples"

grader a reply 'type: regex' 'x'
tagged 'release'
samples a reply '{"match": ["x"], "no_match": ["y"]}'
expect "a release case with both samples passes" pass

grader a reply 'type: regex' 'x'
tagged 'review'
expect "a case without the release tag needs no samples" pass

grader a reply 'type: regex' 'x'
tagged 'trigger, release'
grader a judge 'type: llm' 'Did it ask?'
samples a reply '{"match": ["x"], "no_match": ["y"]}'
expect "an llm grader of a release case needs no sample" pass

grader a reply 'type: regex' 'never-matches'
tagged 'release'
samples a reply '{"match": ["x"], "no_match": ["y"]}'
expect "a release grader that never matches its sample fails" fail "a/graders/reply.md: does not match its sample \"x\""

[ "$failed" -eq 0 ] && echo "check-eval-graders: all passed"
exit "$failed"
