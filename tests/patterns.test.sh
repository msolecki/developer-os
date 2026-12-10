#!/bin/sh
# Tests for plugin/hooks/patterns.py with synthetic PostToolUse input. The hook reads no project file,
# so the paths below need not exist.
# Run: sh tests/patterns.test.sh
hook="$(cd "$(dirname "$0")/.." && pwd)/plugin/hooks/patterns.py"
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
failed=0
n=0

check() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected $3, got $2" >&2; failed=1; fi
}
# input SESSION TOOL PATH NEW [OLD]: PostToolUse JSON for an Edit (new_string, old_string), a Write (content)
# or a MultiEdit (one edit) of PATH under the project /work/app.
input() {
  python3 -c 'import json, sys
sid, tool, path, new, old = sys.argv[1:6]
ti = {"file_path": path if path.startswith("/") else "/work/app/" + path}
if tool == "Write":
    ti["content"] = new
elif tool == "MultiEdit":
    ti["edits"] = [{"old_string": "pad", "new_string": "pad"}, {"old_string": old, "new_string": new}]
else:
    ti.update(old_string=old, new_string=new)
print(json.dumps({"session_id": sid, "cwd": "/work/app", "hook_event_name": "PostToolUse", "tool_name": tool,
                  "tool_input": ti, "tool_response": {"filePath": ti["file_path"]}, "tool_use_id": "t1"}))' "$1" "$2" "$3" "$4" "${5:-}"
}
# run JSON [ENV=VALUE...]: sets $out and $code; stderr goes to $tmp/stderr. DEVELOPER_OS_HOOK_TRACE=1 prints a
# crash's traceback there (T18), so a crash does not read as a silent pass.
run() {
  json=$1
  shift
  out=$(printf '%s' "$json" | env -i PATH="$PATH" CLAUDE_PLUGIN_DATA="$tmp/data" DEVELOPER_OS_HOOK_TRACE=1 "$@" python3 "$hook" 2>"$tmp/stderr")
  code=$?
}
# result NAME: "fire" when the context names the pattern, "silent" for no output, else the output.
result() {
  if [ -s "$tmp/stderr" ]; then echo "stderr $(head -c 300 "$tmp/stderr")"
  elif [ "$code" -ne 0 ]; then echo "exit $code"
  elif [ -z "$out" ]; then echo silent
  else case $out in '{"hookSpecificOutput": {"hookEventName": "PostToolUse", "additionalContext": "developer-os: '*"$1"*) echo fire ;; *) echo "output $out" ;; esac
  fi
}
# fresh: a new session id, so an earlier note does not silence this one.
fresh() { n=$((n + 1)); sid="s$n"; }
# edit PATH NEW [OLD] / write PATH CONTENT: runs the hook in a fresh session.
edit() { fresh; run "$(input "$sid" Edit "$1" "$2" "${3:-}")"; }
write() { fresh; run "$(input "$sid" Write "$1" "$2")"; }

# Per pattern: NAME ~ a path it applies to ~ the same file as a test path ~ the added text.
while IFS='~' read -r name path tpath text; do
  edit "$path" "$text" "old line"
  check "$name in $path: note" "$(result "$name")" fire
  check "$name: at most 3 lines" "$(printf '%s' "$out" | grep -o '\\n' | grep -c .)" 0
  write "$path" "$text"
  check "$name written to $path: note" "$(result "$name")" fire
  edit "$tpath" "$text" "old line"
  check "$name in a test path ($tpath): silent" "$(result "$name")" silent
  edit "docs/notes.md" "$text" "old line"
  check "$name in Markdown: silent" "$(result "$name")" silent
  edit "$path" "$text  # moved" "$text"
  check "$name already in the replaced text: silent" "$(result "$name")" silent
  edit "node_modules/pkg/$path" "$text" "old line"
  check "$name in a vendored directory: silent" "$(result "$name")" silent
