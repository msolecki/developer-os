#!/bin/sh
# Tests scripts/eval-mutate.py without a paid run: the dry run's diff and command, and its refusals. The script reads
# the tree it lives in, so it runs from a fixture tree of its own and no edit of a real skill can break this test.
# Run: sh tests/eval-mutate.test.sh
here=$(cd "$(dirname "$0")/.." && pwd) || exit 1
. "$(dirname "$0")/lib.sh" || exit 1
t=$(mktemp -d) || exit 1
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/scripts" "$t/plugin/skills/demo" "$t/plugin/skills/demo-long" "$t/plugin/rules" "$t/evals/demo-long-case" \
  "$t/evals/core-x"
cp "$here/scripts/eval-mutate.py" "$t/scripts/"
printf '# demo\n\n## 1. Read\n\nRead it.\n\n## 2. Redact\n\nRedact it.\n\n## 3. Write\n\nWrite it.\n' > "$t/plugin/skills/demo/SKILL.md"
printf '# demo-long\n\n## 1. Step\n\nDo it.\n' > "$t/plugin/skills/demo-long/SKILL.md"
printf '# core\n\n- Show only failures.\n- Ask first.\n' > "$t/plugin/rules/core.md"
printf 'name: demo-long-case\n' > "$t/evals/demo-long-case/case.yaml"
printf 'name: core-x\n' > "$t/evals/core-x/case.yaml"
m() { python3 -I "$t/scripts/eval-mutate.py" "$@"; }
# expect NAME WANT GOT
expect() { assert_eq "eval-mutate: $1" "$2" "$3"; }
before=$(cat "$t/plugin/skills/demo/SKILL.md" "$t/plugin/skills/demo-long/SKILL.md" "$t/plugin/rules/core.md")

# The case's skill is the longest skill folder name the case name starts with.
out=$(m demo-long-case --delete '(?s)^## 1\. Step\n.*')
expect "a dry run exits 0" 0 $?
expect "the diff names the longest matching skill" "--- a/plugin/skills/demo-long/SKILL.md" "$(printf '%s\n' "$out" | sed -n 1p)"
expect "the diff deletes the step heading" 1 "$(printf '%s\n' "$out" | grep -c '^-## 1\. Step$')"
expect "it counts the matches" 1 "$(printf '%s\n' "$out" | grep -c '^# 1 match deleted from plugin/skills/demo-long/SKILL.md$')"
expect "it prints the paid command, run from the scratch copy, without running it" 1 \
  "$(printf '%s\n' "$out" | grep -c '^# cd <scratch> && claude plugin eval \. --eval-dir evals .*--case demo-long-case --ablation none --runs 3 ')"

# Without the grant a case that must not fetch would pass for want of the tool.
expect "a case that allows no web tool is granted none" 0 "$(printf '%s\n' "$out" | grep -c -e WebFetch -e WebSearch)"
mkdir -p "$t/evals/demo-long-web"
printf 'name: demo-long-web\n' > "$t/evals/demo-long-web/case.yaml"
printf -- '---\nallowed_tools: [Read, Agent, WebFetch, WebSearch]\n---\n\nFind it.\n' > "$t/evals/demo-long-web/prompt.md"
web=$(m demo-long-web --delete '(?s)^## 1\. Step\n.*')
expect "the web tools a case allows are granted" 1 \
  "$(printf '%s\n' "$web" | grep -c -e '--allow-tools Write Edit Bash WebFetch WebSearch --case demo-long-web ')"

out=$(m demo-long-case --file plugin/skills/demo/SKILL.md --delete '(?s)^## 2\. Redact\n.*?(?=^## 3\. )')
expect "--file picks a file under plugin/" "--- a/plugin/skills/demo/SKILL.md" "$(printf '%s\n' "$out" | sed -n 1p)"
expect "and keeps the next step" 0 "$(printf '%s\n' "$out" | grep -c '^-## 3\.')"
out=$(m core-x --delete '^- Show only failures\.\n')
expect "a core-* case mutates core.md by default" "--- a/plugin/rules/core.md" "$(printf '%s\n' "$out" | sed -n 1p)"
out=$(m demo-long-case --file core.md --delete '^- Ask first\.\n')
expect "--file core.md picks core.md" "--- a/plugin/rules/core.md" "$(printf '%s\n' "$out" | sed -n 1p)"
expect "the tree is unchanged" "$before" "$(cat "$t/plugin/skills/demo/SKILL.md" "$t/plugin/skills/demo-long/SKILL.md" "$t/plugin/rules/core.md")"

m demo-long-case --delete 'no such sentence anywhere' >/dev/null 2>&1
expect "a pattern that matches nothing exits 2" 2 $?
m demo-long-case --delete 'x*' >/dev/null 2>&1
expect "a pattern that matches only empty text exits 2" 2 $?
m demo-long-case --delete '^' >/dev/null 2>&1
expect "an anchor alone exits 2" 2 $?
m no-such-case --delete 'x' >/dev/null 2>&1
expect "an unknown case exits 2" 2 $?
m demo-long-case --file ../outside.md --delete 'x' >/dev/null 2>&1
expect "a file outside plugin/ exits 2" 2 $?
m demo-long-case --delete '(' >/dev/null 2>&1
expect "an invalid pattern exits 2" 2 $?
m demo-long-case >/dev/null 2>&1
expect "no --delete exits 2" 2 $?
expect "still unchanged after the refusals" "$before" "$(cat "$t/plugin/skills/demo/SKILL.md" "$t/plugin/skills/demo-long/SKILL.md" "$t/plugin/rules/core.md")"

# --run --against compares only the mutated case: a fake `claude` writes a one-case aggregate, the kept summary holds two.
mkdir -p "$t/bin"
cp "$here/scripts/eval-summary.py" "$t/scripts/"
cp "$here/evals/grader-classes.json" "$t/evals/"
git -C "$t" init -q || exit 1
cat > "$t/bin/claude" <<'EOF'
#!/bin/sh
out=
while [ $# -gt 0 ]; do [ "$1" = "--output-dir" ] && out=$2; shift; done
mkdir -p "$out" || exit 1
printf '{"suite":{"plugins":[{"name":"developer-os","version":"1.0.0"}],"modelOverride":"model-a","judgeModel":"model-b"},"cases":[{"name":"demo-long-case","aggregates":{"score":%s,"passRate":%s},"arms":{"with":[{"passed":true,"graders":[{"name":"g","passed":true}]}]}}]}\n' "$FAKE_SCORE" "$FAKE_SCORE" > "$out/aggregate-result.json"
EOF
chmod +x "$t/bin/claude"
printf '{"version":"1.0.0","agentModel":"model-a","judgeModel":"model-b","cases":{"demo-long-case":{"with":1,"runsPerCase":1},"other-case":{"with":1,"runsPerCase":1}}}\n' > "$t/kept.json"
run() { FAKE_SCORE=$1 PATH="$t/bin:$PATH" m demo-long-case --delete '(?s)^## 1\. Step\n.*' --run --against "$t/kept.json"; }
run 1 >"$t/run.out" 2>&1
expect "--against with an unchanged score exits 0" 0 $?
expect "and names no case as gone" 0 "$(grep -c '^other-case: not in ' "$t/run.out")"
run 0.2 >"$t/run.out" 2>&1
expect "--against with a fallen score exits 1" 1 $?

[ "$failed" -eq 0 ] && echo "eval-mutate: all passed"
exit "$failed"
