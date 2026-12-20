#!/bin/sh
# Success kinds of plugin/skills/session-retro/harvest.py: accepted and clean-finish. Run from the repository root.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
failed=0
d=$(date -u +%F)
H=${HARVEST:-plugin/skills/session-retro/harvest.py}
expect() {
  if [ "$3" = "$2" ]; then echo "ok   harvest success: $1"; else printf 'FAIL harvest success: %s: expected\n%s\ngot\n%s\n' "$1" "$2" "$3" >&2; failed=1; fi
}
u() { printf '{"type":"user","uuid":"%s","timestamp":"%sT10:00:00.000Z","cwd":"/work/demo","message":{"content":%s}}\n' "$1" "$d" "$2"; }
a() { printf '{"type":"assistant","uuid":"%s","timestamp":"%sT10:00:01.000Z","cwd":"/work/demo","message":{"content":%s}}\n' "$1" "$d" "$2"; }
commit='[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"git commit -m fix -- src/a.ts"}}]'
ok='[{"type":"tool_result","tool_use_id":"t1","content":"[main abc1234] fix"}]'

mkdir -p "$T/p/demo"
{ u s1-1 '"Fix the retry in checkout"'
  a s1-2 "$commit"; u s1-3 "$ok"
  a s1-4 '[{"type":"text","text":"Retry fixed with backoff; tests green at abc1234.\nDetails follow."}]'
  u s1-5 '"dzięki, działa"'
} > "$T/p/demo/s1.jsonl"
# A session with a commit and a rejection: no clean-finish.
{ u s2-1 '"Bump the lockfile"'
  a s2-2 '[{"type":"tool_use","id":"t9","name":"Bash","input":{"command":"npm install"}}]'
  printf '{"type":"user","uuid":"s2-3","timestamp":"%sT10:00:02.000Z","cwd":"/work/demo","toolUseResult":"User rejected tool use","message":{"content":[{"type":"tool_result","tool_use_id":"t9","is_error":true,"content":"the user said: use pnpm"}]}}\n' "$d"
  a s2-4 "$commit"; u s2-5 "$ok"
  a s2-6 '[{"type":"text","text":"Committed."}]'
  u s2-7 '"Now also update the README and the changelog for the release please"'
} > "$T/p/demo/s2.jsonl"
# A subagent transcript: its user turns are briefs, so no success kinds.
mkdir -p "$T/p/demo/s3/subagents"
{ u s3-1 '"Brief: fix the lint"'; a s3-2 "$commit"; u s3-3 "$ok"
  a s3-4 '[{"type":"text","text":"Done."}]'; u s3-5 '"ok"'
} > "$T/p/demo/s3/subagents/agent-x.jsonl"
# Undiacritic approvals count; a correction, an "ok" after a tool call, a dry run, an echo and --help do not.
{ u s4-1 '"Refactor the parser"'
  a s4-2 '[{"type":"text","text":"Parser split into two modules."}]'; u s4-3 '"dzieki, swietnie!"'
  a s4-4 '[{"type":"text","text":"Renamed the helper."}]'; u s4-5 '"ok, ale cofnij to"'
  a s4-6 '[{"type":"text","text":"Moving the tests."}]'
  a s4-7 '[{"type":"tool_use","id":"t4","name":"Bash","input":{"command":"git commit --dry-run; echo git commit; gh pr merge --help"}}]'
  u s4-8 '[{"type":"tool_result","tool_use_id":"t4","content":"done"}]'; u s4-9 '"ok"'
} > "$T/p/demo/s4.jsonl"
# A compaction summary is not the opener; global git options before commit still count as a finish.
{ printf '{"type":"user","uuid":"s5-0","isCompactSummary":true,"timestamp":"%sT10:00:00.000Z","cwd":"/work/demo","message":{"content":"This session is being continued from a previous conversation."}}\n' "$d"
  u s5-1 '"Ship the release notes"'
  a s5-2 '[{"type":"tool_use","id":"t5","name":"Bash","input":{"command":"cd /work/demo && git -c user.name=x commit -m \"notes; done\""}}]'
  u s5-3 '[{"type":"tool_result","tool_use_id":"t5","content":"[main abc1234] notes"}]'
} > "$T/p/demo/s5.jsonl"
# A failed commit is not a finish; a retraction after a good commit takes the clean-finish away.
{ u s6-1 '"Commit the hotfix"'; a s6-2 "$commit"
  u s6-3 '[{"type":"tool_result","tool_use_id":"t1","is_error":true,"content":"nothing to commit"}]'
} > "$T/p/demo/s6.jsonl"
{ u s7-1 '"Merge the docs fix"'; a s7-2 "$commit"; u s7-3 "$ok"
  a s7-4 '[{"type":"text","text":"You are right, I misread the diff; the fix is incomplete."}]'
} > "$T/p/demo/s7.jsonl"