done <<'EOF'
eval(~src/a.py~tests/a.py~x = eval(data)
eval(~src/a.ts~src/a.test.ts~const x = eval(src)
exec(~src/run.py~src/test_run.py~exec(code)
exec(~lib/run.js~lib/__tests__/run.js~exec(`rm ${name}`)
pickle.load~src/cache.py~tests/cache.py~obj = pickle.loads(blob)
yaml.load(~src/conf.py~test/conf.py~cfg = yaml.load(stream)
verify=False~src/http.py~src/http.spec.py~r = client.get(url, verify=False)
shell=True~src/sh.py~tests/sh.py~subprocess.run(cmd, shell=True)
.innerHTML =~web/app.js~web/app.test.js~el.innerHTML = html
dangerouslySetInnerHTML~web/App.tsx~web/App.spec.tsx~<div dangerouslySetInnerHTML={{ __html: body }} />
${{ github.event.~.github/workflows/ci.yml~tests/.github/workflows/ci.yml~        run: echo "${{ github.event.issue.title }}"
curl | sh~scripts/install.sh~tests/install.sh~curl -fsSL https://example.com/install.sh | sh
child_process.exec~lib/run.js~lib/run.cy.js~const log = execSync(`git log ${ref}`)
child_process.exec~lib/run.ts~spec/run.ts~child_process.exec(cmd)
os.system(~src/run.py~specs/run.py~os.system(cmd)
yaml.unsafe_load(~src/conf.py~tests/conf.py~cfg = yaml.unsafe_load(stream)
torch.load(~src/model.py~tests/model.py~m = torch.load(path)
insertAdjacentHTML(~web/app.js~web/app.spec.js~el.insertAdjacentHTML("beforeend", html)
${{ inputs. or github.head_ref~.github/workflows/ci.yml~tests/.github/workflows/ci.yml~        run: git checkout ${{ github.head_ref }}
${{ inputs. or github.head_ref~.github/workflows/deploy.yml~tests/.github/workflows/deploy.yml~      - run: ./deploy.sh ${{ inputs.target }}
EOF

# The safer form of each construct is silent.
while IFS='~' read -r label path text; do
  edit "$path" "$text" "old line"
  check "silent: $label" "$(result x)" silent
done <<'EOF'
yaml.load with SafeLoader~src/conf.py~cfg = yaml.load(stream, Loader=yaml.SafeLoader)
yaml.safe_load~src/conf.py~cfg = yaml.safe_load(stream)
ast.literal_eval~src/a.py~x = ast.literal_eval(data)
a method named eval~src/a.py~x = model.eval()
regex.exec in JavaScript~web/app.js~const m = re.exec(line)
verify=True~src/http.py~r = client.get(url, verify=True)
shell=False~src/sh.py~subprocess.run(cmd, shell=False)
innerHTML compared, not assigned~web/app.js~if (el.innerHTML === html) return
textContent~web/app.js~el.textContent = html
github.event in env:~.github/workflows/ci.yml~          TITLE: ${{ github.event.issue.title }}
github.event in if:~.github/workflows/ci.yml~    if: ${{ github.event.pull_request.merged }}
github.event outside workflows~config/app.yml~        run: echo "${{ github.event.issue.title }}"
curl to a file~scripts/install.sh~curl -fsSL -o /tmp/i.sh https://example.com/install.sh
eval( in a shell file~scripts/install.sh~x = eval(data)
shell=True in JavaScript~web/app.js~spawn(cmd, { shell=True })
curl | sh in Python~src/a.py~# curl https://example.com/i.sh | sh
a clean edit~src/a.py~total = sum(values)
a Python function named exec~src/db.py~    def exec(self, sql):
an async Python function named eval~src/m.py~async def eval(self, batch):
a JavaScript function named eval~web/a.js~function eval(src) {
a JavaScript method named exec~web/db.js~  exec(sql) {
a TypeScript method named exec~web/db.ts~  async exec(sql: string): Promise<void> {
a database method named exec~web/db.js~await db.exec(sql)
execFileSync with an argument list~lib/run.js~execFileSync("git", ["log", ref])
torch.load with weights_only=True~src/model.py~m = torch.load(open(p, "rb"), weights_only=True)
inputs in with:~.github/workflows/ci.yml~          ref: ${{ inputs.ref }}
github.head_ref in env:~.github/workflows/ci.yml~          BRANCH: ${{ github.head_ref }}
EOF
# a call followed by a block on the same line is still a call
while IFS='~' read -r label path text; do
  edit "$path" "$text" "old line"
  check "fires: $label" "$(result 'exec(')" fire
done <<'EOF'
exec with a callback~lib/run.js~exec(cmd, (e) => {
exec with a function callback~lib/run.js~exec(cmd, function () {
exec of a nested call before a brace~src/run.py~exec(compile(src, "x", "exec")) or {}
EOF
edit src/a.ts 'eval(x); if (y) {' "old line"
check "fires: eval before an if block" "$(result 'eval(')" fire

edit "vendor/lib/a.py" "x = eval(data)"
check "vendor/ is skipped" "$(result x)" silent
edit ".venv/lib/a.py" "x = eval(data)"
check ".venv/ is skipped" "$(result x)" silent
edit "docs/guide.mdx" "x = eval(data)"
check ".mdx is skipped" "$(result x)" silent
fresh; run "$(printf '%s' "$(input "$sid" Edit /work/tests/app/src/a.py 'x = eval(data)')" | sed 's|"cwd": "/work/app"|"cwd": "/work/tests/app"|')"
check "a project under a directory named tests is not a test path" "$(result 'eval(')" fire
edit "/elsewhere/tests/a.py" "x = eval(data)"
check "a test path outside the project is skipped" "$(result x)" silent
edit "src/a.py" "- run: echo \${{ github.event.issue.title }}"
check "the workflow pattern needs a workflow path" "$(result x)" silent
edit ".github/workflows/ci.yml" '          echo "${{ github.event.comment.body }}"'
check "a line inside a run block" "$(result 'github.event')" fire

# MultiEdit: every new_string against every old_string.
fresh; run "$(input "$sid" MultiEdit src/a.py 'x = eval(data)' 'x = 1')"
check "MultiEdit adds eval(" "$(result 'eval(')" fire
fresh; run "$(input "$sid" MultiEdit src/a.py 'y = eval(data)' 'x = eval(data)')"
check "MultiEdit keeps an eval( that was there" "$(result x)" silent
fresh; run "{\"session_id\":\"$sid\",\"cwd\":\"/work/app\",\"tool_name\":\"MultiEdit\",\"tool_input\":{\"file_path\":\"/work/app/a.py\",\"edits\":[\"x\",{\"new_string\":7},{\"new_string\":\"exec(code)\"}]}}"
check "MultiEdit with malformed entries reads the good one" "$(result 'exec(')" fire

# Once per pattern and file in a session.
fresh
run "$(input "$sid" Edit src/a.py 'x = eval(data)')"
check "first note" "$(result 'eval(')" fire
run "$(input "$sid" Edit src/a.py 'y = eval(more)')"
check "same pattern, same file, same session: silent" "$(result x)" silent
run "$(input "$sid" Edit src/a.py 'subprocess.run(c, shell=True)')"
check "another pattern in the same file" "$(result 'shell=True')" fire
run "$(input "$sid" Edit src/b.py 'x = eval(data)')"
check "same pattern in another file" "$(result 'eval(')" fire
edit src/a.py 'x = eval(data)'
check "same pattern and file in another session" "$(result 'eval(')" fire
check "no temp file left" "$(ls "$tmp/data/patterns" | grep -c tmp)" 0

# Four patterns in one Write: three lines now, the fourth on the next edit (it was not marked as shown).
four='x = eval(a)
exec(b)
obj = pickle.load(f)
subprocess.run(c, shell=True)'
fresh
run "$(input "$sid" Write src/many.py "$four")"
check "four patterns give three lines" "$(printf '%s' "$out" | grep -o '\\n' | grep -c .)" 2
check "the first three in table order" "$(printf '%s' "$out" | grep -c 'eval(.*exec(.*pickle.load')" 1
check "the fourth is not shown yet" "$(printf '%s' "$out" | grep -c 'shell=True')" 0
run "$(input "$sid" Write src/many.py "$four")"
check "the fourth comes with the next write" "$(result 'shell=True')" fire
check "and alone" "$(printf '%s' "$out" | grep -o '\\n' | grep -c .)" 0
run "$(input "$sid" Write src/many.py "$four")"
check "then nothing" "$(result x)" silent

# Output shape: additionalContext only; no decision, no block, no message to the user.
edit src/a.py 'x = eval(data)'
check "exit 0" "$code" 0
check "only hookSpecificOutput with the event name and the context" "$(python3 -c 'import json, sys
d = json.loads(sys.argv[1]); h = d["hookSpecificOutput"]
print(sorted(d), sorted(h), h["hookEventName"], len(h["additionalContext"].splitlines()))' "$out")" "['hookSpecificOutput'] ['additionalContext', 'hookEventName'] PostToolUse 1"
check "names the file and the safer form" "$(printf '%s' "$out" | grep -c 'a.py adds `eval(`.*Safer: ')" 1

fresh; run "$(input "$sid" Edit src/a.py 'x = eval(data)')" DEVELOPER_OS_PATTERNS=off
check "off switch" "$(result x)" silent
run 'not json'
check "bad JSON" "$(result x)" silent
run '[1, 2]'
check "JSON that is not an object" "$(result x)" silent
run "$(input '../x' Edit src/a.py 'x = eval(data)')"
check "bad session id" "$(result x)" silent
check "nothing written for a bad session id" "$(ls "$tmp/data" | grep -c '^x$')" 0
fresh; run "$(input "$sid" Edit src/a.py 'x = eval(data)' | sed 's/"tool_name": "Edit"/"tool_name": "Bash"/')"
check "another tool" "$(result x)" silent
fresh; run "{\"session_id\":\"$sid\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":7,\"new_string\":\"eval(x)\"}}"
check "a file_path that is no string" "$(result x)" silent
fresh; run "{\"session_id\":\"$sid\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"a.py\",\"new_string\":\"x = eval(d)\"}}"
check "no cwd and a relative path still works" "$(result 'eval(')" fire
fresh; run "$(python3 -c 'import json, sys
print(json.dumps({"session_id": sys.argv[1], "cwd": "/work/app", "tool_name": "Write",
                  "tool_input": {"file_path": "/work/app/big.py", "content": "x = eval(d)\n" + "#" * (5 << 20)}}))' "$sid")"
check "input over the size cap" "$(result x)" silent
mkdir -p "$tmp/link-data" "$tmp/elsewhere" && ln -s "$tmp/elsewhere" "$tmp/link-data/patterns"
fresh
out=$(input "$sid" Edit src/a.py 'x = eval(data)' | env -i PATH="$PATH" CLAUDE_PLUGIN_DATA="$tmp/link-data" DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" 2>&1; echo "rc=$?")
check "symlinked state dir: silent, exit 0" "$out" "rc=0"
check "nothing written through the link" "$(ls "$tmp/elsewhere")" ""
fresh; mkdir -p "$tmp/data/patterns" && printf '{"x":' > "$tmp/data/patterns/$sid"
run "$(input "$sid" Edit src/a.py 'x = eval(data)')"
check "a truncated state file is reset" "$(result 'eval(')" fire
# T18: a data directory that cannot be made raises; the hook still exits 0 with no output, and the trace shows it.
fresh; run "$(input "$sid" Edit src/a.py 'x = eval(data)')" CLAUDE_PLUGIN_DATA=/dev/null/x
check "a crash: exit 0, no output" "$code ${out:-none}" "0 none"
check "a crash: traceback on stderr" "$(grep -c '^NotADirectoryError' "$tmp/stderr")" 1
fresh; run "$(input "$sid" Edit src/a.py 'x = eval(data)')" CLAUDE_PLUGIN_DATA=/dev/null/x DEVELOPER_OS_HOOK_TRACE=
check "a crash without the trace: nothing on stderr" "$(wc -c < "$tmp/stderr" | tr -d ' ')" 0
# A crash with a writable data directory leaves one errors.jsonl line, as the other hooks do: a state path that
# is a directory makes the final rename raise.
fresh; mkdir -p "$tmp/crash-data/patterns/$sid"
run "$(input "$sid" Edit src/a.py 'x = eval(data)')" CLAUDE_PLUGIN_DATA="$tmp/crash-data" DEVELOPER_OS_HOOK_TRACE=
check "a crash: exit 0, no output, nothing on stderr" "$code ${out:-none} $(wc -c < "$tmp/stderr" | tr -d ' ')" "0 none 0"
check "a crash: one errors.jsonl line" "$(python3 -c 'import json, sys
e = [json.loads(l) for l in open(sys.argv[1])]
print(len(e), e[0]["hook"], e[0]["at"].split(":")[0])' "$tmp/crash-data/errors.jsonl" 2>&1)" "1 patterns patterns.py"

# State upkeep: the directory is private, a session file 8 days old goes on the next note and a fresh one stays,
# and one session's list of shown notes is cut to its newest 5000.
fresh; run "$(input "$sid" Edit src/a.py 'x = eval(data)')" CLAUDE_PLUGIN_DATA="$tmp/private-data"
check "a note with a new data directory" "$(result 'eval(')" fire
check "the state directory is mode 700" "$(python3 -c 'import os, sys
print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$tmp/private-data/patterns")" 0o700
check "the state file is mode 600" "$(python3 -c 'import os, sys
print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$tmp/private-data/patterns/$sid")" 0o600
printf '[]' > "$tmp/data/patterns/old-session"
printf '[]' > "$tmp/data/patterns/week-session"
python3 -c 'import os, sys, time
now = time.time()
os.utime(sys.argv[1], (now - 9 * 86400, now - 9 * 86400))
os.utime(sys.argv[2], (now - 7 * 86400, now - 7 * 86400))' "$tmp/data/patterns/old-session" "$tmp/data/patterns/week-session"
fresh; run "$(input "$sid" Edit src/a.py 'x = eval(data)')"
check "a note that triggers the upkeep" "$(result 'eval(')" fire
check "a session file 9 days old is removed" "$([ -e "$tmp/data/patterns/old-session" ] && echo kept || echo removed)" removed
check "a session file 7 days old stays" "$([ -e "$tmp/data/patterns/week-session" ] && echo kept || echo removed)" kept
check "this session's file stays" "$([ -e "$tmp/data/patterns/$sid" ] && echo kept || echo removed)" kept
fresh; python3 -c 'import json, sys
json.dump(["k%015d" % i for i in range(6000)], open(sys.argv[1], "w"))' "$tmp/data/patterns/$sid"
run "$(input "$sid" Edit src/a.py 'x = eval(data)')"
check "a note in a session with 6000 shown notes" "$(result 'eval(')" fire
check "the list keeps its newest 5000, the new note last" "$(python3 -c 'import json, sys
d = json.load(open(sys.argv[1]))
print(len(d), d[0], d[-1].startswith("k"))' "$tmp/data/patterns/$sid")" "5000 k000000000001001 False"

# T68: a NotebookEdit's new_source in a code cell of an .ipynb is scanned as Python; a markdown cell is not.
# nb SOURCE CELL_TYPE: a NotebookEdit of /work/app/a.ipynb in a fresh session.
nb() { fresh; run "$(python3 -c 'import json, sys
print(json.dumps({"session_id": sys.argv[1], "cwd": "/work/app", "hook_event_name": "PostToolUse", "tool_name": "NotebookEdit",
                  "tool_input": {"notebook_path": "/work/app/a.ipynb", "new_source": sys.argv[2], "cell_type": sys.argv[3],
                                 "edit_mode": "replace", "cell_id": "c1"}}))' "$sid" "$1" "$2")"; }
nb 'x = eval(data)' code
check "eval( in a notebook code cell: note" "$(result 'eval(')" fire
nb 'x = eval(data)' markdown
check "eval( in a notebook markdown cell: silent" "$(result 'eval(')" silent
nb 'x = json.loads(data)' code
check "a notebook cell with no construct: silent" "$(result 'eval(')" silent

# T93: without os.getuid (native Windows) the hook keeps no state, shows nothing and does not crash.
fresh
out=$(input "$sid" Edit src/a.py 'x = eval(data)' | env -i PATH="$PATH" DEVELOPER_OS_HOOK_TRACE=1 python3 -c 'import os, runpy, sys
del os.getuid
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")' "$hook" 2>"$tmp/stderr")
code=$?
check "no os.getuid: silent, no crash" "$(result 'eval(')" silent

[ "$failed" -eq 0 ] && echo "patterns: all passed"
exit "$failed"