out=$(python3 -I "$H" --since 14d --root "$T/p" --cwd /work/demo | grep -v '^#')
expect "accepted: only the turns the user approved" \
  "$(printf 'accepted\t%s\t1\tdemo\t-\tParser split into two modules.\naccepted\t%s\t1\tdemo\t-\tRetry fixed with backoff; tests green at abc1234.' "$d" "$d")" \
  "$(printf '%s\n' "$out" | grep '^accepted')"
expect "clean-finish: only the sessions with a real finish and without trouble" \
  "$(printf 'clean-finish\t%s\t1\tdemo\t-\tFix the retry in checkout\nclean-finish\t%s\t1\tdemo\t-\tShip the release notes' "$d" "$d")" \
  "$(printf '%s\n' "$out" | grep '^clean-finish')"
expect "failure kinds still reported" 1 "$(printf '%s\n' "$out" | grep -c '^rejection')"
expect "the retraction is reported" 1 "$(printf '%s\n' "$out" | grep -c '^retraction')"

# One case per tokenizer branch and per guard: the line, then whether it is a finish (F) or an approval (A).
wrong=$(python3 -I - "$H" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("harvest", sys.argv[1])
h = importlib.util.module_from_spec(spec)
spec.loader.exec_module(h)
F = [
    ("git commit -m fix", True), ("gh pr merge 12 --merge", True), ("git -C /w/demo commit -m x", True),
    ("git --git-dir=/w/.git commit -m x", True), ("git -c user.name=x commit -m x", True),
    ("A=1 git commit -m x", True), ("sudo git commit -m x", True), ("env X=1 git commit -m x", True),
    ("gh -R o/r pr merge 3", True), ("git add a && git commit -m x && git push", True),
    ('cd /w && git commit -m "a; b | c"', True), ("git commit -m x 2>&1", True), ("(git commit -m x)", True),
    ("git commit -m x;", True), ("git commit -m \"$(cat <<'EOF'\nfix\n-h\nEOF\n)\"", True),
    ("git commit -m x -- -h", True), ("git commit \\\n  -m x", True),
    ("git commit --dry-run", False), ("git commit --help", False), ("gh pr merge --help", False),
    ("gh pr merge 3 --auto", False), ("echo git commit", False), ("git commit-tree abc", False),
    ('git log --grep "git commit"', False), ("git commit -m x \\\n  --dry-run", False),
    ("git commit -m x || true", False), ("git commit -m x; git log", False), ("git commit -m x\ngit status", False),
    ("git commit -m x | tee log", False), ("git commit -m x &", False), ("git commit -m x && sleep 1 &", False),
    ("git commit -m x && git push;", True),
    ("sudo -u bob git commit -m x", True), ("env -u FOO git commit -m x", True), ("time -f %e git commit -m x", True),
    ("sudo -u bob git commit --dry-run", False),
    ("if x; then git commit -m x; fi", True), ("if x\nthen\n  git commit -m x\nfi", True),
    ("if x; then git add a && git commit -m x; fi && git push", True), ("{ git commit -m x; }", True),
    ("{ git commit -m x; } && git push", True), ("if x; then { git commit -m x; }; fi", True),
    ("git commit -m -h", True), ("git commit -F -h", True), ("gh pr merge 3 --subject -h", True),
    ("git commit -m x -h", False),
    ("f() {\n  git commit -m x\n}", False), ("function f { git commit -m x; }", False),
    ("if x\nthen true\nelse\n  git commit -m x\nfi", False), ("if git commit -m x; then true; fi", False),
    ("if x; then true; elif git commit -m x; then true; fi", False),
    ("{ git commit -m x; git log; }", False), ("{ git commit -m x; } || true", False),
    ("if x; then git commit -m x; fi; echo y", False), ("for f in a; do git commit -m x; done", False),
    ("while x; do git commit -m x; done", False), ("if x; then git commit -m x; git log; fi", False),
    ("f()\n{\n  git commit -m x\n}", False), ("function f\n{\n  git commit -m x\n}", False),
    ("f() { true; }\ngit commit -m x", True), ("f()\n{\n  true\n}\ngit commit -m x", True),
    ("echo {\ngit commit -m x", True),
    ("if x; then git commit -m x; fi 2>&1", True), ("{ git commit -m x; } > log", True),
    ("if x; then git commit -m x; fi > log; git log", False),
    ("while x; do if a; then b; elif c; then d; fi; done; git commit -m x", True),
    ("sudo -R /x git commit -m x", True), ("git commit -am -h", True), ("git commit -mfix -h", False),
    ("gh pr merge 3 -t -h", True), ("( git commit -m x )", True), ("( git commit -m x ) || true", False),
    ("f() ( git commit -m x )", False), ("git commit -ah", False), ("git commit -mh", True),
    ("git commit -m x && { git log; }", True), ("git commit -m x && if a; then b; fi", True),
    ("git commit -m x && { a || b; }", True), ("{ git commit -m x && { a; }; }", True),
    ("if x; then git commit -m x; else true; fi", True), ("if x; then git commit -m x; elif y; then z; fi", True),
    ("{ if x; then git commit -m x; else y; fi; }", True), ("{ git commit -m x; } >& log", True),
    ("git commit -m x && { git log; }; true", False), ("git commit -m x && if a; then b; fi; c", False),
    ("git commit -m x && { git log; } | cat", False), ("git commit -m x && {", False),
    ("if x; then git commit -m x; else true; fi; git log", False),
    ("if x; then git commit -m x; else true; fi || true", False),
    ("if x; then git commit -m x; git log; else y; fi", False),
    ("if x; then git commit -m x; else true; fi > log; true", False),
    ("git commit -m x && while a; do b; done", True), ("git commit -m x && for f in a; do b; done", True),
    ("git commit -m x && { a; } >& log", True), ("git commit -m x && while a; do b; done; c", False),
    ("if x; then git commit -m x; else if a; then b; fi; fi", True),
    ("if x; then git commit -m x; else if a; then b; fi; fi; c", False),
    ("git commit -m x # done; ok", True), ("git commit -m x # a | b", True), ("git commit -m \"a #b; c\"", True),
    ("git commit -m x #c\ngit log", False), ("git commit -m x # c || true", True), ("echo a#b; git commit -m x", True),
    ("# git commit -m x", False), ("git commit -m x; # git log", True),
    ("{ git commit -m x; fi", True),("( if x; then git commit -m x; fi )", True),
]
A = [("ok", True), ("OK!", True), ("dzieki, swietnie", True), ("dziękuję", True), ("tak, dobrze", True),
     ("ok, ale cofnij to", False), ("thanks, now fix the bug", False), ("tak jak mowilem, usun to", False),
     ("okok", False), ("ok\n\nnow do X", False),
     # German, Spanish, French and Portuguese, accented and ASCII; an approval that opens a correction is none.
     ("danke, passt", True), ("ja, genau", True), ("danke schön", True), ("danke schoen", True), ("sehr gut", True),
     ("funktioniert!", True), ("ja, aber nicht so", False),
     ("sí, gracias", True), ("si, gracias", True), ("vale, perfecto", True), ("de acuerdo", True), ("muy bien", True),
     ("sí, pero cambia esto", False),
     ("oui, merci", True), ("d'accord", True), ("très bien", True), ("tres bien", True), ("ça marche", True),
     ("ca marche", True), ("génial", True), ("oui mais non", False),
     ("sim, obrigado", True), ("ótimo", True), ("otimo", True), ("tudo bem", True), ("perfeito, valeu", True),
     ("funcionou", True), ("sim, mas refaz", False),
     ("vielen dank", True), ("muchas gracias", True), ("merci beaucoup", True), ("muito obrigado", True),
     ("muito obrigada!", True)]
for line, want in F:
    if h.finishes(line) != want:
        print("F", repr(line), "expected", want)
for line, want in A:
    if bool(h.AFFIRM.fullmatch(line)) != want:
        print("A", repr(line), "expected", want)
print("DONE")
PY
)
# The script ends with DONE, so a crash (a renamed `finishes`) fails here instead of reading as no wrong case.
expect "finishes and approvals: every table case" "DONE" "$wrong"
exit $failed
