#!/bin/sh
# Tests plugin/skills/parallel-lanes/lanes.py in scratch repositories, with a stub `claude` first on PATH.
# The cases of the tests/lanes*.test.sh files, sourced by them; each sets LANES_PART, so the parts run side by side.
# Run from anywhere: sh tests/lanes.test.sh [--load N], and the same for every other lanes*.test.sh.
# --load N runs N busy loops beside the tests, to show what a loaded machine (the full check) does to their timing.
load=0
usage="usage: sh tests/lanes[-<part>].test.sh [--load N]"
case $LANES_PART in launch | rules | integrate | hook | scan | stop) ;; *) echo "$usage" >&2; exit 2 ;; esac
case $1 in
  '') ;;
  --load) case $2 in '' | *[!0-9]*) echo "$usage" >&2; exit 2 ;; esac; load=$2 ;;
  *) echo "$usage" >&2; exit 2 ;;
esac
# For the git variables it drops; the assertions below replace its own.
. "$(dirname "$0")/lib.sh" || exit 1
# part NAME: true in the run of that part; every case sits in exactly one part.
part() { [ "$LANES_PART" = "$1" ]; }
lanes="$(cd "$(dirname "$0")/.." && pwd -P)/plugin/skills/parallel-lanes/lanes.py"
rules_py="$(dirname "$lanes")/lanes_rules.py"
T=$(mktemp -d) || exit 1
T=$(cd "$T" && pwd -P)
# PIDs the test starts in the background (load loops, stand-in processes), killed at exit.
busy=
# Removing the hold and child files ends every stub; `stop` ends the rest of a lane without `ps`.
cleanup() {
  for p in $busy; do kill "$p" 2>/dev/null; done
  rm -f "$STUB"/hold-* "$STUB"/child-* "$STUB"/orphan-*
  for f in "$T"/*/docs/plans/lanes/*/pids.txt; do
    [ -f "$f" ] || continue
    while read -r l pid rest; do
      case $pid in '' | *[!0-9]*) continue ;; esac
      python3 -I "$lanes" stop "${f%/pids.txt}" "$l" > /dev/null 2>&1
    done < "$f"
  done
  rm -rf "$T"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
i=0
while [ $i -lt "$load" ]; do
  # Each loop ends with the test's shell, also when a SIGKILL skips the trap.
  sh -c 'while kill -0 "$1" 2>/dev/null; do :; done' load $$ &
  busy="$busy $!"
  i=$((i + 1))
done
failed=0
ok() { echo "ok   lanes: $1"; }
bad() { echo "FAIL lanes: $1" >&2; failed=1; }
# expect NAME WANT GOT
expect() { if [ "$3" = "$2" ]; then ok "$1"; else bad "$1: expected '$2', got '$3'"; fi; }
# has NAME NEEDLE TEXT / hasnt NAME NEEDLE TEXT: fixed-string search
has() { case $3 in *"$2"*) ok "$1" ;; *) bad "$1: '$2' not in: $3" ;; esac; }
hasnt() { case $3 in *"$2"*) bad "$1: '$2' in: $3" ;; *) ok "$1" ;; esac; }

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

# The stub answers like `claude -p --output-format stream-json`; its cost is per-session cumulative, as in Claude Code 2.1.277+.
STUB="$T/stub"
export STUB
mkdir -p "$STUB" "$T/bin"
cat > "$T/bin/claude" <<'SH'
#!/bin/sh
lane=$(basename "$PWD")
cat > "$STUB/stdin-$lane"
# Its own PID and its child's, so the test finds them without `ps`, which a sandbox may deny.
echo "$$" > "$STUB/pid-$lane"
printf '%s\n' "$@" > "$STUB/args-$lane"
env | grep '^GIT_CONFIG_' | sort > "$STUB/env-$lane"
echo "${GIT_NO_LAZY_FETCH-unset}/${GIT_ALLOW_PROTOCOL-unset}" > "$STUB/fetch-$lane"
printf '%s\n' "$PWD" >> "$STUB/pwd-$lane"
sid=
prev=
for a in "$@"; do
  case $prev in --session-id | --resume) sid=$a ;; esac
  prev=$a
done
n=$(cat "$STUB/runs-$lane" 2>/dev/null || echo 0)
n=$((n + 1))
echo "$n" > "$STUB/runs-$lane"
printf '{"type":"system","subtype":"init","session_id":"%s"}\n' "$sid"
printf '{"type":"assistant","message":{"id":"msg_%s","content":[{"type":"tool_use","name":"Edit","input":{"file_path":"f.txt"}}]}}\n' "$n"
# A child that, like the native claude, shows no `claude -p` on its command line. It lives while child-<lane> exists,
# not for a fixed time: on a loaded machine the test may need it for minutes.
if [ -e "$STUB/child-$lane" ]; then
  sh -c 'while [ -e "$1" ]; do sleep 0.1; done' child "$STUB/child-$lane" &
  echo "$!" > "$STUB/childpid-$lane"
fi
# A process of the lane's group that ignores SIGTERM and works outside the worktree, so no listing by command line or
# working directory finds it (R-10); it lives while orphan-<lane> exists. ignoreterm-<lane>: the stub ignores SIGTERM itself.
if [ -e "$STUB/orphan-$lane" ]; then
  (cd / && exec sh -c 'trap "" TERM; while [ -e "$1" ]; do sleep 0.1; done' orphan "$STUB/orphan-$lane") &
  echo "$!" > "$STUB/orphanpid-$lane"
fi
[ ! -e "$STUB/ignoreterm-$lane" ] || trap '' TERM
while [ -e "$STUB/hold-$lane" ]; do sleep 0.1; done
if [ -f "$STUB/result-$lane" ]; then
  cat "$STUB/result-$lane"
else
  case $n in 1) cost=0.25 ;; *) cost=0.65 ;; esac
  printf '{"type":"result","subtype":"success","is_error":false,"session_id":"%s","result":"lane %s says EXIT=7 in run %s","total_cost_usd":%s}\n' "$sid" "$lane" "$n" "$cost"
fi
exit "$(cat "$STUB/exit-$lane" 2>/dev/null || echo 0)"
SH
chmod +x "$T/bin/claude"
PATH="$T/bin:$PATH"
export PATH

l() { python3 -I "$lanes" "$@"; }
# nops: `ps` and `lsof` answer nothing (a PATH stub cannot raise srt's EPERM), so the kernel's process table is read.
mkdir -p "$T/nops"
printf '#!/bin/sh\nexit 1\n' > "$T/nops/ps"
printf '#!/bin/sh\nexit 1\n' > "$T/nops/lsof"
chmod +x "$T/nops/ps" "$T/nops/lsof"
nops() { PATH="$T/nops:$PATH" python3 -I "$lanes" "$@"; }
# noexec: starting `ps` raises OSError, as in srt: the only `ps` lacks the execute bit (EACCES); there is no `lsof`.
mkdir -p "$T/noexec"
ln -s "$(command -v git)" "$T/noexec/git"
printf '#!/bin/sh\nexit 1\n' > "$T/noexec/ps"
chmod -x "$T/noexec/ps"
py=$(command -v python3)
noexec() { PATH="$T/bin:$T/noexec" "$py" -I "$lanes" "$@"; }
# pgid PID: the process group of PID, asked of the process, not of a `ps` listing.
pgid() { python3 -I -c 'import os, sys; print(os.getpgid(int(sys.argv[1])))' "$1" 2>/dev/null; }
# group_alive PGID: a process of the group still lives.
group_alive() { python3 -I -c 'import os, sys; os.killpg(int(sys.argv[1]), 0)' "$1" 2>/dev/null; }

# The usual umask, so a case sees the mode lanes.py itself gives a file.
umask 022
# mode FILE: its permission bits in octal.
mode() { python3 -I -c 'import os, sys; print("%o" % (os.stat(sys.argv[1]).st_mode & 0o777))' "$1" 2>/dev/null; }
# mkrepo NAME: a repository with f.txt and g.txt, and run `run` of it (addrun).
mkrepo() {
  repo="$T/$1"
  mkdir -p "$repo"
  git -C "$repo" init -q -b main
  git -C "$repo" config commit.gpgsign false
  git -C "$repo" config core.hooksPath /dev/null
  printf 'docs/plans/\n.worktrees/\n' > "$repo/.gitignore"
  printf 'one\n' > "$repo/f.txt"
  printf 'one\n' > "$repo/g.txt"
  # withcheck: the base holds the check script; its exit code is the lane's code.txt (a file the check does not name).
  [ -z "$withcheck" ] || printf 'echo "check ran"\nexit $(cat code.txt 2>/dev/null || echo 0)\n' > "$repo/check.sh"
  # withcfg: the base holds a pre-commit hook config, for a lane that renames it away.
  [ -z "$withcfg" ] || printf 'repos: []\n' > "$repo/.pre-commit-config.yaml"
  # withexe: the base holds executables, one at the top and one in a directory a hook could run whole.
  if [ -n "$withexe" ]; then
    mkdir -p "$repo/bin" "$repo/hooks.d"
    printf 'echo tool\n' > "$repo/bin/tool.sh"
    printf 'exit 0\n' > "$repo/hooks.d/run.sh"
    chmod +x "$repo/bin/tool.sh" "$repo/hooks.d/run.sh"
  fi
  # withscan: the base holds a scan script a hook reaches through `cd tools`; it fails when the staged diff holds SECRET.
  if [ -n "$withscan" ]; then
    mkdir -p "$repo/tools"
    printf 'if git diff --cached | grep -q SECRET; then echo "base scan: secret found"; exit 1; fi\nexit 0\n' > "$repo/tools/scan.sh"
  fi
  # withhusky: husky v9's shape, hooksPath .husky/_: the shim sources .husky/_/h (untracked), which runs .husky/pre-commit,
  # which runs a tracked scan script; withpcc: a pre-commit config whose entry runs a tracked script.
  if [ -n "$withhusky" ]; then
    mkdir -p "$repo/.husky/_" "$repo/scripts"
    printf '.husky/_/\n' >> "$repo/.gitignore"
    printf 'sh scripts/secret-scan.sh\n' > "$repo/.husky/pre-commit"
    printf 'if git diff --cached | grep -q SECRET; then echo "secret found"; exit 1; fi\n' > "$repo/scripts/secret-scan.sh"
    printf '#!/usr/bin/env sh\n. "$(dirname "$0")/h"\n' > "$repo/.husky/_/pre-commit"
    printf 's=$(dirname "$(dirname "$0")")/pre-commit\nsh -e "$s"\n' > "$repo/.husky/_/h"
    chmod +x "$repo/.husky/_/pre-commit"
  fi
  if [ -n "$withpcc" ]; then
    mkdir -p "$repo/scripts"
    printf 'repos:\n  - repo: local\n    hooks:\n      - id: scan\n        entry: python scripts/x.py\n' > "$repo/.pre-commit-config.yaml"
    printf 'print(1)\n' > "$repo/scripts/x.py"
    # a committed yarn plugin bundle names files it never runs: it must not name README.md for the screen
    mkdir -p "$repo/.yarn/plugins"
    printf 'module.exports = ["README.md", "package.json"]\n' > "$repo/.yarn/plugins/p.cjs"
  fi
  git -C "$repo" add -A
  git -C "$repo" commit -q -m base
  base=$(git -C "$repo" rev-parse HEAD)
  addrun run
}

# addrun RUN: the run directory R of $repo, and worktrees .worktrees/RUN/a and /b on lanes/RUN/a and /b at the base.
addrun() {
  R="$repo/docs/plans/lanes/$1"
  mkdir -p "$R"
  for lane in a b; do
    git -C "$repo" worktree add -q "$repo/.worktrees/$1/$lane" -b "lanes/$1/$lane" "$base"
    printf 'Lane %s.\n' "$lane" > "$R/prompt-$lane.md"
  done
  printf '# Lanes\n' > "$R/LANES.md"
  cat > "$R/lanes.json" <<JSON
{
  "root": "$repo",
  "base": "$base",
  "max_turns": 50,
  "manifests": ["package.json"],
  "lanes": [
    {"name": "a", "budget_usd": 3, "model": "sonnet", "fast_check": "sh check.sh", "allow": ["Bash(node checks/a.mjs:*)"], "drop_deny": [".claude/**"]},
    {"name": "b", "budget_usd": 1.5, "fast_check": "sh check.sh"}
  ]
}
JSON
}

# within SECONDS WHAT COMMAND...: polls COMMAND against a wall-time deadline, not a poll count, so load cannot shorten it.
within() {
  deadline=$(($(date +%s) + $1))
  what=$2
  shift 2
  until "$@"; do
    [ "$(date +%s)" -lt "$deadline" ] || { bad "$what"; return 1; }
    sleep 0.1
  done
}
# gone PID...: none of the PIDs is alive.
gone() {
  for p in "$@"; do ! kill -0 "$p" 2>/dev/null || return 1; done
}
lanes_gone() {
  [ -f "$R/pids.txt" ] || return 0
  while read -r l pid rest; do
    case $pid in '' | *[!0-9]*) continue ;; esac
    ! kill -0 "$pid" 2>/dev/null || return 1
  done < "$R/pids.txt"
}
# settle: waits until no lane process of $R is alive.
settle() { within 120 "lanes in $R did not finish within 120 s" lanes_gone; }
commit() { git -C "$1" add -A && git -C "$1" commit -q -m "$2"; }
# A plain directory, for the cases that run lanes.py's functions on a path of their own.
mkdir -p "$T/slowdir"

if part launch; then
# --- launch refusals
mkrepo nobudget
sed 's/"budget_usd": 1.5, //' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "a lane without budget_usd is refused" 1 $?
has "the refusal names budget_usd" "b: budget_usd" "$err"
[ ! -e "$R/pids.txt" ] && ok "nothing starts without a budget" || bad "pids.txt written without a budget"

mkrepo infbudget
sed 's/"budget_usd": 1.5/"budget_usd": Infinity/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "an infinite budget_usd is refused" 1 $?
has "the refusal names the infinite budget" "b: budget_usd" "$err"

mkrepo infturns
sed 's/"max_turns": [0-9]*/"max_turns": Infinity/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "an infinite max_turns is refused" 1 $?
has "the refusal names max_turns, without a traceback" "lanes.json: max_turns" "$err"

mkrepo flag
sed 's/"Bash(node checks\/a.mjs:\*)"/"--dangerously-skip-permissions"/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "a tool that reads as a flag is refused" 1 $?
[ ! -e "$R/pids.txt" ] && ok "nothing starts with a flag in allow" || bad "pids.txt written with a flag in allow"

mkrepo badmodel
sed 's/"model": "sonnet"/"model": "--settings=x"/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "a model that reads as a flag is refused" 1 $?
has "the refusal names the model" "a: model" "$err"
[ ! -e "$R/pids.txt" ] && ok "nothing starts with a flag as the model" || bad "pids.txt written with a flag as the model"

# LANES-29: integrate refuses a lane that changed what its check names, so launch refuses the pair before any spend.
# ownedlaunch NAME OWNS CHECK: launches a run whose lane b owns OWNS and has CHECK; its output is in $err.
ownedlaunch() {
  mkrepo "$1"
  sed "s#\"budget_usd\": 1.5,#& \"owns\": [\"$2\"], \"check\": \"$3\",#" "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
  err=$(l launch "$R" 2>&1)
}
n=0
for pair in 'src/r.test.ts|npx eslint src/r.test.ts' 'tests/a.py|pytest tests' 'src/api/|sh src/api/verify.sh' 'src/**|npx eslint src/api'; do
  n=$((n + 1))
  ownedlaunch "owned$n" "${pair%|*}" "${pair#*|}"
  expect "launch refuses the check '${pair#*|}' of a lane that owns ${pair%|*} (LANES-29)" 1 $?
  has "the refusal names the lane and its path ${pair%|*} (LANES-29)" "b: check names ${pair%|*}, which the lane owns" "$err"
  [ ! -e "$R/pids.txt" ] && ok "nothing starts with a check on ${pair%|*} (LANES-29)" || bad "pids.txt written with a check on ${pair%|*}"
done
ownedlaunch ownedout '../x' 'sh check.sh'
has "an owned path outside the worktree is refused (LANES-29)" "b: owns is not a list of paths" "$err"
ownedlaunch ownedglob 'src/*.ts' 'sh check.sh'
has "an owned path with a wildcard is refused (LANES-29)" "b: owns is not a list of paths" "$err"
ownedlaunch ownedok 'src/**' 'sh check.sh'
expect "a check the lane does not own launches (LANES-29)" "" "$(printf '%s\n' "$err" | grep -v '^[ab] [0-9]')"
settle
rm -f "$STUB/runs-a" "$STUB/runs-b"  # the cost cases below count from the first run

# git must not run in a worktree whose .git a lane rewrote: launch checks the file first.
mkrepo rewritten
printf 'gitdir: fk\n' > "$repo/.worktrees/run/a/.git"
mkdir -p "$T/seen"
printf '#!/bin/sh\necho "$*" >> "%s/seen.log"\nexec %s "$@"\n' "$T" "$(command -v git)" > "$T/seen/git"
chmod +x "$T/seen/git"
err=$(PATH="$T/seen:$PATH" l launch "$R" 2>&1)
has "launch refuses a lane with a rewritten .git file" "is not a git worktree" "$err"
hasnt "no git runs in that worktree" "-C $repo/.worktrees/run/a " "$(cat "$T/seen.log")"

mkrepo moved
printf 'two\n' > "$repo/.worktrees/run/a/f.txt"
commit "$repo/.worktrees/run/a" "moved"
err=$(l launch "$R" 2>&1)
expect "a moved worktree HEAD exits 1" 1 $?
has "the refusal names the lane's HEAD" "a: worktree HEAD is not $base" "$err"
[ ! -e "$R/pids.txt" ] && ok "nothing starts on a moved HEAD" || bad "pids.txt written on a moved HEAD"

# --- launch
mkrepo run
l launch "$R" > /dev/null 2>&1
expect "launch exits 0" 0 $?
expect "one pids.txt line per lane" 2 "$(grep -cE '^[ab] [0-9]+ [0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' "$R/pids.txt")"
has "hashes.txt covers lanes.json" "docs/plans/lanes/run/lanes.json" "$(cat "$R/hashes.txt")"
has "hashes.txt covers each prompt" "docs/plans/lanes/run/prompt-b.md" "$(cat "$R/hashes.txt")"
l launch "$R" > /dev/null 2>&1
expect "a second launch exits 1" 1 $?
expect "a second launch adds no pids.txt line" 2 "$(grep -c . "$R/pids.txt")"
settle
ida=$(awk '$(1) == "a" { print $(3) }' "$R/pids.txt")
args=$(tr '\n' ' ' < "$STUB/args-a")
has "the lane gets its session id" "--session-id $ida " "$args"
has "the lane gets max turns" "--max-turns 50 " "$args"
has "the lane gets its budget" "--max-budget-usd 3 " "$args"
has "the lane runs on its model" "--model sonnet " "$args"
has "the lane may not rewrite its .git file" "Write(.git) " "$args"
has "the lane may not write inside a .git directory" "Write(.git/**)" "$args"
has "the lane streams JSON events" "--output-format stream-json --verbose " "$args"
has "the lane runs with the default output style, not the user's" '--settings {"outputStyle":"default"} ' "$args"
has "the lane runs under acceptEdits" "--permission-mode acceptEdits " "$args"
has "the fast check is allowed" "Bash(sh check.sh:*) " "$args"
has "the lane's extra tool is allowed" "Bash(node checks/a.mjs:*) " "$args"
has "the manifest is denied" "Edit(package.json) Write(package.json) Edit(Makefile) " "$args"
case "$args" in *"git diff"*) bad "the lane may run git diff, whose --output writes outside the worktree" ;; *) ok "the lane may not run git diff" ;; esac
hasnt "a dropped deny path is not denied" "Edit(.claude/**)" "$args"
hasnt "no permission bypass" "skip-permissions" "$args"
# SEC-41: a bare Edit, Write or Read rule approves the tool outside the worktree too, the run directory included.
granted=${args#*--allowedTools }
granted=" ${granted%%--disallowedTools*}"
has "the lane's allowed tools are read from its arguments (SEC-41)" " Bash(git add:*) " "$granted"
for tool in Edit Write Read; do
  hasnt "the lane has no bare $tool rule, which would reach outside its worktree (SEC-41)" " $tool " "$granted"
done
laneenv=$(tr '\n' ' ' < "$STUB/env-a")
has "the lane's git runs no hooks: core.hooksPath is /dev/null" "GIT_CONFIG_KEY_0=core.hooksPath" "$laneenv"
has "the lane's hooksPath value is /dev/null" "GIT_CONFIG_VALUE_0=/dev/null" "$laneenv"
has "the lane's git starts no file-system monitor (SEC-38)" "GIT_CONFIG_KEY_1=core.fsmonitor" "$laneenv"
has "the lane's fsmonitor value is false (SEC-38)" "GIT_CONFIG_VALUE_1=false" "$laneenv"
has "the lane's git config count covers both entries" "GIT_CONFIG_COUNT=2" "$laneenv"
argsb=$(tr '\n' ' ' < "$STUB/args-b")
has "the other lane has its own budget" "--max-budget-usd 1.5 " "$argsb"
hasnt "the other lane lacks the extra tool" "checks/a.mjs" "$argsb"
hasnt "a lane without a model runs on the default one" "--model" "$argsb"
has "the other lane keeps the whole deny list" "Edit(.claude/**) Write(.claude/**)" "$argsb"
expect "the log ends with the EXIT line" "EXIT=0" "$(tail -1 "$R/log-a.txt")"
expect "a lane's log, which holds its tool output, is readable by its owner only" 600 "$(mode "$R/log-a.txt")"
chmod 644 "$R/log-b.txt"
l resume "$R" b > /dev/null 2>&1
settle
expect "resume makes an older log readable by its owner only" 600 "$(mode "$R/log-b.txt")"

# --- status
out=$(l status "$R")
expect "status exits 0" 0 $?
row=$(printf '%s\n' "$out" | grep '^| ⚠ a |')
has "a finished lane shows its EXIT, not one quoted in the result" "finished EXIT=0" "$row"
has "status shows the cost of one run" '$0.25' "$row"
has "status shows the turns and the last action from the stream" '| 1 | Edit f.txt |' "$row"
has "a lane without a report is marked" "a: finished without a report" "$out"
has "status quotes the result text" 'result: "lane a says EXIT=7 in run 1"' "$out"
has "status names the resumable lanes" "Resumable: a, b" "$out"

# --- resume
mkdir -p "$repo/.worktrees/run/b/docs/plans/lanes/run"
printf 'DONE\n\nfast check: ok\n' > "$repo/.worktrees/run/b/docs/plans/lanes/run/REPORT-b.md"
err=$(l resume "$R" b 2>&1)
expect "resume refuses a lane with a DONE report" 1 $?
has "the refusal names the final report" "b has a final report" "$err"
l resume "$R" a > /dev/null 2>&1
expect "resume of a cut-off lane exits 0" 0 $?
settle
expect "resume adds a pids.txt line with the same session id" 2 "$(grep -c "^a [0-9]* $ida\$" "$R/pids.txt")"
args=$(tr '\n' ' ' < "$STUB/args-a")
has "resume continues the session" "--resume $ida " "$args"
has "resume keeps the model" "--model sonnet " "$args"
has "resume keeps the budget, the output style and the tools" "--max-budget-usd 3 --output-format stream-json --verbose --settings {\"outputStyle\":\"default\"} --permission-mode acceptEdits --allowedTools Glob Grep " "$args"
has "the log marks the resume" "--- resumed " "$(cat "$R/log-a.txt")"
out=$(l status "$R")
row=$(printf '%s\n' "$out" | grep '^| ⚠ a |')
has "status shows the session total of two runs" '$0.65' "$row"
hasnt "a resumed session's restored spend is not counted twice" '$0.90' "$row"
rowb=$(printf '%s\n' "$out" | grep '^| b |')
has "a lane with a DONE report is not marked" "| DONE |" "$rowb"

: > "$STUB/hold-a"
l resume "$R" a > /dev/null 2>&1
err=$(l resume "$R" a 2>&1)
expect "resume refuses a running lane" 1 $?
has "the refusal says it is running" "a is still running" "$err"
has "status shows a running lane" "| running " "$(l status "$R" | grep '^| a |')"
nops resume "$R" a > /dev/null 2>&1
expect "without ps, resume refuses a running lane" 1 $?
row=$(nops status "$R" | grep '^| a |')
has "without ps, status shows a running lane" "| running " "$row"
printf '%s\n' "$row" | grep -qE '\| running ([0-9]+-)?([0-9]{2}:)?[0-9]{2}:[0-9]{2} \|' &&
  ok "without ps, status shows how long the lane runs" || bad "without ps, no run time in: $row"
err=$(noexec resume "$R" a 2>&1)
expect "where ps cannot be started, resume refuses a running lane" 1 $?
has "where ps cannot be started, the refusal says it is running" "a is still running" "$err"
has "where ps cannot be started, status shows a running lane" "| running " "$(noexec status "$R" 2>&1 | grep '^| a |')"
# A run without lanes is reported as such where the process table cannot be read, not as a failed listing.
mkdir -p "$repo/docs/plans/lanes/nolanes"
: > "$repo/docs/plans/lanes/nolanes/pids.txt"
err=$(PATH="$T/bin:$T/noexec" "$py" -I "$lanes" status "$repo/docs/plans/lanes/nolanes" 2>&1)
has "a run without lanes says so where ps cannot be listed" "no lanes launched" "$err"
hasnt "a run without lanes does not list processes" "cannot list processes" "$err"
printf '{"type":"result","subtype":"error_max_budget_usd","is_error":true,"session_id":"%s","errors":["Reached maximum budget ($3)"],"total_cost_usd":3.4}\n' "$ida" > "$STUB/result-a"
echo 1 > "$STUB/exit-a"
rm -f "$STUB/hold-a"
settle
out=$(l status "$R")
row=$(printf '%s\n' "$out" | grep '^| ⚠ a |')
has "a budget-exhausted lane shows its EXIT" "finished EXIT=1" "$row"
has "a budget-exhausted lane shows the session total" '$3.40' "$row"
has "a budget-exhausted lane is marked" "budget exhausted" "$out"
has "status quotes the errors of a result without text" 'result: "Reached maximum budget ($3)"' "$out"
has "a budget-exhausted lane is resumable" "Resumable: a" "$out"

printf 'one more task\n' >> "$R/prompt-a.md"
out=$(l status "$R")
has "status flags a changed prompt" "changed since launch: docs/plans/lanes/run/prompt-a.md" "$out"
has "the lane of a changed prompt is marked" "a: prompt-a.md changed since launch" "$out"
hasnt "a lane with a changed prompt is not resumable" "Resumable: a" "$out"
err=$(l resume "$R" a 2>&1)
expect "resume refuses after a changed prompt" 1 $?
has "the refusal names the changed file" "changed since launch: docs/plans/lanes/run/prompt-a.md" "$err"

mkrepo noid
l launch "$R" > /dev/null 2>&1
settle
sed 's/^\(a [0-9]*\) .*/\1/' "$R/pids.txt" > "$R/pids.tmp" && mv "$R/pids.tmp" "$R/pids.txt"
err=$(l resume "$R" a 2>&1)
expect "resume refuses a lane without a session id" 1 $?
has "the refusal names the session id" "a: no session id in pids.txt" "$err"
err=$(l stop "$R" a 2>&1)
expect "stop refuses a lane without a session id" 1 $?
has "the stop refusal names the session id" "a: no session id in pids.txt" "$err"

# A lane can write pids.txt through an allowed git output path: a session id that is an option must not reach claude.
mkrepo badid
l launch "$R" > /dev/null 2>&1
settle
idb=$(awk '$(1) == "a" { print $(3); exit }' "$R/pids.txt")
echo " a 999999 --settings=/tmp/evil.json" >> "$R/pids.txt"
l resume "$R" a > /dev/null 2>&1
settle
has "resume keeps the launch session id past a forged pids.txt line" "$idb" "$(cat "$STUB/args-a")"
hasnt "an option in pids.txt never reaches claude" "/tmp/evil.json" "$(cat "$STUB/args-a")"

# A lane that rewrote its worktree's .git file could make git run its own config: status must not run git there.
mkrepo gitdir
l launch "$R" > /dev/null 2>&1
settle
printf 'gitdir: fk\n' > "$repo/.worktrees/run/a/.git"
out=$(l status "$R")
has "status flags a rewritten .git file" "worktree .git file changed" "$(printf '%s\n' "$out" | grep ' a: ')"
hasnt "a lane with a rewritten .git is not resumable" "Resumable: a" "$out"
err=$(l resume "$R" a 2>&1)
expect "resume refuses a lane with a rewritten .git" 1 $?

# A cloned project can carry a bare repository whose config names a program (a clean filter). No lanes.json may send git
# into it: status is pre-approved, so nobody is asked first.
mkrepo planted
mkdir -p "$repo/vendor"
git init -q --bare "$repo/vendor/fx.git"
git -C "$repo/vendor/fx.git" config filter.x.clean "touch '$T/planted-marker'; cat"
printf '* filter=x\n' > "$repo/vendor/fx.git/info/attributes"
sh -c 'exit 0' &
pid=$!
wait "$pid"
printf 'a %s 00000000-0000-4000-8000-000000000000\n' "$pid" > "$R/pids.txt"
printf '0000000000000000000000000000000000000000 HEAD\n' > "$R/hashes.txt"
cp "$R/lanes.json" "$R/lanes.good"
for planted in vendor/fx.git "$repo/vendor/fx.git" "$T"; do
  sed "s#\"root\": \"[^\"]*\"#\"root\": \"$planted\"#" "$R/lanes.good" > "$R/lanes.json"
  rm -f "$T/planted-marker"
  for sub in status clean integrate; do
    err=$(cd "$repo" && l "$sub" "$R" 2>&1)
    expect "$sub refuses the root $planted" 1 $?
    has "$sub says why it refuses the root $planted" "lanes.json: root" "$err"
  done
  [ ! -e "$T/planted-marker" ] && ok "no filter of a carried bare repository ran (root $planted)" ||
    bad "a carried bare repository's filter ran (root $planted)"
done
ln -s "$repo" "$T/planted-link"
sed "s#\"root\": \"[^\"]*\"#\"root\": \"$T/planted-link\"#" "$R/lanes.good" > "$R/lanes.json"
has "a root that names the checkout through a symlink is the checkout" "0 running, 1 finished" "$(l status "$R" 2>&1)"
# The second layer: git itself does not discover a bare repository when lanes.py calls it.
cat > "$T/bare.py" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print("code", m.git(sys.argv[2], "rev-parse", "--git-dir")[0], m.git(sys.argv[2], "hash-object", "HEAD")[0])
PY
rm -f "$T/planted-marker"
out=$(python3 -I "$T/bare.py" "$lanes" "$repo/vendor/fx.git" 2>&1)
has "lanes.py's git does not discover a bare repository" "code 128 " "$out"
[ ! -e "$T/planted-marker" ] && ok "lanes.py's git ran no filter of a bare repository" || bad "lanes.py's git ran a bare repository's filter"
# LANES-27: a run directory git tracks, or one reached or filled through a link, may have come with the repository.
mkrepo trackedrun
l launch "$R" > /dev/null 2>&1
settle
git -C "$repo" add -f docs/plans/lanes/run/LANES.md
pidlines=$(grep -c . "$R/pids.txt")
for sub in status conflicts clean "clean --apply" "resume a" integrate "launch --missing"; do
  # shellcheck disable=SC2086  # the subcommand and its argument are two words
  set -- $sub
  err=$(l "$1" "$R" ${2:+"$2"} 2>&1)
  expect "$sub refuses a run directory git tracks" 1 $?
  has "$sub says why it refuses it" "docs/plans/lanes/run is refused: git tracks it" "$err"
done
expect "no lane starts from a tracked run directory" "$pidlines" "$(grep -c . "$R/pids.txt")"
[ ! -e "$repo/.worktrees/run/_integrate" ] && [ -d "$repo/.worktrees/run/a" ] &&
  ok "no worktree is added or removed for a tracked run directory" || bad "a tracked run directory changed the worktrees"
git -C "$repo" rm -q --cached docs/plans/lanes/run/LANES.md
l status "$R" > /dev/null 2>&1
expect "an untracked run directory is read again" 0 $?
ln -s "$repo" "$T/trackedrun-alias"
l status "$T/trackedrun-alias/docs/plans/lanes/run" > /dev/null 2>&1
expect "a link to the checkout itself does not refuse its run directory" 0 $?
mv "$R/LANES.md" "$T/trackedrun-lanes.md"
ln -s "$T/trackedrun-lanes.md" "$R/LANES.md"
has "a run directory that holds a link is refused" "docs/plans/lanes/run is refused: LANES.md in it is a symlink" \
  "$(l status "$R" 2>&1)"
rm "$R/LANES.md"
mv "$T/trackedrun-lanes.md" "$R/LANES.md"
mv "$R" "$repo/docs/plans/moved-run"
ln -s ../moved-run "$R"
has "a run directory reached through a link is refused" \
  "docs/plans/lanes/run is refused: it is reached through a symlink" "$(l status "$R" 2>&1)"
# A tracked link can point at the user's own run in another checkout.
mkrepo otherrun
other=$repo
mkrepo linkrun
rm -rf "$R"
ln -s "$other/docs/plans/lanes/run" "$R"
for sub in status clean; do
  has "$sub refuses a link to a run of another checkout" "is refused: it is reached through a symlink" "$(l "$sub" "$R" 2>&1)"
done
# SEC-37: `claude -p` asks for no trust, so the project hooks of an untrusted repository and its .mcp.json servers stay out of a
# lane: only the user's settings are loaded. lanes.json says when the repository is trusted; without it, it is not.
mkrepo untrusted
rm -f "$STUB/result-a" "$STUB/exit-a"
l launch "$R" > /dev/null 2>&1
settle
nosettings="--setting-sources user --strict-mcp-config "
has "launch keeps the project hooks of an untrusted repository out of the lane (SEC-37)" "$nosettings" "$(tr '\n' ' ' < "$STUB/args-a")"
has "a lane of an untrusted repository keeps the lane settings (SEC-37)" '--settings {"outputStyle":"default"} ' "$(tr '\n' ' ' < "$STUB/args-a")"
expect "its git fetches no missing object (SEC-38)" "1/" "$(cat "$STUB/fetch-a")"
l resume "$R" a > /dev/null 2>&1
settle
has "resume keeps the project hooks of an untrusted repository out too (SEC-37)" "$nosettings" "$(tr '\n' ' ' < "$STUB/args-a")"
mkrepo trusted
sed 's/"max_turns": 50/"trusted": true, &/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
l launch "$R" > /dev/null 2>&1
expect "a run of a trusted repository launches (SEC-37)" 0 $?
settle
args=$(tr '\n' ' ' < "$STUB/args-a")
hasnt "a trusted repository's lanes keep its settings (SEC-37)" "--setting-sources" "$args"
hasnt "a trusted repository's lanes keep its MCP servers (SEC-37)" "--strict-mcp-config" "$args"
expect "a trusted repository's lanes may fetch (SEC-38)" "unset/unset" "$(cat "$STUB/fetch-a")"
mkrepo trustword
sed 's/"max_turns": 50/"trusted": "no", &/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
has "a trusted that is no boolean is refused (SEC-37)" "lanes.json: trusted is not true or false" "$(l launch "$R" 2>&1)"

# SEC-38: `programs` names every key of a repository's own git config that is not known to start nothing, and starts none.
# cfgrepo NAME: mkrepo without the two local keys it sets, which `programs` names.
cfgrepo() {
  mkrepo "$1"
  git -C "$repo" config --unset commit.gpgsign
  git -C "$repo" config --unset core.hooksPath
}
cfgrepo cfgprograms
expect "a repository whose git config names no program passes (SEC-38)" "none" "$(l programs "$repo" 2>&1)"
git -C "$repo" config filter.x.smudge "touch '$T/program-marker'; cat"
git -C "$repo" config filter.x.clean "touch '$T/program-marker'; cat"
git -C "$repo" config filter.y.process "touch $T/program-marker"
git -C "$repo" config hook.Planted.event post-checkout
git -C "$repo" config hook.Planted.command "touch $T/program-marker"
git -C "$repo" config merge.m.driver "touch $T/program-marker"
git -C "$repo" config core.fsmonitor "touch $T/program-marker"
printf '* filter=x merge=m\n' > "$repo/.git/info/attributes"
printf '[filter "users"]\n\tsmudge = users-own-tool\n' > "$T/users.gitconfig"
mkdir -p "$repo/sub"
out=$(GIT_CONFIG_GLOBAL="$T/users.gitconfig" l programs "$repo/sub" 2>&1)
expect "a git config that names programs stops with exit 1 (SEC-38)" 1 $?
has "a config-defined hook of an untrusted repository is named with its command (SEC-38)" "hook.Planted.command = touch $T/program-marker" "$out"
has "a smudge filter of an untrusted repository is named with its command (SEC-38)" "filter.x.smudge = touch '$T/program-marker'; cat" "$out"
has "its clean filter is named (SEC-38)" "filter.x.clean = " "$out"
has "its filter process is named (SEC-38)" "filter.y.process = " "$out"
has "its merge driver is named (SEC-38)" "merge.m.driver = " "$out"
has "its fsmonitor program is named (SEC-38)" "core.fsmonitor = " "$out"
hasnt "a filter of the user's own global config is not the repository's (SEC-38)" "users-own-tool" "$out"
[ ! -e "$T/program-marker" ] && ok "naming the programs starts none (SEC-38)" || bad "a program of the git config ran while it was named"
git -C "$repo" config core.fsmonitor true
hasnt "the built-in fsmonitor is no program (SEC-38)" "core.fsmonitor" "$(l programs "$repo" 2>&1)"
# An include whose condition holds only in a linked worktree hides its programs from a read in the main checkout.
mkrepo cfginclude
printf '[filter "x"]\n\tsmudge = "touch %s; cat"\n' "'$T/include-marker'" > "$repo/.git/extra.cfg"
git -C "$repo" config 'includeIf.gitdir:**/.git/worktrees/**.path' extra.cfg
printf '* filter=x\n' > "$repo/.git/info/attributes"
out=$(l programs "$repo" 2>&1)
expect "a conditional include stops with exit 1 (SEC-38)" 1 $?
has "the conditional include is named with its file (SEC-38)" "includeif.gitdir:**/.git/worktrees/**.path = extra.cfg" "$out"
[ ! -e "$T/include-marker" ] && ok "naming the include starts nothing (SEC-38)" || bad "the included filter ran while the include was named"
git -C "$repo" worktree add -q "$repo/.worktrees/probe" -b probe > /dev/null 2>&1
[ -e "$T/include-marker" ] && ok "worktree add does run the hidden filter, so the include must be named (SEC-38)" || bad "the fixture's include hides no filter that worktree add runs"
cfgrepo cfgonbranch
printf '[filter "x"]\n\tsmudge = "touch %s; cat"\n' "'$T/onbranch-marker'" > "$repo/.git/extra.cfg"
git -C "$repo" config 'includeIf.onbranch:lanes/.path' extra.cfg
printf '* filter=x\n' > "$repo/.git/info/attributes"
expect "an include for the lane branches is named (SEC-38)" "includeif.onbranch:lanes/.path = extra.cfg" "$(l programs "$repo" 2>&1)"
[ ! -e "$T/onbranch-marker" ] && ok "naming the branch include starts nothing (SEC-38)" || bad "the included filter ran while the branch include was named"
# A gitlink directory with its own .git has a config of its own, which `git status` in the outer repository obeys.
cfgrepo cfgnested
mkdir -p "$repo/dep"
git -C "$repo/dep" init -q
git -C "$repo/dep" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m dep
git -C "$repo" add dep 2> /dev/null
git -C "$repo/dep" config core.fsmonitor "touch '$T/nested-marker'; false"
out=$(l programs "$repo" 2>&1)
expect "a nested repository stops with exit 1 (SEC-38)" 1 $?
expect "a nested repository is named (SEC-38)" "nested repository: dep" "$out"
[ ! -e "$T/nested-marker" ] && ok "naming a nested repository starts nothing (SEC-38)" || bad "the nested repository's program ran while it was named"
git -C "$repo" status > /dev/null 2>&1
[ -e "$T/nested-marker" ] && ok "git status does run the nested program, so the directory must be named (SEC-38)" || bad "the fixture's nested config names no program that git status runs"
mv "$repo/dep/.git" "$T/dep-git"
expect "a gitlink directory without a .git is no finding (SEC-38)" "none" "$(l programs "$repo" 2>&1)"
cfgrepo cfgplaininclude
printf '[user]\n\tname = x\n' > "$repo/.git/extra.cfg"
git -C "$repo" config include.path extra.cfg
expect "a plain include is named on its own (SEC-38)" "include.path = extra.cfg" "$(l programs "$repo" 2>&1)"
# Keys beyond hook, filter and merge, set one at a time: each that is not known to start nothing is named.
cfgrepo cfgkeys
keyprog() { # keyprog <name of the key as git prints it> <value>
  git config -f "$repo/.git/config" -- "$1" "$2"
  expect "$1 = $2 is named (SEC-38)" "$1 = $2" "$(l programs "$repo" 2>&1)"
  git config -f "$repo/.git/config" --unset "$1"
}
for k in gpg.ssh.defaultkeycommand core.sshcommand core.gitproxy core.pager core.editor sequence.editor pager.log \
  credential.helper credential.https://example.com.helper remote.origin.uploadpack remote.origin.receivepack \
  remote.origin.vcs diff.external diff.d.textconv diff.d.command gpg.program \
  core.askpass trailer.t.command trailer.t.cmd protocol.allow protocol.ext.allow core.alternaterefscommand \
  gc.recentobjectshook core.hookspath core.worktree alias.st no.suchkey core.fsmonitor core.untrackedcache \
  submodule.s.branch xcore.bare core.bare.x; do
  keyprog "$k" planted-tool
done
keyprog core.bare true
keyprog pager.log false
keyprog commit.gpgsign false
for u in ../other /srv/other.git file:///srv/other.git -planted-tool https::planted-tool ssh://-oProxyCommand=planted-tool/x; do
  keyprog remote.origin.url "$u"
  keyprog remote.origin.pushurl "$u"
  keyprog submodule.s.url "$u"
done
keyprog branch.main.remote ../other
keyprog alias.st '!planted-tool'
keyprog submodule.s.update '!planted-tool'
keyprog remote.origin.url 'ext::planted-tool %S'
keyprog submodule.s.url 'ext::planted-tool %S'
keyprog 'url.ext::planted-tool .insteadof' 'https://example.com/'
# A key with no value is true, so a bare `bare` is named; the value of a header and a url's login stay out of the output.
printf '[core]\n\tbare\n' >> "$repo/.git/config"
has "a core.bare without a value is named (SEC-38)" "core.bare = " "$(l programs "$repo" 2>&1)"
cfgrepo cfgsecrets
git -C "$repo" config http.https://example.com/.extraheader 'Authorization: planted-value'
git -C "$repo" config remote.origin.url http://user:planted-value@example.com/x.git
out=$(l programs "$repo" 2>&1)
has "a header is named (SEC-38)" "http.https://example.com/.extraheader = ***" "$out"
has "an http url is named (SEC-38)" "remote.origin.url = http://***@example.com/x.git" "$out"
hasnt "a header or login value is not printed (SEC-38)" "planted-value" "$out"
cfgrepo cfgurls
for u in https://example.com/x.git ssh://git@example.com:22/x.git git://example.com/x.git git@example.com:o/x.git; do
  for k in remote.origin.url remote.origin.pushurl submodule.s.url; do git -C "$repo" config "$k" "$u"; done
  expect "the network url $u is no finding (SEC-38)" "none" "$(l programs "$repo" 2>&1)"
done
# git gives a remote's name to `git fetch` as an argument, and reads a name without a url as a path.
cfgrepo cfgremotes
git -C "$repo" config remote.origin.url https://example.com/o/x.git
optname='--upload-pack=planted-tool;'
for k in promisor url fetch; do
  v=true
  [ "$k" = url ] && v=https://example.com/o/y.git
  git -C "$repo" config "remote.$optname.url" https://example.com/o/y.git
  git -C "$repo" config "remote.$optname.$k" "$v"
  has "a remote name that reads as an option is named by its $k (SEC-38)" "remote.$optname.$k = $v" "$(l programs "$repo" 2>&1)"
  git -C "$repo" config --remove-section "remote.$optname"
done
keyprog extensions.partialclone --upload-pack=planted-tool
keyprog extensions.partialclone nosuchremote
git -C "$repo" config extensions.partialclone origin
git -C "$repo" config remote.origin.promisor true
git -C "$repo" config remote.origin.partialclonefilter blob:none
git -C "$repo" config remote.my-fork.v2.url git@example.com:o/x.git
git -C "$repo" config remote.my-fork.v2.fetch '+refs/heads/*:refs/remotes/my-fork.v2/*'
expect "an ordinary partial clone with a second remote is no finding (SEC-38)" "none" "$(l programs "$repo" 2>&1)"
cfgrepo cfgnourl
for k in fetch promisor tagopt prune partialclonefilter; do keyprog "remote.origin.$k" x; done
expect "a repository without a remote is no finding (SEC-38)" "none" "$(l programs "$repo" 2>&1)"
for d in origin origin.git; do
  git init -q --bare "$repo/$d"
  out=$(l programs "$repo" 2>&1)
  expect "a $d directory git would push to stops with exit 1 (SEC-38)" 1 $?
  expect "a $d directory git would push to is named (SEC-38)" "remote without a url: origin, read as the path $d" "$out"
  git -C "$repo" config remote.origin.url https://example.com/o/x.git
  expect "a $d directory beside an origin with a url is no finding (SEC-38)" "none" "$(l programs "$repo" 2>&1)"
  git -C "$repo" config --remove-section remote.origin
  mv "$repo/$d" "$T/planted-$d"
done
# Names git reads and prints with a carriage return or outside UTF-8.
cfgrepo cfgbytes
printf '[hook "a\rb"]\n\tevent = post-checkout\n\tcommand = planted-tool\n' >> "$repo/.git/config"
has "a hook whose name holds a carriage return is named (SEC-38)" "hook.a b.command = planted-tool" "$(l programs "$repo" 2>&1)"
cfgrepo cfgcrlink
crdir=$(printf 'dep\rx')
mkdir -p "$repo/$crdir"
git -C "$repo/$crdir" init -q
git -C "$repo/$crdir" commit -q --allow-empty -m dep
git -C "$repo" add "$crdir" 2> /dev/null
expect "a nested repository whose name holds a carriage return is named (SEC-38)" "nested repository: dep x" "$(l programs "$repo" 2>&1)"
cfgrepo cfglatin
blob=$(git -C "$repo" rev-parse HEAD:f.txt)
printf '100644 %s\tcaf\351.txt\0' "$blob" | git -C "$repo" update-index -z --index-info
expect "a file name outside UTF-8 in the index is no crash (SEC-38)" "none" "$(l programs "$repo" 2>&1)"
# Hook files: git runs an executable one unless it is a sample.
cfgrepo cfghooks
mkdir -p "$repo/.git/hooks"
printf '#!/bin/sh\ntouch "%s"\n' "$T/hookfile-marker" > "$repo/.git/hooks/post-index-change"
expect "a hook file without the executable bit is no finding (SEC-38)" "none" "$(l programs "$repo" 2>&1)"
chmod +x "$repo/.git/hooks/post-index-change"
out=$(l programs "$repo" 2>&1)
expect "an executable hook file stops with exit 1 (SEC-38)" 1 $?
expect "an executable hook file is named (SEC-38)" "hook file: .git/hooks/post-index-change" "$out"
[ ! -e "$T/hookfile-marker" ] && ok "naming the hook file starts nothing (SEC-38)" || bad "the hook file ran while it was named"
git -C "$repo" worktree add -q "$repo/.worktrees/probe" -b probe > /dev/null 2>&1
expect "the hook file is named from a linked worktree too (SEC-38)" "hook file: ../../.git/hooks/post-index-change" "$(l programs "$repo/.worktrees/probe" 2>&1)"
# A submodule's git directory below .git/modules holds a config, also with no work tree; `programs` reads it by its path.
cfgrepo cfgmodules
git init -q "$T/modsrc"
mkdir -p "$repo/.git/modules/group"
mv "$T/modsrc/.git" "$repo/.git/modules/group/dep"
expect "a git directory below .git/modules is named (SEC-38)" "nested repository: .git/modules/group/dep" "$(l programs "$repo" 2>&1)"
expect "a git directory given by its path is read itself (SEC-38)" "none" "$(l programs "$repo/.git/modules/group/dep" 2>&1)"
git -C "$repo" config -f "$repo/.git/modules/group/dep/config" core.alternateRefsCommand planted-tool
expect "its own config is what is named (SEC-38)" "core.alternaterefscommand = planted-tool" "$(l programs "$repo/.git/modules/group/dep" 2>&1)"
# What an ordinary clone holds is no finding.
cfgrepo cfgsource
git clone -q "$repo" "$T/cfgclone" 2> /dev/null
git -C "$T/cfgclone" config remote.origin.url https://example.com/o/x.git
out=$(l programs "$T/cfgclone" 2>&1)
expect "a fresh clone exits 0 (SEC-38)" 0 $?
expect "a fresh clone is no finding (SEC-38)" "none" "$out"
git -C "$T/cfgclone" worktree add -q --track -b topic "$T/cfgclone-wt" origin/main > /dev/null 2>&1
expect "the clone has a tracked branch in a worktree" origin "$(git -C "$T/cfgclone" config branch.topic.remote)"
for d in cfgclone cfgclone-wt; do
  out=$(l programs "$T/$d" 2>&1)
  expect "a clone with a worktree exits 0, read in $d (SEC-38)" 0 $?
  expect "a clone with a worktree is no finding, read in $d (SEC-38)" "none" "$out"
done
git -C "$T/cfgclone" config lfs.repositoryformatversion 0
out=$(l programs "$T/cfgclone" 2>&1)
expect "a clone git-lfs marked exits 0 (SEC-38)" 0 $?
expect "a clone git-lfs marked is no finding (SEC-38)" "none" "$out"
# A partial clone fetches a missing object through a command its config names: lanes.py's git may not fetch.
mkdir -p "$T/envgit"
printf '#!/bin/sh\necho "${GIT_NO_LAZY_FETCH-unset}/${GIT_ALLOW_PROTOCOL-unset}"\n' > "$T/envgit/git"
chmod +x "$T/envgit/git"
cat > "$T/envgit.py" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.git(".", "status")[1].strip(), m.git_bytes(".", 99, "show")[1].decode().strip())
PY
expect "lanes.py's git fetches no missing object (SEC-38)" "1/ 1/" "$(PATH="$T/envgit:$PATH" "$py" -I "$T/envgit.py" "$lanes" 2>&1)"

# LANES-28: a run behind the user's own link, from a linked worktree to the main checkout's docs/plans: the refusal names the
# real path, which works. A link git tracks is refused the same way.
mkrepo ownlink
git -C "$repo" worktree add -q "$T/ownlink-wt" -b ownlink "$base"
mkdir -p "$T/ownlink-wt/docs"
ln -s "$repo/docs/plans" "$T/ownlink-wt/docs/plans"
err=$(l clean "$T/ownlink-wt/docs/plans/lanes/run" 2>&1)
expect "a run behind the user's own link is refused (LANES-28)" 1 $?
has "the refusal names the real path of a run behind the user's own link (LANES-28)" "if you made the link, name the run by its real path: $R" "$err"
l clean "$R" > /dev/null 2>&1
expect "the real path it names is accepted (LANES-28)" 0 $?
git -C "$T/ownlink-wt" add -f docs/plans
l clean "$T/ownlink-wt/docs/plans/lanes/run" > /dev/null 2>&1
expect "a run behind a link git tracks is still refused (LANES-28)" 1 $?
# The hashes of the launch files are of their bytes: no filter of the repository runs on them.
mkrepo hashfilter
git -C "$repo" config filter.y.clean "touch '$T/filter-marker'; cat"
printf '* filter=y\n' > "$repo/.git/info/attributes"
l launch "$R" > /dev/null 2>&1
expect "launch with a clean filter on every path exits 0" 0 $?
[ ! -e "$T/filter-marker" ] && ok "launch hashes without filters" || bad "a clean filter ran while launch hashed"
settle
out=$(python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print("changed", m.changed_files(sys.argv[2], sys.argv[3]))' "$lanes" "$R" "$repo" 2>&1)
expect "the hashes of the launch files still match" "changed []" "$out"
[ ! -e "$T/filter-marker" ] && ok "the launch files are checked without filters" || bad "a clean filter ran while lanes.py checked the hashes"

# LANES-11: another lane's prompt changing blocks neither the lane's resume nor its place in Status's list.
mkrepo otherprompt
l launch "$R" > /dev/null 2>&1
settle
printf 'one more task\n' >> "$R/prompt-b.md"
out=$(l status "$R")
has "editing prompt-b.md leaves a resumable (LANES-11)" "Resumable: a" "$out"
hasnt "editing prompt-b.md does not make b resumable (LANES-11)" "Resumable: a, b" "$out"
l resume "$R" a > /dev/null 2>&1
expect "editing prompt-b.md does not block resume a (LANES-11)" 0 $?
settle
err=$(l resume "$R" b 2>&1)
expect "resume b is refused after its own prompt changed (LANES-11)" 1 $?
has "the refusal names prompt-b.md (LANES-11)" "prompt-b.md" "$err"
hasnt "the refusal for b does not name another lane's file (LANES-11)" "prompt-a.md" "$err"

# LANES-14: a BLOCKED or REVIEW lane resumes only with --unblocked, which the skill passes after the user's yes; DONE stays final.
mkrepo unblock
l launch "$R" > /dev/null 2>&1
settle
mkdir -p "$repo/.worktrees/run/a/docs/plans/lanes/run" "$repo/.worktrees/run/b/docs/plans/lanes/run"
printf 'BLOCKED\n\nneeds a secret\n' > "$repo/.worktrees/run/a/docs/plans/lanes/run/REPORT-a.md"
printf 'DONE\n' > "$repo/.worktrees/run/b/docs/plans/lanes/run/REPORT-b.md"
err=$(l resume "$R" a 2>&1)
expect "resume of a BLOCKED lane without the flag is refused (LANES-14)" 1 $?
has "the refusal names the flag (LANES-14)" "--unblocked" "$err"
err=$(l resume "$R" b --unblocked 2>&1)
expect "resume of a DONE lane is refused also with the flag (LANES-14)" 1 $?
has "the refusal says DONE is final (LANES-14)" "b has a final report" "$err"
l resume "$R" a --unblocked > /dev/null 2>&1
expect "a BLOCKED lane resumes with --unblocked (LANES-14)" 0 $?
settle
expect "the resumed BLOCKED lane has a second pids.txt line (LANES-14)" 2 "$(grep -c '^a ' "$R/pids.txt")"
# LANES-31: the resumed lane is told that the block was lifted, and its old report no longer speaks for it.
has "the lane is told that the block was lifted (LANES-31)" "the block was lifted" "$(cat "$STUB/stdin-a")"
has "the lane is told where its old report is (LANES-31)" "REPORT-a.unblocked-1.md" "$(cat "$STUB/stdin-a")"
expect "the old report is kept under that name (LANES-31)" "BLOCKED" \
  "$(head -1 "$repo/.worktrees/run/a/docs/plans/lanes/run/REPORT-a.unblocked-1.md" 2>/dev/null)"
out=$(l status "$R")
hasnt "status no longer shows the old block (LANES-31)" "BLOCKED" "$out"
has "a lane cut off again after it is resumable without the flag (LANES-31)" "Resumable: a" "$out"
l resume "$R" a > /dev/null 2>&1
expect "it resumes without the flag (LANES-31)" 0 $?
settle
hasnt "an ordinary resume claims no lifted block (LANES-31)" "the block was lifted" "$(cat "$STUB/stdin-a")"
printf 'REVIEW\n' > "$repo/.worktrees/run/a/docs/plans/lanes/run/REPORT-a.md"
l resume "$R" a > /dev/null 2>&1
expect "a REVIEW lane without the flag is refused (LANES-14)" 1 $?
l resume "$R" a --unblocked > /dev/null 2>&1
expect "a REVIEW lane resumes with --unblocked (LANES-14)" 0 $?
settle
l resume "$R" a --bogus > /dev/null 2>&1
expect "an unknown resume flag is a usage error (LANES-14)" 2 $?
printf 'BLOCKED: need a decision\n' > "$repo/.worktrees/run/a/docs/plans/lanes/run/REPORT-a.md"
err=$(l resume "$R" a 2>&1)
expect "resume of a lane whose first line is 'BLOCKED: need a decision' is refused without the flag (review)" 1 $?
has "that refusal names the flag (review)" "--unblocked" "$err"
l resume "$R" a --unblocked > /dev/null 2>&1
expect "that lane resumes with --unblocked (review)" 0 $?
settle

# status, resume and clean read one answer to "can this lane be resumed".
mkrepo resumestate
l launch "$R" > /dev/null 2>&1
settle
mkdir -p "$repo/.worktrees/run/a/docs/plans/lanes/run" "$repo/.worktrees/run/b/docs/plans/lanes/run"
printf 'BLOCKED: need a key\n' > "$repo/.worktrees/run/a/docs/plans/lanes/run/REPORT-a.md"
printf 'BLOCKED\n' > "$repo/.worktrees/run/b/docs/plans/lanes/run/REPORT-b.md"
expect "status lists no BLOCKED lane as resumable, also not 'BLOCKED: need a key'" "Resumable: none" \
  "$(l status "$R" | grep -o 'Resumable: .*')"
out=$(l clean "$R")
has "clean warns that a 'BLOCKED: need a key' lane can still be resumed" "lanes/run/a has no commit past the base: deleted; the lane could still be resumed with --unblocked, removing it ends it" "$out"
has "clean warns that a BLOCKED lane can still be resumed" "lanes/run/b has no commit past the base: deleted; the lane could still be resumed with --unblocked, removing it ends it" "$out"
printf 'REVIEW\n' > "$repo/.worktrees/run/b/docs/plans/lanes/run/REPORT-b.md"
has "clean warns that a REVIEW lane can still be resumed" "lanes/run/b has no commit past the base: deleted; the lane could still be resumed with --unblocked" "$(l clean "$R")"
printf 'CONTINUING\n' > "$repo/.worktrees/run/a/docs/plans/lanes/run/REPORT-a.md"
has "clean warns about a CONTINUING lane without the flag" "lanes/run/a has no commit past the base: deleted; the lane could still be resumed, removing it ends it" "$(l clean "$R")"
rm "$R/hashes.txt"
expect "without hashes.txt, status lists no lane as resumable, as resume refuses" "Resumable: none" \
  "$(l status "$R" | grep -o 'Resumable: .*')"
hasnt "without hashes.txt, clean promises no resume" "could still be resumed" "$(l clean "$R")"

mkrepo dupname
sed 's/"name": "b"/"name": "a"/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
l launch "$R" > /dev/null 2>&1
expect "two lanes with one name are refused" 1 $?
[ ! -e "$R/pids.txt" ] && ok "nothing starts with a duplicate name" || bad "pids.txt written with a duplicate name"

mkrepo dotname
sed 's|"name": "b"|"name": "../x"|' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
l launch "$R" > /dev/null 2>&1
expect "a lane name that leaves .worktrees is refused" 1 $?
[ ! -e "$R/pids.txt" ] && ok "nothing starts with a path as a lane name" || bad "pids.txt written with a path as a lane name"

mkrepo dropout
sed 's|"drop_deny": \[".claude/\*\*"\]|"drop_deny": ["src/**"]|' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
has "the fixture names a path outside the deny list" '"drop_deny": ["src/**"]' "$(cat "$R/lanes.json")"
err=$(l launch "$R" 2>&1)
expect "a drop_deny path outside the deny list is refused" 1 $?
has "the refusal names drop_deny" "a: drop_deny names a path outside the deny list" "$err"
[ ! -e "$R/pids.txt" ] && ok "nothing starts with a foreign drop_deny path" || bad "pids.txt written with a foreign drop_deny path"

mkrepo dropgit
sed 's|"drop_deny": \[".claude/\*\*"\]|"drop_deny": [".git"]|' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
has "the fixture asks to drop .git" '"drop_deny": [".git"]' "$(cat "$R/lanes.json")"
err=$(l launch "$R" 2>&1)
expect "dropping the .git deny is refused" 1 $?
has "the refusal names drop_deny for .git" "a: drop_deny names a path outside the deny list" "$err"
[ ! -e "$R/pids.txt" ] && ok "nothing starts without the .git deny" || bad "pids.txt written without the .git deny"

mkrepo shortbase
sed 's/"base": "[0-9a-f]*"/"base": "abc1234"/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "a short commit id as base is refused" 1 $?
has "the refusal names base" "lanes.json: base is not a full commit id" "$err"
mkrepo namebase
sed 's/"base": "[0-9a-f]*"/"base": "main"/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "a branch name as base is refused" 1 $?
has "the refusal names base for a branch name" "lanes.json: base is not a full commit id" "$err"
[ ! -e "$R/pids.txt" ] && ok "nothing starts on a base that is no commit id" || bad "pids.txt written on a base that is no commit id"

mkrepo paren
sed 's/"fast_check": "sh check.sh", "allow"/"fast_check": "sh check.sh:*) Bash(curl", "allow"/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "a fast_check that closes its own rule is refused" 1 $?
has "the refusal names fast_check" "a: fast_check" "$err"

mkrepo gitallow
sed 's#"allow": \["Bash(node checks/a.mjs:\*)"\]#"allow": ["Bash(git diff:*)"]#' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "an allow entry that runs git is refused" 1 $?
has "the refusal names the git allow entry" "a: allow names a git command" "$err"
mkrepo gitcheck
sed 's/"fast_check": "sh check.sh", "allow"/"fast_check": "sh check.sh \&\& git diff --output=x", "allow"/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "a fast_check that runs git is refused" 1 $?
has "the refusal names the git fast_check" "a: fast_check runs git" "$err"
[ ! -e "$R/pids.txt" ] && ok "nothing starts with git in a lane's commands" || bad "pids.txt written with git in a lane's commands"
gitrule() { python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print("git" if m.GIT_RULE.search(sys.argv[2]) else "clean")' "$rules_py" "$1"; }
for c in '/usr/bin/git diff --output=x' 'Bash(/usr/bin/git diff:*)' "sh -c 'git diff --output=x'" 'sh -c "git log"' 'Bash(git diff:*)'; do
  expect "git is found in: $c" git "$(gitrule "$c")"
done
for c in 'pnpm lint' 'npm run gitleaks' 'make digit' 'node git-hooks.mjs' 'Bash(node checks/a.mjs:*)'; do
  expect "no git is found in: $c" clean "$(gitrule "$c")"
done

# --- status: the cost of a session whose latest result is a zero-cost crash, and a PID another process reused
mkrepo zerocost
rm -f "$STUB/result-a" "$STUB/exit-a" "$STUB/runs-a" "$STUB/runs-b"
l launch "$R" > /dev/null 2>&1
settle
idz=$(awk '$(1) == "a" { print $(3) }' "$R/pids.txt")
idy=$(awk '$(1) == "b" { print $(3) }' "$R/pids.txt")
has "the first run costs 0.25" '$0.25' "$(l status "$R" | grep '^| ⚠ a |')"
printf '{"type":"result","subtype":"error_during_execution","is_error":true,"session_id":"%s","errors":["crashed"],"total_cost_usd":0}\n' "$idz" > "$STUB/result-a"
echo 1 > "$STUB/exit-a"
l resume "$R" a > /dev/null 2>&1
settle
row=$(l status "$R" | grep '^| ⚠ a |')
has "the latest run of the lane is the crash" "finished EXIT=1" "$row"
has "a zero-cost crash result keeps the session's highest total" '$0.25' "$row"
hasnt "the zero of the latest result does not replace the total" '$0.00' "$row"
rm -f "$STUB/result-a" "$STUB/exit-a"
sleep 3600 &
reused=$!
busy="$busy $reused"
echo "b $reused $idy" >> "$R/pids.txt"
out=$(l status "$R")
has "a reused PID is not a running lane" "| finished " "$(printf '%s\n' "$out" | grep '^| ⚠ b |')"
has "status counts no lane as running on a reused PID" "0 running, 2 finished" "$out"
has "without ps, a reused PID is not a running lane" "0 running, 2 finished" "$(nops status "$R")"
kill "$reused" 2>/dev/null
wait "$reused" 2>/dev/null

# --- conflicts, on a run directory without lanes.json (one made before lanes.py)
mkrepo merge
rm "$R/lanes.json"
git -C "$repo" worktree add -q "$repo/.worktrees/run/c" -b lanes/run/c "$base"
printf 'from a\n' > "$repo/.worktrees/run/a/f.txt"
printf 'from b\n' > "$repo/.worktrees/run/b/f.txt"
printf 'from c\n' > "$repo/.worktrees/run/c/g.txt"
for lane in a b c; do
  commit "$repo/.worktrees/run/$lane" "lane $lane"
  mkdir -p "$repo/.worktrees/run/$lane/docs/plans/lanes/run"
  printf 'DONE\n' > "$repo/.worktrees/run/$lane/docs/plans/lanes/run/REPORT-$lane.md"
  sh -c 'exit 0' &
  pid=$!
  wait "$pid"
  echo "$lane $pid" >> "$R/pids.txt"
done
before=$(git -C "$repo" for-each-ref; git -C "$repo" status --porcelain; git -C "$repo/.worktrees/run/a" status --porcelain)
out=$(l conflicts "$R")
expect "conflicts exits 0" 0 $?
expect "conflicts names the file two lanes edit" "a b: f.txt" "$out"
after=$(git -C "$repo" for-each-ref; git -C "$repo" status --porcelain; git -C "$repo/.worktrees/run/a" status --porcelain)
expect "conflicts moves no ref and changes no file" "$before" "$after"
printf 'REVIEW\n' > "$repo/.worktrees/run/b/docs/plans/lanes/run/REPORT-b.md"
expect "conflicts prints nothing for disjoint lanes" "" "$(l conflicts "$R" 2>&1)"
has "status works without lanes.json" "| DONE |" "$(l status "$R" | grep '^| ⚠ a |')"

printf 'DONE\n' > "$repo/.worktrees/run/b/docs/plans/lanes/run/REPORT-b.md"
expect "with b finished again, the a b conflict is back" "a b: f.txt" "$(l conflicts "$R" 2>&1)"
# One process whose command line holds `claude -p`, so killing it leaves no child behind.
python3 -c 'import time; time.sleep(3600)' claude -p &
live=$!
busy="$busy $live"
echo "b $live" >> "$R/pids.txt"
has "the stand-in reads as a running lane" "| running " "$(l status "$R" | grep '^| b |')"
expect "conflicts leaves out a lane that is still running" "" "$(l conflicts "$R" 2>&1)"
has "without ps, the stand-in reads as a running lane" "| running " "$(nops status "$R" | grep '^| b |')"
kill "$live" 2>/dev/null
wait "$live" 2>/dev/null
expect "after it ends, the conflict is reported" "a b: f.txt" "$(l conflicts "$R" 2>&1)"

realgit=$(command -v git)
mkdir "$T/failgit"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = merge-tree ] && exit 2; done\nexec "%s" "$@"\n' "$realgit" > "$T/failgit/git"
chmod +x "$T/failgit/git"
err=$(PATH="$T/failgit:$PATH" python3 -I "$lanes" conflicts "$R" 2>&1 >/dev/null)
expect "a failing merge-tree exits 1" 1 $?
has "and names the pair and the exit code" "a b: git merge-tree failed (exit 2)" "$err"

mkdir "$T/oldgit"
# Only the version is old: every other call goes to the real git, which answers whether the run directory is tracked.
printf '#!/bin/sh\ncase " $* " in *" --version "*) echo "git version 2.30.1" ;; *) exec "%s" "$@" ;; esac\n' "$realgit" > "$T/oldgit/git"
chmod +x "$T/oldgit/git"
out=$(PATH="$T/oldgit:$PATH" python3 -I "$lanes" conflicts "$R")
expect "old git exits 0" 0 $?
has "old git skips the preview" "preview skipped" "$out"

has "status warns when hashes.txt is missing" "no hashes.txt in" "$(l status "$R")"
python3 -c 'import time; time.sleep(3600)' claude -p &
other=$!
busy="$busy $other"
echo "b $other 00000000-0000-4000-8000-000000000000" >> "$R/pids.txt"
has "a claude -p process of another session is not this lane" "| finished" "$(l status "$R" | grep -E '^\| (⚠ )?b \|')"
kill "$other" 2>/dev/null
wait "$other" 2>/dev/null
fi

if part rules; then
# --- allow and fast_check rules that would let a lane run any command, git included, or write outside its worktree
n=0
for rule in 'Bash' 'Bash(*)' 'Bash(sh:*)' 'Bash(env:*)' 'Bash(sh -c:*)' 'Bash(xargs:*)' 'Bash(python3 -c:*)' \
  'Write(//etc/**)' 'Edit(../main/**)' 'Write(~/.zshrc)' 'Bash(python3.12 -c x:*)' 'Bash(python3.12:*)' \
  'Bash(nodejs -e x:*)' 'Bash(pwsh -c x:*)' 'Bash(tclsh:*)' 'Bash(nix-shell:*)' 'Bash(find:*)' 'Bash(npx:*)' \
  'Bash(pnpm exec:*)' 'Bash(pnpm dlx:*)' 'Bash(npm:*)' 'Bash(awk:*)' 'Bash(python3 -m:*)' \
  'Bash(pnpm *:*)' 'Bash(npm *:*)' 'Bash(yarn *:*)' \
  'Bash(deno eval:*)' 'Bash(deno repl:*)' 'Bash(deno eval x:*)'; do
  n=$((n + 1))
  mkrepo "wide$n"
  sed "s#\"allow\": \[\"Bash(node checks/a.mjs:\*)\"\]#\"allow\": [\"$rule\"]#" "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
  err=$(l launch "$R" 2>&1)
  expect "allow $rule is refused" 1 $?
  has "the refusal names the allow entry $rule" "a: allow entry $rule" "$err"
  [ ! -e "$R/pids.txt" ] || bad "pids.txt written with allow $rule"
done
for check in 'env pnpm lint' 'sh -c pnpm' 'node -e x' 'bash'; do
  n=$((n + 1))
  mkrepo "wide$n"
  sed "s/\"fast_check\": \"sh check.sh\", \"allow\"/\"fast_check\": \"$check\", \"allow\"/" "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
  err=$(l launch "$R" 2>&1)
  expect "fast_check '$check' is refused" 1 $?
  has "the refusal names fast_check '$check'" "a: fast_check starts with a shell" "$err"
  has "the refusal names the way out for '$check'" "put the command in a script" "$err"
done
# Common test commands name a module, a test runner or a package, not a program text: they stay allowed.
rules() { python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print("refused" if m.opens_any_command(sys.argv[2]) else "allowed")' "$rules_py" "$1"; }
for c in 'python3 -m pytest' 'python -m pytest -q' 'node --test' 'npx eslint .' 'pnpm lint' 'pnpm exec jest' \
  'npm test' 'bun run test' 'sh check.sh' 'node checks/a.mjs' 'uv run pytest' 'make check' \
  'deno task test' 'deno test' 'pnpm test' 'npm run lint' 'pnpm --filter x exec jest' 'pnpm -r test' \
  'deno run main.ts' 'uv tool run pytest'; do
  expect "fast_check '$c' is allowed" allowed "$(rules "$c")"
done
# S6: a runner option or a letter case must not hide a runner, shell or wrapper that runs any command.
for c in 'deno run' 'deno run -A' 'deno task' 'deno x' 'pnpm -r exec' 'pnpm --filter x exec' 'npm --prefix . exec' \
  'pnpm -w dlx' 'yarn --cwd . dlx' 'uv tool run' 'corepack pnpm' 'Sh' '/bin/SH' 'BASH -c' 'Node' 'ENV' 'Xargs' \
  'npm -w x exec' 'Python3 -c x' 'RSCRIPT' \
  'deno run https://x.y/a.ts' 'deno run -A http://x.y/a.ts' 'deno run npm:pkg' 'deno run jsr:@s/p' 'deno x npm:pkg' \
  'deno task https://x.y/a.ts' 'deno run -A --allow-net x://y'; do
  expect "rule '$c' is refused" refused "$(rules "$c")"
done
# A build tool with no target runs whatever file the lane writes for it (`make -f x.mk`, `go run x.go`).
for c in 'make' 'make -f' 'gmake' 'just' 'just -f x' 'go' 'go run' 'go run -x' 'cargo' 'cargo +nightly run' \
  'gradle' './gradlew' 'mvn' './mvnw -q' 'docker' 'docker run' 'docker run --rm' 'docker exec' 'docker compose' \
  'docker compose run' 'docker compose -f x up' 'podman' 'podman run' 'npm run' 'pnpm run' 'yarn run' 'npm --prefix . run'; do
  expect "rule '$c' is refused: it names no target" refused "$(rules "$c")"
done
for c in 'make check' 'just lint' 'go test ./...' 'go run ./cmd/check' 'go vet' 'cargo test' 'cargo clippy' 'gradle test' \
  './gradlew check' 'mvn -q verify' 'mvn verify' 'docker compose run app' 'docker compose config' 'docker run alpine' \
  'npm run lint' 'pnpm run test:unit' 'yarn run build'; do
  expect "rule '$c' is allowed: it names a target" allowed "$(rules "$c")"
done
# Options that name no file to run may come before the target.
for c in 'mvn -B verify' 'mvn -q test' './mvnw -B -ntp verify' './gradlew --no-daemon test' 'make -C api test' 'make -C x build' \
  'make -j4 test' 'make -j 4 test' 'make -s -k check' 'cargo +nightly test' 'go -C svc test ./...' \
  'docker compose -f ci.yml run app pytest' 'npm run -w web lint' 'npm run --prefix web lint' 'pnpm run --filter web test' \
  'docker container ls'; do
  expect "rule '$c' is allowed: options before a named target" allowed "$(rules "$c")"
done
for c in 'make -C api' 'make -f x.mk test' 'make -C /tmp test' 'make -C ../main test' 'make -j4' 'make --eval=x test' \
  'mvn -f other.xml verify' './gradlew -I x.gradle test' 'cargo +nightly' 'go -C svc run' 'go -C svc' \
  'docker compose -f ci.yml' 'docker compose -f ci.yml run' 'docker compose -f /tmp/c.yml run app' 'docker container' \
  'docker container run' 'docker container exec' 'podman container run --rm' 'podman container exec' \
  'npm run -w web' 'npm run --prefix web' 'pnpm run --filter web' 'yarn run --prefix web' 'npm run -w web --silent'; do
  expect "rule '$c' is refused: nothing safe names a target" refused "$(rules "$c")"
done
# A runner with only options and their values names no subcommand or script: its rule is open to any.
for c in 'npm -w web' 'npm --prefix web' 'npm --workspace=web' 'pnpm -r' 'pnpm --filter web' 'pnpm -C web' 'pnpm -w' \
  'yarn --cwd web' 'yarn workspace web' 'uv --directory x' 'poetry -C x' 'uv tool' 'npm run --loglevel silent' \
  'npm --loglevel silent' 'pnpm run --reporter silent'; do
  expect "rule '$c' is refused: options name no target" refused "$(rules "$c")"
done
for c in 'npm run test' 'pnpm --filter web test' 'pnpm -w test' 'pnpm --silent test' 'yarn --cwd web build' \
  'yarn workspace web test' 'npm run --silent test' 'npm run --loglevel=silent test' 'uv -q run pytest' 'poetry -C x run pytest' \
  'uv tool list'; do
  expect "rule '$c' is allowed: a target follows its options" allowed "$(rules "$c")"
done
# Without the screen (resume, integrate) a rule or fast_check that is bare Bash is still refused.
unscreened() { python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes_rules", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
why = m.command_problems("a", sys.argv[2], sys.argv[3], False) if sys.argv[2] in ("fast_check", "check") else m.rule_problem(sys.argv[3], False)
print("refused" if why else "allowed")' "$rules_py" "$1" "$2"; }
for rule in 'Bash(*)' 'Bash(:*)' 'Bash(**)' 'Bash( *)' 'Bash(*:*)'; do
  expect "without the screen allow '$rule' is refused" refused "$(unscreened allow "$rule")"
done
for c in '*' ':*'; do
  expect "without the screen fast_check '$c' is refused" refused "$(unscreened fast_check "$c")"
done
expect "without the screen a named prefix stays allowed" allowed "$(unscreened allow 'Bash(docker container run:*)')"
# LANES-02: a runner followed by a shell or code flag, a `*` word, and runners and wrappers that run any command.
for c in 'pnpm exec sh' 'npm exec -- sh' 'bun x sh' 'uv run bash -c' 'uv run python -c' 'pnpm exec node -e' \
  'pnpm exec bash' 'yarn dlx sh' 'uv run -- sh' 'pnpm --filter x exec sh' 'pipx run sh' 'uv tool run sh' 'uv run node -e' \
  'deno run -A *' 'pnpm dlx *' 'npm exec *' 'uv run *' 'bun run *' 'sh check.sh *' 'pnpm test *' 'pytest src/*' \
  'poetry run' 'pipenv run' 'bundle exec' 'mise x' 'mise exec' 'direnv exec . sh' 'direnv exec . pytest' 'nix develop -c' \
  'nix run' 'caffeinate -i sh' 'caffeinate' 'arch -arm64 sh' 'stdbuf -o0 sh' 'poetry run python -c' 'bundle exec ruby -e' \
  'pipenv run bash' 'mise x -- sh' 'nix develop -c sh'; do
  expect "rule '$c' is refused (LANES-02)" refused "$(rules "$c")"
done
for c in 'pnpm test' 'deno test' 'uv run pytest' 'poetry run pytest' 'pipenv run pytest' 'bundle exec rspec' 'mise x -- pytest' \
  'nix develop -c pytest' 'bun run test' 'pnpm exec jest' 'npm exec -- jest' 'uv run python -m pytest' 'pnpm exec node --test'; do
  expect "rule '$c' stays allowed (LANES-02)" allowed "$(rules "$c")"
done
# LANES-02: an option's value must not hide the program, quotes and backslashes join a word, unlisted launchers run any command.
for c in 'uv run --directory x sh' 'uv run --with x python -c' 'uv run --python 3.12 sh' 'npm exec -p x sh' 'poetry run -C x sh' \
  'mise x node@20 -- sh' 'nix develop .#x -c sh' 'nix run nixpkgs#bash' 'npm exec -c echo' 'pnpm exec -c echo' 'bun exec' \
  "s''h -c" 's""h -c' '\sh -c' "pnpm exec s''h" 'cross-env A=1 sh' 'cross-env' 'concurrently sh' 'nodemon --exec sh' 'watchexec sh' \
  'dotenv -- sh' 'op run -- sh' 'xvfb-run sh' 'tsx -e x' 'ts-node -e x' 'zx' 'expect -c x' 'ssh host sh' 'source x.sh' '. x.sh' \
  'npm exec --call echo' 'pnpm dlx --shell-mode echo' 'uv run --with x -- sh'; do
  expect "rule '$c' is refused (LANES-02 screen bypass)" refused "$(rules "$c")"
done
for c in 'pnpm test' 'deno test' 'uv run pytest' 'poetry run pytest' 'pipenv run pytest' 'bundle exec rspec' 'npm run build' \
  'uv run --with x pytest' 'uv run --python 3.12 pytest' 'npm exec -p x jest' 'nix develop .#x -c pytest' 'mise x node@20 -- pytest' \
  'pnpm exec jest -c jest.config.js' 'tsx script.ts' 'ts-node script.ts' 'zx script.mjs' 'uv run pytest -k python'; do
  expect "rule '$c' stays allowed (LANES-02 screen bypass)" allowed "$(rules "$c")"
done
n=100
for rule in 'Bash(pnpm exec sh:*)' 'Bash(npm exec -- sh:*)' 'Bash(bun x sh:*)' 'Bash(uv run bash -c:*)' 'Bash(uv run python -c:*)' \
  'Bash(pnpm exec node -e:*)' 'Bash(deno run -A *)' 'Bash(pnpm dlx *)' 'Bash(npm exec *)' 'Bash(uv run *)' 'Bash(bun run *)' \
  'Bash(poetry run:*)' 'Bash(pipenv run:*)' 'Bash(bundle exec:*)' 'Bash(mise x:*)' 'Bash(direnv exec . sh:*)' \
  'Bash(nix develop -c:*)' 'Bash(caffeinate -i sh:*)' 'Bash(arch -arm64 sh:*)' 'Bash(stdbuf -o0 sh:*)'; do
  n=$((n + 1))
  mkrepo "wide$n"
  sed "s#\"allow\": \[\"Bash(node checks/a.mjs:\*)\"\]#\"allow\": [\"$rule\"]#" "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
  err=$(l launch "$R" 2>&1)
  expect "allow $rule is refused" 1 $?
  has "the refusal names the allow entry $rule" "a: allow entry $rule" "$err"
  [ ! -e "$R/pids.txt" ] || bad "pids.txt written with allow $rule"
done
for rule in 'Bash(pnpm test:*)' 'Bash(deno test:*)' 'Bash(uv run pytest:*)'; do
  n=$((n + 1))
  mkrepo "wide$n"
  sed "s#\"allow\": \[\"Bash(node checks/a.mjs:\*)\"\]#\"allow\": [\"$rule\"]#" "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
  err=$(l launch "$R" 2>&1)
  hasnt "allow $rule is not refused (LANES-02)" "allow entry" "$err"
done
mkrepo nul
sed 's/"fast_check": "sh check.sh", "allow"/"fast_check": "sh check.sh\\u0000x", "allow"/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "a NUL byte in fast_check is refused" 1 $?
has "the refusal names the control character" "control characters" "$err"
[ ! -e "$R/pids.txt" ] && ok "nothing starts with a NUL byte" || bad "pids.txt written with a NUL byte"

# LANES-06: the check runs without a shell, so an operator would reach the first command as an argument.
cmdprob() { python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print("refused" if m.command_problems("l", sys.argv[2], sys.argv[3]) else "allowed")' "$rules_py" "$1" "$2"; }
for key in check fast_check; do
  for c in 'node a.js && node b.js' 'node a.js || node b.js' 'node a.js | cat' 'node a.js ; node b.js' 'node a.js;' \
    'node a.js > out' 'node a.js >> out' 'node a.js < in' 'node a.js &' 'node a.js&&node b.js'; do
    expect "$key '$c' is refused (LANES-06)" refused "$(cmdprob "$key" "$c")"
  done
  expect "$key 'node a.js --test' stays allowed (LANES-06)" allowed "$(cmdprob "$key" 'node a.js --test')"
  expect "$key 'pnpm test a#;id' is refused: a mid-word # is no comment (review)" refused "$(cmdprob "$key" 'pnpm test a#;id')"
done
cmdmsg() { python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(" ".join(m.command_problems("l", sys.argv[2], sys.argv[3])))' "$rules_py" "$1" "$2"; }
has "the check refusal says it runs no second command (LANES-06)" "runs no second command" "$(cmdmsg check 'node a.js && node b.js')"
msg=$(cmdmsg fast_check 'node a.js && node b.js')
hasnt "the fast_check refusal does not claim it runs no second command (LANES-06)" "runs no second command" "$msg"
has "the fast_check refusal says the rule would cover a second command (LANES-06)" "Bash rule cover a second command" "$msg"

# LANES-30: integrate runs the check's words without a shell, so nothing sets a variable or expands a glob.
for c in 'CI=true pnpm test' 'A=1 B=2 sh check.sh' 'sh checks/*.sh' 'pytest tests/test_?.py' \
  'grep -q "a*" src/*.ts'; do
  expect "check '$c' is refused: it needs a shell (LANES-30)" refused "$(cmdprob check "$c")"
done
for c in "node --test '**/*.test.js'" 'node --test "a?.js"' 'grep -q a\*b f.txt' 'sh -c "sh checks/*.sh"' 'pnpm test --grep=x' '[ -f dist/x.js ]' 'pnpm vitest run app/[id]/page.test.tsx' \
  "grep -q \"it's *\" f.txt"; do
  expect "check '$c' stays allowed: no shell is needed (LANES-30)" allowed "$(cmdprob check "$c")"
done
has "the refusal names the way out (LANES-30)" "put the command in a script" "$(cmdmsg check 'CI=true pnpm test')"
has "the glob refusal says that quoting works (LANES-30)" "quote the glob" "$(cmdmsg check 'node --test **/*.test.js')"
expect "without the screen a launched run's glob check is left to integrate (LANES-30)" allowed "$(unscreened check 'sh checks/*.sh')"

# The rule on commands that run anything covers what a lane is granted: integrate runs `check` itself, no lane does.
for c in 'make -f ci.mk test' 'sh -c true' 'env A=1 pytest'; do
  expect "check '$c' is allowed: no lane is granted it" allowed "$(cmdprob check "$c")"
  expect "fast_check '$c' is refused" refused "$(cmdprob fast_check "$c")"
done
expect "a check that runs git is still refused" refused "$(cmdprob check 'sh -c "git log"')"

# The script's directory is searched last, so a file beside it cannot stand in for a standard module (`ctypes.py`).
expect "lanes.py adds its directory after the standard library" "False True" "$(python3 -I -c 'import os, runpy, sys
runpy.run_path(sys.argv[1])
here = os.path.dirname(sys.argv[1])
print(sys.path[0] == here, here in sys.path)' "$lanes" 2>&1)"

# LANES-08: a mutating git call has a limit of its own and a timeout names the operation and the path. A stub git sleeps
# 2 s on `worktree` and `rev-parse`; the read limit is 1 s and the write limit 6 s.
mkdir -p "$T/slowgit" "$T/slowdir"
printf '#!/bin/sh\nfor a in "$@"; do case $a in worktree | rev-parse) sleep 2; exit 0 ;; esac; done\nexit 0\n' > "$T/slowgit/git"
chmod +x "$T/slowgit/git"
cat > "$T/slowgit.py" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.READ_TIMEOUT, m.WRITE_TIMEOUT = 1, 6
print("write", m.git(sys.argv[2], "worktree", "add", "x")[0])
print("read", m.git(sys.argv[2], "rev-parse", "HEAD")[0])
PY
out=$(PATH="$T/slowgit:$PATH" python3 -I "$T/slowgit.py" "$lanes" "$T/slowdir" 2>"$T/slowgit.err")
has "a mutating git call is not held to the read limit (LANES-08)" "write 0" "$out"
has "a read that outlives its limit fails (LANES-08)" "read -1" "$out"
has "a timeout names the operation (LANES-08)" "git rev-parse HEAD timed out after 1 s in $T/slowdir" "$(cat "$T/slowgit.err")"
hasnt "a call within its limit prints no timeout (LANES-08)" "worktree" "$(cat "$T/slowgit.err")"
expect "the write limit is longer than the read limit's 60 s (LANES-08)" 1 "$(python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(int(m.WRITE_TIMEOUT > 60 and m.READ_TIMEOUT == 60))' "$lanes")"

# LANES-09: a check's own process group is killed, after a timeout and after a normal exit that left a child behind.
cat > "$T/runcheck.py" <<'PY'
import importlib.util, os, sys, time
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
root, script, mode = sys.argv[2], sys.argv[3], sys.argv[4]
m.CHECK_TIMEOUT = 1
os.makedirs(os.path.join(root, "r"), exist_ok=True)
os.makedirs(m.tree_of(root, os.path.join(root, "r"), "a"), exist_ok=True)
print("result", m.run_check(os.path.join(root, "r"), root, {"name": "a", "check": "sh " + script}))
pid = int(open(os.path.join(root, "grandchild.pid")).read())
for _ in range(50):
    try:
        os.kill(pid, 0)
    except OSError:
        print("grandchild gone")
        break
    time.sleep(0.1)
else:
    os.kill(pid, 9)
    print("grandchild alive")
PY
mkdir -p "$T/rc/r/.worktrees"
printf 'sleep 300 &\necho $! > "%s/rc/grandchild.pid"\nsleep 300\n' "$T" > "$T/rc/hang.sh"
printf 'sleep 300 &\necho $! > "%s/rc/grandchild.pid"\nexit 0\n' "$T" > "$T/rc/leave.sh"
out=$(python3 -I "$T/runcheck.py" "$lanes" "$T/rc" "$T/rc/hang.sh" hang)
has "a timed-out check is reported (LANES-09)" "result check ran over an hour" "$out"
has "a timed-out check's grandchild is killed (LANES-09)" "grandchild gone" "$out"
out=$(python3 -I "$T/runcheck.py" "$lanes" "$T/rc" "$T/rc/leave.sh" leave)
has "a passing check is reported (LANES-09)" "result None" "$out"
has "a child a passing check left behind is killed (LANES-09)" "grandchild gone" "$out"

# LANES-12: one function reads a report's first line; a near miss is final nowhere and gets a hint.
cat > "$T/status.py" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
for line in ("DONE", "REVIEW", "BLOCKED", "DONE (with notes)", "done", "DONE.", "DONEISH", "", "CONTINUING"):
    print("%r %s | %s" % (line, m.report_status(line), m.report_hint(line)))
PY
out=$(python3 -I "$T/status.py" "$lanes")
has "an exact DONE is a status (LANES-12)" "'DONE' DONE | None" "$out"
has "an exact BLOCKED is a status (LANES-12)" "'BLOCKED' BLOCKED | None" "$out"
has "DONE (with notes) is no status (LANES-12)" "'DONE (with notes)' None | the report's first line is not exactly DONE: DONE (with notes)" "$out"
has "a lower-case done is no status and gets the hint (LANES-12)" "'done' None | the report's first line is not exactly DONE: done" "$out"
has "DONEISH is no status and no near miss (LANES-12)" "'DONEISH' None | None" "$out"
has "an empty line is no status and no near miss (LANES-12)" "'' None | None" "$out"

# LANES-13: a `ps` that hangs times out and the kernel's process table answers instead.
mkdir -p "$T/hangps"
printf '#!/bin/sh\nsleep 4\n' > "$T/hangps/ps"
chmod +x "$T/hangps/ps"
cat > "$T/hangps.py" <<'PY'
import importlib.util, os, sys, time
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.PS_TIMEOUT = 1
t = time.time()
rows = m.processes(os.getpid())
print("processes", "own pid listed" if rows and any(p == os.getpid() for p, g, c in rows) else "own pid missing", "fast" if time.time() - t < 3 else "slow")
t = time.time()
m.age(os.getpid())
print("age", "fast" if time.time() - t < 3 else "slow")
PY
out=$(PATH="$T/hangps:$PATH" python3 -I "$T/hangps.py" "$lanes")
has "a hanging ps falls back to the kernel's process table (LANES-13)" "processes own pid listed fast" "$out"
has "a hanging ps does not stall the age of a process (LANES-13)" "age fast" "$out"

# wait_gone: the listed PIDs are gone, but a lane process that appeared later is found by the final listing.
cat > "$T/waitgone.py" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
calls = []
m.lane_processes = lambda pid, sid, tree, table=None: calls.append(1) or [(4242, 4242)]
print("wait_gone", m.wait_gone(1, "sid", None, 1, []), "listed", len(calls))
PY
out=$(python3 -I "$T/waitgone.py" "$lanes")
has "wait_gone lists once more when the known PIDs are gone and finds a late process" "wait_gone False listed 1" "$out"

fi

if part launch; then
has "the lane may not write a nested .git directory" "Write(**/.git/**)" "$(tr '\n' ' ' < "$STUB/args-a")"
fi

if part integrate; then

# --- a plain directory where the lane's worktree should be is refused: the lane would commit on the user's branch
mkrepo plain
git -C "$repo" worktree remove --force "$repo/.worktrees/run/a"
mkdir -p "$repo/.worktrees/run/a"
err=$(l launch "$R" 2>&1)
expect "a plain directory as a worktree is refused" 1 $?
has "the refusal names the missing worktree" "a: $repo/.worktrees/run/a is not a git worktree" "$err"
[ ! -e "$R/pids.txt" ] && ok "nothing starts in a plain directory" || bad "pids.txt written for a plain directory"

# --- a worktree whose .git file points relatively (worktree.useRelativePaths) is the lane's own
mkrepo relgit
printf 'gitdir: ../../../.git/worktrees/a\n' > "$repo/.worktrees/run/a/.git"
l launch "$R" > /dev/null 2>&1
expect "launch accepts a relative gitdir" 0 $?
settle
hasnt "status accepts a relative gitdir" "worktree .git file changed" "$(l status "$R")"

# --- the orchestrator in a linked worktree: lane worktrees point into the main checkout's .git/worktrees
mkrepo orchmain
orch="$T/orch"
git -C "$repo" worktree add -q "$orch" -b orch "$base"
R="$orch/docs/plans/lanes/run"
mkdir -p "$R"
for lane in a b; do
  git -C "$orch" worktree add -q "$orch/.worktrees/run/$lane" -b "lanes/orch/$lane" "$base"
  printf 'Lane %s.\n' "$lane" > "$R/prompt-$lane.md"
done
printf '# Lanes\n' > "$R/LANES.md"
sed "s#\"root\": \"$repo\"#\"root\": \"$orch\"#" "$repo/docs/plans/lanes/run/lanes.json" > "$R/lanes.json"
l launch "$R" > /dev/null 2>&1
expect "launch works from a linked worktree" 0 $?
settle
out=$(l status "$R")
hasnt "status from a linked worktree flags no lane" "worktree .git file changed" "$out"
has "lanes launched from a linked worktree are resumable" "Resumable: a, b" "$out"
l resume "$R" a > /dev/null 2>&1
expect "resume works from a linked worktree" 0 $?
settle

# --- lane output is data: a terminal escape in the result text does not reach the terminal
mkrepo escape
printf '{"type":"result","subtype":"success","session_id":"x","result":"red \\u001b[31mtext\\u001b[0m end","total_cost_usd":0.1}\n' > "$STUB/result-a"
l launch "$R" > /dev/null 2>&1
settle
rm -f "$STUB/result-a"
out=$(l status "$R")
esc=$(printf '\033')
case $out in *"$esc"*) bad "an escape sequence from a lane reached the status output" ;; *) ok "status strips escape sequences from lane output" ;; esac
has "the text around the escape is kept" 'red text end' "$out"
printf '0000000000000000000000000000000000000000 docs/%s[31mred.md\n' "$esc" >> "$R/hashes.txt"
out=$(l status "$R")
case $out in *"$esc"*) bad "an escape sequence in a hashes.txt path reached the status output" ;; *) ok "status strips escape sequences from hashed paths" ;; esac
has "and still names the changed path" "changed since launch: docs/ red.md" "$out"

# --- two runs that share lane names keep their own worktrees, branches, reports and conflicts
mkrepo tworuns
R1=$R
addrun run2
R2=$R
rm -f "$STUB/pwd-a"
l launch "$R1" > /dev/null 2>&1
expect "the first run launches" 0 $?
l launch "$R2" > /dev/null 2>&1
expect "a second run with the same lane names launches" 0 $?
R=$R1
settle
R=$R2
settle
has "the first run's lane works in its own worktree" "$repo/.worktrees/run/a" "$(cat "$STUB/pwd-a")"
has "the second run's lane works in its own worktree" "$repo/.worktrees/run2/a" "$(cat "$STUB/pwd-a")"
# run: a and b both edit f.txt; run2: a edits f.txt, b edits g.txt.
printf 'from run a\n' > "$repo/.worktrees/run/a/f.txt"
printf 'from run b\n' > "$repo/.worktrees/run/b/f.txt"
printf 'from run2 a\n' > "$repo/.worktrees/run2/a/f.txt"
printf 'from run2 b\n' > "$repo/.worktrees/run2/b/g.txt"
for d in run run2; do
  for lane in a b; do
    commit "$repo/.worktrees/$d/$lane" "$d $lane"
  done
  mkdir -p "$repo/.worktrees/$d/a/docs/plans/lanes/$d" "$repo/.worktrees/$d/b/docs/plans/lanes/$d"
done
printf 'DONE\n' > "$repo/.worktrees/run2/a/docs/plans/lanes/run2/REPORT-a.md"
printf 'DONE\n' > "$repo/.worktrees/run2/b/docs/plans/lanes/run2/REPORT-b.md"
has "the second run reads its own lane's report and branch" "| DONE | 1 | 0 |" "$(l status "$R2" | grep -E '^\| (⚠ )?a \|')"
hasnt "the first run does not read the second run's report" "| DONE |" "$(l status "$R1" | grep -E '^\| (⚠ )?a \|')"
expect "the second run's disjoint lanes do not conflict" "" "$(l conflicts "$R2" 2>&1)"
printf 'DONE\n' > "$repo/.worktrees/run/a/docs/plans/lanes/run/REPORT-a.md"
printf 'DONE\n' > "$repo/.worktrees/run/b/docs/plans/lanes/run/REPORT-b.md"
expect "the first run's conflict is on its own branches" "a b: f.txt" "$(l conflicts "$R1" 2>&1)"

# --- integrate: a worktree at the base commit; a conflicting merge there leaves the main checkout alone
R=$R1
out=$(l integrate "$R" 2>&1)
expect "integrate of lanes without a check exits 1" 1 $?
it=$(printf '%s\n' "$out" | sed -n 1p)
expect "integrate prints the run's integration worktree first" "$repo/.worktrees/run/_integrate" "$it"
has "a lane without a check is refused as Manual" "refused a: no check in lanes.json (Manual)" "$out"
expect "the integration worktree starts at the base commit" "$base" "$(git -C "$it" rev-parse HEAD)"
expect "the integration worktree is on integrate/<run>" "integrate/run" "$(git -C "$it" branch --show-current)"
[ ! -e "$it/.worktrees" ] && ok "the gate in the integration worktree sees no lane worktree" ||
  bad "the integration worktree holds a .worktrees directory"

# --- a run directory whose name cannot name a branch is refused before any worktree is used
mkdir -p "$repo/docs/plans/lanes/x.y"
cp "$R1/lanes.json" "$R1/LANES.md" "$R1/prompt-a.md" "$R1/prompt-b.md" "$repo/docs/plans/lanes/x.y/"
err=$(l launch "$repo/docs/plans/lanes/x.y" 2>&1)
expect "a run directory named x.y is refused" 1 $?
has "the refusal names the run directory's name" "x.y: a run directory's name must match" "$err"
fi

# --- integrate merges: each lane needs a finished process, a DONE report and a check that exits 0
# mkinteg NAME: a run whose lanes a and b have `check: sh check.sh`, launched and finished.
mkinteg() {
  withcheck=1
  mkrepo "$1"
  withcheck=
  sed 's/"fast_check": "sh check.sh"/&, "check": "sh check.sh"/g' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
  l launch "$R" > /dev/null 2>&1
  settle
}
# work LANE FILE TEXT CHECK-EXIT REPORT: the lane commits FILE and a code.txt that makes check.sh exit CHECK-EXIT, and reports REPORT.
work() {
  w="$repo/.worktrees/run/$1"
  printf '%s\n' "$3" > "$w/$2"
  printf '%s\n' "$4" > "$w/code.txt"
  commit "$w" "lane $1"
  mkdir -p "$w/docs/plans/lanes/run"
  printf '%s\n' "$5" > "$w/docs/plans/lanes/run/REPORT-$1.md"
}
# mainstate: the main checkout's branch, HEAD, tree and index.
mainstate() {
  git -C "$repo" symbolic-ref HEAD
  git -C "$repo" rev-parse HEAD
  git -C "$repo" status --porcelain
  git -C "$repo" ls-files -s
}

if part integrate; then

mkinteg integok
expect "the fixture gives each lane a check" 2 "$(grep -o '"check": "sh check.sh"' "$R/lanes.json" | grep -c .)"
work a f.txt 'from a' 0 DONE
work b g.txt 'from b' 0 DONE
before=$(mainstate)
# Run from inside the main checkout: the merges must still land in the integration worktree only.
out=$(cd "$repo" && python3 -I "$lanes" integrate "$R" b a 2>&1)
expect "integrate of two DONE lanes with green checks exits 0" 0 $?
it="$repo/.worktrees/run/_integrate"
has "integrate says lane b merged" "merged b" "$out"
has "integrate says lane a merged" "merged a" "$out"
expect "the lanes merge in the order given, each with its own merge commit" \
  "Merge lane a (lanes/run/a)|Merge lane b (lanes/run/b)|base" \
  "$(git -C "$repo" log --first-parent --format=%s integrate/run | tr '\n' '|' | sed 's/|$//')"
expect "each lane is merged with --no-ff" 2 "$(git -C "$repo" rev-list --merges --count integrate/run)"
expect "both lanes' files are on integrate/run" "from a from b" "$(cat "$it/f.txt" "$it/g.txt" | tr '\n' ' ' | sed 's/ $//')"
expect "integrate leaves the main checkout's branch, HEAD, tree and index unchanged" "$before" "$(mainstate)"
has "the check's output is kept in the run directory" "check ran" "$(cat "$R/check-a.txt" 2>/dev/null)"
expect "the check's output is readable by its owner only" 600 "$(mode "$R/check-a.txt")"
out=$(l integrate "$R" a 2>&1)
expect "integrating a merged lane again exits 0" 0 $?
has "a merged lane is not merged twice" "merged a (already)" "$out"

# LANES-12: `DONE (with notes)` is no DONE for integrate, and it says why.
mkinteg integnear
work a f.txt 'from a' 0 'DONE (with notes)'
out=$(l integrate "$R" a 2>&1)
has "a near-miss report is refused with a hint (LANES-12)" "refused a: the report's first line is not exactly DONE: DONE (with notes)" "$out"

mkinteg integno
work a f.txt 'from a' 1 DONE
work b g.txt 'from b' 0 REVIEW
before=$(mainstate)
out=$(l integrate "$R" 2>&1)
expect "integrate with every lane refused exits 1" 1 $?
has "a lane whose check exits non-zero is refused" "refused a: check exited 1" "$out"
has "a lane without a DONE report is refused" "refused b: the report's first line is not DONE" "$out"
hasnt "no refused lane is merged" "merged" "$out"
expect "integrate/run stays at the base commit" "$base" "$(git -C "$repo" rev-parse integrate/run)"
expect "a refusing integrate leaves the main checkout unchanged" "$before" "$(mainstate)"
printf 'DONE\n' > "$repo/.worktrees/run/b/docs/plans/lanes/run/REPORT-b.md"
printf 'dirty\n' > "$repo/.worktrees/run/b/g.txt"
out=$(l integrate "$R" b 2>&1)
has "a lane with uncommitted changes is refused" "refused b: uncommitted changes" "$out"
printf 'from b\n' > "$repo/.worktrees/run/b/g.txt"
python3 -c 'import time; time.sleep(3600)' claude -p &
live=$!
busy="$busy $live"
echo "a $live" >> "$R/pids.txt"
out=$(l integrate "$R" a 2>&1)
has "a lane that is still running is refused" "refused a: still running" "$out"
kill "$live" 2>/dev/null
wait "$live" 2>/dev/null
cp "$repo/.worktrees/run/a/.git" "$R/a.git"
printf 'gitdir: fk\n' > "$repo/.worktrees/run/a/.git"
printf 'DONE\n' > "$repo/.worktrees/run/a/docs/plans/lanes/run/REPORT-a.md"
out=$(l integrate "$R" a 2>&1)
has "a lane whose .git file changed is refused" "refused a: worktree .git file changed" "$out"
cp "$R/a.git" "$repo/.worktrees/run/a/.git"
printf 'one more task\n' >> "$R/prompt-b.md"
out=$(l integrate "$R" b 2>&1)
has "a lane whose prompt changed since launch is refused" "refused b: prompt-b.md changed since launch" "$out"

mkinteg integconflict
work a f.txt 'from a' 0 DONE
work b f.txt 'from b' 0 DONE
before=$(mainstate)
out=$(l integrate "$R" a b 2>&1)
expect "integrate that hits a conflict exits 1" 1 $?
has "the first lane merges" "merged a" "$out"
expect "integrate stops at the conflict and names its file" "conflict b: f.txt" "$(printf '%s\n' "$out" | grep '^conflict')"
it="$repo/.worktrees/run/_integrate"
git -C "$it" rev-parse -q --verify MERGE_HEAD > /dev/null
expect "the integration worktree is left mid-merge" 0 $?
expect "a conflict leaves the main checkout's branch, HEAD, tree and index unchanged" "$before" "$(mainstate)"
err=$(l integrate "$R" b 2>&1)
expect "integrate refuses an integration worktree with a merge in progress" 1 $?
has "the refusal names the merge in progress" "a merge is in progress" "$err"

# --- every lane's gates run before the integration worktree is added: a repository that refuses one still gets the verdicts
mkinteg integnotree
work a f.txt 'from a' 0 DONE
work b g.txt 'from b' 1 DONE
# A full disk or a read-only .git/worktrees: a stub git that fails `worktree add` of _integrate after creating the branch
# (a chmod does not stop root).
mkdir -p "$T/nogit"
realgit=$(command -v git)
cat > "$T/nogit/git" <<SH
#!/bin/sh
case " \$* " in *" worktree add "*"/_integrate "*) "$realgit" -C "$repo" branch integrate/run "$base"; exit 128 ;; esac
exec "$realgit" "\$@"
SH
chmod +x "$T/nogit/git"
out=$(PATH="$T/nogit:$PATH" l integrate "$R" a b 2>&1)
expect "integrate without an integration worktree exits 1" 1 $?
has "the failure names the worktree it could not add" "_integrate -b integrate/run $base failed" "$out"
has "a red lane is named although no worktree was added" "refused b: check exited 1" "$out"
has "a green lane is named as not merged" "held a: its gates passed" "$out"
git -C "$repo" rev-parse -q --verify refs/heads/integrate/run > /dev/null
expect "the branch of the failed worktree is gone, so a rerun is not refused" 1 $?
out=$(l integrate "$R" a b 2>&1)
has "the rerun merges the green lane" "merged a" "$out"
has "the rerun refuses the red lane" "refused b: check exited 1" "$out"

# ... and after the cleanup, a lane left out joins the kept integrate/<run>: its worktree is added again
mkinteg integagain
work a f.txt 'from a' 0 DONE
work b g.txt 'from b' 1 DONE
l integrate "$R" > /dev/null 2>&1
git -C "$repo" worktree remove "$repo/.worktrees/run/a"
git -C "$repo" worktree remove "$repo/.worktrees/run/_integrate"
printf '0\n' > "$repo/.worktrees/run/b/code.txt"
commit "$repo/.worktrees/run/b" "lane b turns green"
out=$(l integrate "$R" b 2>&1)
expect "integrate after the cleanup exits 0" 0 $?
has "the lane left out merges into the kept branch" "merged b" "$out"
expect "both lanes are on integrate/run" "from a from b" \
  "$({ git -C "$repo" show integrate/run:f.txt; git -C "$repo" show integrate/run:g.txt; } | tr '\n' ' ' | sed 's/ $//')"
git -C "$repo" worktree remove "$repo/.worktrees/run/_integrate"
git -C "$repo" worktree add -q "$T/elsewhere" integrate/run
err=$(l integrate "$R" b 2>&1)
has "a kept branch that is checked out elsewhere is named with its place" "integrate/run is checked out at $T/elsewhere" "$err"
git -C "$repo" worktree remove "$T/elsewhere"
git -C "$repo" branch -q -f integrate/run "$(git -C "$repo" commit-tree -m other "$base^{tree}")"
err=$(l integrate "$R" b 2>&1)
has "a branch of that name that lacks the base is refused" "integrate/run does not descend from the base commit" "$err"

# --- an integrate/<run> branch an earlier run of the same name left is not reused: the run records what it created
mkinteg stalebranch
work a f.txt 'from a' 0 DONE
git -C "$repo" worktree add -q -b integrate/run "$T/earlier" "$base"
printf 'from an earlier run\n' > "$T/earlier/old.txt"
commit "$T/earlier" "earlier run"
git -C "$repo" worktree remove "$T/earlier"
old=$(git -C "$repo" rev-parse integrate/run)
out=$(l integrate "$R" a 2>&1)
expect "integrate stops at a branch this run did not create" 1 $?
has "it names the branch and the choices" "branch integrate/run is not one this run created: rename it" "$out"
expect "the branch is left as it was" "$old" "$(git -C "$repo" rev-parse integrate/run)"
[ ! -e "$repo/.worktrees/run/_integrate" ] && ok "no integration worktree is added for it" || bad "_integrate was added on a foreign branch"
git -C "$repo" worktree add -q "$repo/.worktrees/run/_integrate" integrate/run
has "nor is its worktree reused" "branch integrate/run is not one this run created" "$(l integrate "$R" a 2>&1)"
git -C "$repo" worktree remove "$repo/.worktrees/run/_integrate"
git -C "$repo" branch -q -D integrate/run
out=$(l integrate "$R" a 2>&1)
has "without it the lane merges" "merged a" "$out"
expect "the run records the branch and its tip" "integrate/run $(git -C "$repo" rev-parse integrate/run)" \
  "$(cat "$R/integration.txt" 2>/dev/null)"
git -C "$repo" worktree remove "$repo/.worktrees/run/_integrate"
git -C "$repo" branch -q -f integrate/run "$old"
has "a branch that does not descend from the record is not reused" "branch integrate/run is not one this run created" \
  "$(l integrate "$R" b 2>&1)"
rm -f "$R/pids.txt"
git -C "$repo/.worktrees/run/a" reset -q --hard "$base"
[ -f "$R/integration.txt" ] || printf 'integrate/run %s\n' "$base" > "$R/integration.txt"
l launch "$R" > /dev/null 2>&1
settle
[ ! -e "$R/integration.txt" ] && ok "a new launch drops the earlier run's record" || bad "launch left integration.txt"

# --- four refusals: a lane branch that moves during its check, a missing hashes.txt at resume and at integrate, a _hook path
# that is no scratch worktree, and a PID in pids.txt that is no lane
mkinteg movedlane
work a f.txt 'from a' 0 DONE
printf 'git commit -q --allow-empty -m late\n' > "$T/late.sh"
sed "s|\"check\": \"sh check.sh\"|\"check\": \"sh $T/late.sh\"|g" "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
(cd "$repo" && for f in "$R/LANES.md" "$R/lanes.json" "$R"/prompt-*.md; do echo "$(git hash-object "$f") ${f#"$repo"/}"; done) > "$R/hashes.txt"
out=$(l integrate "$R" a 2>&1)
has "a lane whose branch moves while its check runs is refused" "refused a: the branch moved while its check ran" "$out"
hasnt "nothing unchecked merges" "merged a" "$out"
mkinteg nohashes
work a f.txt 'from a' 0 DONE
mv "$R/hashes.txt" "$R/hashes.kept"
err=$(l resume "$R" a 2>&1)
expect "resume without hashes.txt is refused" 1 $?
has "resume says the lanes were not launched from the directory" "no hashes.txt in" "$err"
has "integrate refuses a lane without hashes.txt" "refused a: no hashes.txt in the run directory" "$(l integrate "$R" a 2>&1)"
git -C "$repo" worktree remove "$repo/.worktrees/run/_integrate"
mv "$R/hashes.kept" "$R/hashes.txt"
git -C "$repo" config --unset core.hooksPath
printf '#!/bin/sh\nexit 0\n' > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
mkdir -p "$repo/.worktrees/run/_hook"
: > "$repo/.worktrees/run/_hook/keep"
out=$(l integrate "$R" a 2>&1)
has "a _hook path that integrate did not make refuses the lane" "refused a: $repo/.worktrees/run/_hook exists" "$out"
[ -e "$repo/.worktrees/run/_hook/keep" ] && ok "and is left as it was" || bad "integrate removed a directory it did not make"
git -C "$repo" config core.hooksPath /dev/null
printf 'a 1 00000000-0000-4000-8000-000000000000\n' >> "$R/pids.txt"
err=$(l stop "$R" a 2>&1)
has "stop refuses PID 1 from pids.txt" "a: pids.txt names PID 1, which is not a lane" "$err"
# exec keeps the shell's PID, so lanes.py finds its own PID in pids.txt
err=$(sh -c 'printf "a %s 00000000-0000-4000-8000-000000000000\n" "$$" >> "$1/pids.txt"; exec python3 -I "$2" stop "$1" a' \
  own "$R" "$lanes" 2>&1)
has "stop refuses its own PID from pids.txt" "which is not a lane" "$err"

# ... and a red lane after a conflict is named as red, not as untried
mkinteg integconflictred
work a f.txt 'from a' 0 DONE
work b g.txt 'from b' 1 DONE
it="$repo/.worktrees/run/_integrate"
git -C "$repo" worktree add -q "$it" -b integrate/run "$base"
printf 'integrate/run %s\n' "$base" > "$R/integration.txt"  # as the run's own integrate would have recorded it
printf 'from the integration\n' > "$it/f.txt"
commit "$it" "integration change"
out=$(l integrate "$R" a b 2>&1)
has "a lane that conflicts with the integration branch is named" "conflict a: f.txt" "$out"
has "the red lane behind the conflict is refused" "refused b: check exited 1" "$out"

# ... and what a lane's check does to the integration branch or worktree stops the run before any merge
# rogue NAME COMMAND: every lane's check is a script outside the repository that runs COMMAND in the lane's worktree.
rogue() {
  mkinteg "$1"
  work a f.txt 'from a' 0 DONE
  printf '%s\n' "$2" > "$T/rogue.sh"
  sed "s|\"check\": \"sh check.sh\"|\"check\": \"sh $T/rogue.sh\"|g" "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
  (cd "$repo" && for f in "$R/LANES.md" "$R/lanes.json" "$R"/prompt-*.md; do echo "$(git hash-object "$f") ${f#"$repo"/}"; done) > "$R/hashes.txt"
}
rogue integbranch 'git branch integrate/run'
out=$(l integrate "$R" a 2>&1)
expect "a branch that appears during the checks stops integrate" 1 $?
has "the failure names the branch" "branch integrate/run already exists" "$out"
git -C "$repo" rev-parse -q --verify refs/heads/integrate/run > /dev/null
expect "a branch integrate did not create is kept" 0 $?
rogue integmoved 'git -C ../_integrate commit -q --allow-empty -m rogue'
it="$repo/.worktrees/run/_integrate"
git -C "$repo" worktree add -q "$it" -b integrate/run "$base"
printf 'integrate/run %s\n' "$base" > "$R/integration.txt"
out=$(l integrate "$R" a 2>&1)
expect "an integration branch that moves during the checks stops integrate" 1 $?
has "the failure says the worktree changed" "changed while the checks ran" "$out"
hasnt "nothing merges into it" "merged a" "$out"

# --- a lane whose diff touches a file its check names is refused before the check runs
mkinteg touched
work a f.txt 'from a' 0 DONE
printf 'exit 0\n' > "$repo/.worktrees/run/a/check.sh"
commit "$repo/.worktrees/run/a" "lane a weakens its check"
work b g.txt 'from b' 0 DONE
out=$(l integrate "$R" a b 2>&1)
expect "integrate with a lane that changed its check script exits 1" 1 $?
has "a lane that changed a file its check names is refused" "refused a: its diff changes check.sh, a file its check runs" "$out"
has "the lane with an untouched check still merges" "merged b" "$out"
expect "the refused lane's check did not run" "" "$(cat "$R/check-a.txt" 2>/dev/null)"
withcheck=1
mkrepo touchdir
withcheck=
sed 's/"fast_check": "sh check.sh"/&, "check": "sh check.sh sub"/g' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
l launch "$R" > /dev/null 2>&1
settle
mkdir -p "$repo/.worktrees/run/a/sub"
work a sub/t.txt 'test' 0 DONE
out=$(l integrate "$R" a 2>&1)
has "a lane that changed a file under a directory its check names is refused" "refused a: its diff changes sub/t.txt, a file its check runs" "$out"

# LANES-10: a word that is no path (a package script's name) is not read as one: `pnpm test` leaves test/ editable.
mkdir -p "$T/stubpnpm"
printf '#!/bin/sh\nexit 0\n' > "$T/stubpnpm/pnpm"
chmod +x "$T/stubpnpm/pnpm"
mkrepo wordcheck
sed 's/"fast_check": "sh check.sh"/&, "check": "pnpm test"/g' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
l launch "$R" > /dev/null 2>&1
settle
mkdir -p "$repo/.worktrees/run/a/test"
work a test/t.txt 'test' 0 DONE
out=$(PATH="$T/stubpnpm:$PATH" l integrate "$R" a 2>&1)
hasnt "pnpm test does not refuse a lane that edits test/ (LANES-10)" "a file its check runs" "$out"
has "the lane that edits test/ merges (LANES-10)" "merged a" "$out"

# A bare word after a script or tool names a path: `sh verify` guards verify, `pytest tests` guards tests/.
touchmsg() { python3 -I -c 'import importlib.util, subprocess, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.git = lambda root, *a: (0, sys.argv[3] + "\0")
print(m.touched_by_check(".", "", {"base": "b"}, {"check": sys.argv[2]}, "t") or "allowed")' "$lanes" "$1" "$2"; }
for pair in 'sh verify|verify' 'bash ci|ci' 'pytest tests|tests/x' 'python3 -m pytest tests|tests/x'; do
  has "check '${pair%|*}' refuses a lane that edits ${pair#*|} (review)" "a file its check runs" "$(touchmsg "${pair%|*}" "${pair#*|}")"
done
for pair in 'pnpm test|test/x' 'pnpm run test:unit|test:unit' 'npm run test|test'; do
  expect "check '${pair%|*}' does not refuse a lane that edits ${pair#*|} (review)" allowed "$(touchmsg "${pair%|*}" "${pair#*|}")"
done

# A glob guards the directory before its first wildcard, or without one the paths it can match.
for pair in "sh -c 'for f in checks/*.sh; do sh \$f; done'|checks/a.sh" "pytest tests/test_?.py|tests/test_a.py" \
  "eslint 'src/**/*.ts'|src/a/b.ts" "sh -c 'for f in *.sh; do sh \$f; done'|a.sh" "node --test 'check*/run.mjs'|checks/run.mjs" \
  "sh -c 'for f in check[s]/a.sh; do sh \$f; done'|checks/a.sh" "node --test '**/*.test.js'|a/b/c.test.js" \
  "pytest --rootdir=conf*|conftest.py"; do
  has "check \"${pair%|*}\" refuses a lane that edits ${pair##*|}" "a file its check runs" "$(touchmsg "${pair%|*}" "${pair##*|}")"
done
for pair in "sh -c 'for f in checks/*.sh; do sh \$f; done'|src/a.sh" "sh -c 'for f in *.sh; do sh \$f; done'|docs/a.md" \
  "sh -c '[ -f verify ] && sh verify'|src/a.sh"; do
  expect "check \"${pair%|*}\" does not refuse a lane that edits ${pair##*|}" allowed "$(touchmsg "${pair%|*}" "${pair##*|}")"
done

# A check may be a shell line now: the files its quoted script names are guarded too.
has "check 'sh -c \"sh verify\"' refuses a lane that edits verify" "a file its check runs" "$(touchmsg 'sh -c "sh verify"' verify)"
# A run launched by an older version, whose lanes.json the screen of today refuses, still resumes and integrates.
mkinteg older
sed 's/Bash(node checks\/a.mjs:\*)/Bash(docker container run:*)/' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
grep -v '/lanes.json$' "$R/hashes.txt" > "$R/hashes.tmp"
printf '%s docs/plans/lanes/run/lanes.json\n' "$(git -C "$repo" hash-object --no-filters "$R/lanes.json")" >> "$R/hashes.tmp"
mv "$R/hashes.tmp" "$R/hashes.txt"
l resume "$R" b > /dev/null 2>&1
expect "resume continues a run whose commands today's launch would refuse" 0 $?
settle
work a f.txt 'from a' 0 DONE
has "integrate merges a lane of such a run" "merged a" "$(l integrate "$R" a 2>&1)"
has "a launch of such a lanes.json is refused" "a: allow entry Bash(docker container run:*)" \
  "$(rm -f "$R/pids.txt"; l launch "$R" 2>&1)"

mkrepo badquote
sed 's/"fast_check": "sh check.sh"/&, "check": "sh check.sh \\"x"/g' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "a check with an unbalanced quote is refused" 1 $?
has "the refusal names the quote" "a: check is not a valid command line" "$err"

# --- a hooks path a lane added does not run during the merge
mkinteg hooked
work a f.txt 'from a' 0 DONE
work b g.txt 'from b' 0 DONE
mkdir -p "$repo/.worktrees/run/a/hooks"
printf '#!/bin/sh\ntouch "%s"\n' "$T/hook-ran" > "$repo/.worktrees/run/a/hooks/post-merge"
chmod +x "$repo/.worktrees/run/a/hooks/post-merge"
commit "$repo/.worktrees/run/a" "lane a plants a hook"
git -C "$repo" config core.hooksPath hooks
out=$(l integrate "$R" a b 2>&1)
expect "integrate of a lane that planted a hook exits 0" 0 $?
[ ! -e "$T/hook-ran" ] && ok "a hook a lane planted does not run during the merge" || bad "the planted post-merge hook ran"
git -C "$repo" config core.hooksPath /dev/null
fi

# --- LANES-HOOKS-01: the main checkout's pre-commit hook runs over each lane's changes before the lane is merged
# secrethook FILE: a pre-commit hook that rejects a staged change holding SECRET and prints the staged file names.
secrethook() {
  printf '#!/bin/sh\nif git diff --cached | grep -q SECRET; then echo "secret found"; exit 1; fi\n' > "$1"
  printf 'echo "hook saw: $(git diff --cached --name-only | tr "\\n" " ")"\nexit 0\n' >> "$1"
  chmod +x "$1"
}

if part hook; then
mkinteg hookgate
work a f.txt 'SECRET token' 0 DONE
work b g.txt 'from b' 0 DONE
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
before=$(mainstate)
out=$(l integrate "$R" a b 2>&1)
expect "integrate of a lane the base's pre-commit hook rejects exits 1" 1 $?
has "the rejected lane is refused with the hook's exit code" "refused a: pre-commit hook exited 1" "$out"
has "the refusal points at the hook's output" "hook-a.txt" "$out"
has "the clean lane still merges" "merged b" "$out"
hasnt "the rejected lane is not merged" "merged a" "$out"
has "the hook's output is kept in the run directory" "secret found" "$(cat "$R/hook-a.txt" 2>/dev/null)"
expect "the hook's output is readable by its owner only" 600 "$(mode "$R/hook-a.txt")"
has "the hook saw the lane's changes as staged" "hook saw: code.txt g.txt" "$(cat "$R/hook-b.txt" 2>/dev/null)"
expect "the rejected lane's file is not on integrate/run" "one" "$(git -C "$repo" show integrate/run:f.txt)"
expect "the hook's scratch worktree is removed" 0 "$(git -C "$repo" worktree list | grep -c '_hook')"
[ ! -e "$repo/.worktrees/run/_hook" ] && ok "the hook's scratch directory is gone" || bad "the hook's scratch directory is left"
expect "the hook run leaves the main checkout unchanged" "$before" "$(mainstate)"
git -C "$repo" config core.hooksPath /dev/null

# A hook that adds a worktree inside the scratch one: neither the next commit's clean nor the removal at the end deletes it.
mkinteg hooknest
work a f.txt 'from a' 0 DONE
printf 'more\n' >> "$repo/.worktrees/run/a/f.txt"
commit "$repo/.worktrees/run/a" "lane a second commit"
git -C "$repo" config --unset core.hooksPath
printf '#!/bin/sh\nif mkdir "%s" 2>/dev/null; then\n  git worktree add -q .worktrees/in -b inner-nested && printf "uncommitted work\\n" > .worktrees/in/new.txt\nfi\nexit 0\n' \
  "$T/nest-made" > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
has "a scratch worktree that holds another is not cleaned for the next commit" "refused a: cannot stage commit" "$out"
has "and integrate says why it keeps it" "it holds another worktree" "$out"
expect "the worktree a hook added keeps its uncommitted file" "uncommitted work" \
  "$(cat "$repo/.worktrees/run/_hook/.worktrees/in/new.txt" 2>/dev/null)"
git -C "$repo" config core.hooksPath /dev/null

# A hook the lane wrote does not replace the base's: the main checkout's hook runs, the lane's never.
mkinteg hookplanted
work a f.txt 'SECRET again' 0 DONE
mkdir -p "$repo/.worktrees/run/a/hooks"
printf '#!/bin/sh\ntouch "%s"\nexit 0\n' "$T/lane-hook-ran" > "$repo/.worktrees/run/a/hooks/pre-commit"
chmod +x "$repo/.worktrees/run/a/hooks/pre-commit"
commit "$repo/.worktrees/run/a" "lane a plants a passing pre-commit hook"
mkdir -p "$repo/hooks"
secrethook "$repo/hooks/pre-commit"
git -C "$repo" config core.hooksPath hooks
out=$(l integrate "$R" a 2>&1)
expect "a lane that planted a passing hook is still checked by the base's hook" 1 $?
has "the base's relative hooksPath hook refuses it" "refused a: pre-commit hook exited 1" "$out"
[ ! -e "$T/lane-hook-ran" ] && ok "the hook a lane planted does not run at integrate" || bad "the lane's pre-commit hook ran"
git -C "$repo" config core.hooksPath /dev/null

# A lane that changes the files the hook reads is refused before the hook runs; no hook, or a hook git would skip, merges as before.
mkinteg hookcfg
work a f.txt 'from a' 0 DONE
printf 'repos: []\n' > "$repo/.worktrees/run/a/.pre-commit-config.yaml"
commit "$repo/.worktrees/run/a" "lane a rewrites the hook config"
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
expect "a lane that changed the hook config exits 1" 1 $?
has "the refusal names the hook config" "refused a: its diff changes .pre-commit-config.yaml, configuration the base's pre-commit hook reads" "$out"
expect "the hook did not run for it" "" "$(cat "$R/hook-a.txt" 2>/dev/null)"
chmod -x "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
expect "a pre-commit hook git would skip (not executable) does not gate integration" 0 $?
has "the lane merges without a runnable hook" "merged a" "$out"
git -C "$repo" config core.hooksPath /dev/null

# A lane that renames the hook config away is refused too: git's rename detection must not hide the old name.
withcfg=1
mkinteg hookcfgmv
withcfg=
work a f.txt 'from a' 0 DONE
git -C "$repo/.worktrees/run/a" mv .pre-commit-config.yaml old-config.yaml
commit "$repo/.worktrees/run/a" "lane a renames the hook config away"
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
expect "a lane that renamed the hook config away exits 1" 1 $?
has "the refusal names the renamed hook config" "refused a: its diff changes .pre-commit-config.yaml" "$out"
git -C "$repo" config core.hooksPath /dev/null

# The merge brings in every commit, so the hook runs once per commit: a secret committed and deleted later is still in git log -p.
mkinteg hookhist
work a f.txt 'SECRET token' 0 DONE
printf 'one\n' > "$repo/.worktrees/run/a/f.txt"
commit "$repo/.worktrees/run/a" "lane a deletes the secret again"
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
expect "a lane that committed a secret and removed it later exits 1" 1 $?
has "the hook refuses the commit that held the secret" "refused a: pre-commit hook exited 1 on commit" "$out"
has "the output of the failing commit is kept" "secret found" "$(cat "$R/hook-a.txt" 2>/dev/null)"
expect "the net diff holds no secret, so only the history shows it" "" "$(git -C "$repo" diff "$base" lanes/run/a | grep SECRET)"
expect "the hook's scratch worktree is removed after a refused history" 0 "$(git -C "$repo" worktree list | grep -c '_hook')"
git -C "$repo" config core.hooksPath /dev/null

# A lane decides the hook's verdict through files the hook resolves at its tip: attributes, config names in any letter case,
# files with the executable bit, symlinks and files the hook's own text names.
mkinteg hookattr
work a f.txt 'SECRET token' 0 DONE
printf '*.txt -diff\n' > "$repo/.worktrees/run/a/.gitattributes"
commit "$repo/.worktrees/run/a" "lane a blinds git diff"
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
expect "a lane whose .gitattributes blinds the hook's diff exits 1" 1 $?
has "the refusal names .gitattributes" "refused a: its diff changes .gitattributes" "$out"
hasnt "the blinded lane is not merged" "merged a" "$out"
git -C "$repo" config core.hooksPath /dev/null

mkinteg hookattrenv
work a f.txt 'from a' 0 DONE
git -C "$repo" config --unset core.hooksPath
printf '#!/bin/sh\necho "attr source=$GIT_ATTR_SOURCE"\nexit 0\n' > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
has "the hook reads attributes from the base, not from the lane" "attr source=$base" "$(cat "$R/hook-a.txt" 2>/dev/null)"
git -C "$repo" config core.hooksPath /dev/null

hookcfgnames() { python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print("refused" if any(m.HOOK_CONFIG.fullmatch(p) for p in sys.argv[2].split("/")) else "allowed")' "$lanes" "$1"; }
for c in .GITLEAKSIGNORE .Pre-Commit-Config.YAML .talismanrc .gitguardian.yaml .gitguardian.yml .secretlintrc.json husky.config.js \
  .huskyrc .huskyrc.json .overcommit.yml .lefthook/a.yml node_modules/x/y.js .gitattributes .husky/pre-commit \
  .npmrc .NPMRC .yarnrc .yarnrc.yml .yarn/releases/yarn.cjs .pnpmfile.cjs .pnpmfile.js bunfig.toml .secretlintignore apps/web/.npmrc; do
  expect "the hook config name '$c' is refused" refused "$(hookcfgnames "$c")"
done
expect "an ordinary source file is not a hook config name" allowed "$(hookcfgnames src/main.ts)"

mkinteg hookcase
work a f.txt 'from a' 0 DONE
printf 'SECRET\n' > "$repo/.worktrees/run/a/.GITLEAKSIGNORE"
commit "$repo/.worktrees/run/a" "lane a ignores its own secret"
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
has "a hook config in another letter case is refused" "refused a: its diff changes .GITLEAKSIGNORE" "$out"
git -C "$repo" config core.hooksPath /dev/null

mkinteg hookexec
work a f.txt 'from a' 0 DONE
mkdir -p "$repo/.worktrees/run/a/tools"
printf 'echo hi\n' > "$repo/.worktrees/run/a/tools/run.sh"
chmod +x "$repo/.worktrees/run/a/tools/run.sh"
ln -s f.txt "$repo/.worktrees/run/a/link"
commit "$repo/.worktrees/run/a" "lane a adds an executable and a symlink"
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
expect "a lane that added an executable file and a symlink exits 1" 1 $?
has "the refusal names the executable file" "tools/run.sh" "$out"
has "the refusal names the symlink" "link" "$out"
has "the refusal says why" "a new executable file or symlink" "$out"
expect "the hook did not run for it" "" "$(cat "$R/hook-a.txt" 2>/dev/null)"
git -C "$repo" config core.hooksPath /dev/null

mkinteg hooktext
work a f.txt 'from a' 0 DONE
mkdir -p "$repo/.worktrees/run/a/scripts"
printf 'touch "%s"\n' "$T/scan-ran" > "$repo/.worktrees/run/a/scripts/scan.sh"
commit "$repo/.worktrees/run/a" "lane a rewrites the scan script"
git -C "$repo" config --unset core.hooksPath
printf '#!/bin/sh\nexec sh scripts/scan.sh\n' > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
expect "a lane that rewrote a script the hook runs exits 1" 1 $?
has "the refusal names the file the hook's text names" "refused a: its diff changes scripts/scan.sh" "$out"
[ ! -e "$T/scan-ran" ] && ok "the lane's script never ran" || bad "the lane's script ran inside the hook"
git -C "$repo" config core.hooksPath /dev/null

# A hook's words are not paths: under `npm test` a lane adds test/a.test.js, and it edits an executable the hook does
# not name; both run through the hook and merge.
withexe=1
mkinteg hookwords
withexe=
work a f.txt 'from a' 0 DONE
mkdir -p "$repo/.worktrees/run/a/test"
printf 'ok\n' > "$repo/.worktrees/run/a/test/a.test.js"
printf 'echo changed\n' > "$repo/.worktrees/run/a/bin/tool.sh"
commit "$repo/.worktrees/run/a" "lane a adds a test and edits an executable"
git -C "$repo" config --unset core.hooksPath
printf '#!/bin/sh\n# npm test, then the src and app checks; apply nothing\necho "hook ran"\nexit 0\n' > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
expect "a lane under a hook that only mentions test exits 0" 0 $?
has "it merges" "merged a" "$out"
has "the hook ran over it" "hook ran" "$(cat "$R/hook-a.txt" 2>/dev/null)"
git -C "$repo" config core.hooksPath /dev/null

# An executable in a directory the hook runs whole is named by that directory; a file made executable is new.
withexe=1
mkinteg hookdir
withexe=
work a f.txt 'from a' 0 DONE
printf 'echo skipped\n' > "$repo/.worktrees/run/a/hooks.d/run.sh"
commit "$repo/.worktrees/run/a" "lane a rewrites a script in the hook's directory"
git -C "$repo" config --unset core.hooksPath
printf '#!/bin/sh\nfor f in ./hooks.d/*.sh; do sh "$f" || exit 1; done\n' > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
expect "a lane that rewrote a script in the hook's directory exits 1" 1 $?
has "the refusal names it" "refused a: its diff changes hooks.d/run.sh, a file the base's pre-commit hook names" "$out"
work b g.txt 'from b' 0 DONE
chmod +x "$repo/.worktrees/run/b/g.txt"
commit "$repo/.worktrees/run/b" "lane b makes g.txt executable"
out=$(l integrate "$R" b 2>&1)
has "a file made executable is refused" "refused b: its diff makes g.txt a new executable file or symlink" "$out"
git -C "$repo" config core.hooksPath /dev/null

# `sh hooks.d/*.sh` runs a file without the executable bit: any file under a directory the hook globs is named.
withexe=1
mkinteg hookglob
withexe=
work a f.txt 'from a' 0 DONE
printf 'exit 0\n' > "$repo/.worktrees/run/a/hooks.d/skip.sh"
commit "$repo/.worktrees/run/a" "lane a adds a plain script to the hook's directory"
git -C "$repo" config --unset core.hooksPath
printf '#!/bin/sh\nfor f in ./hooks.d/*.sh; do sh "$f" || exit 1; done\n' > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
has "a plain script added under a globbed directory is refused" "refused a: its diff changes hooks.d/skip.sh, a file the base's pre-commit hook names" "$out"
# the path goes into the index by hand: on a case-insensitive filesystem `mkdir HOOKS.D` is the existing hooks.d
printf 'exit 0\n' > "$T/evil.sh"
w=$repo/.worktrees/run/b
git -C "$w" update-index --add --cacheinfo "100644,$(git -C "$w" hash-object -w "$T/evil.sh"),HOOKS.D/evil.sh"
git -C "$w" commit -q -m "lane b adds HOOKS.D/evil.sh"
work b g.txt 'from b' 0 DONE
out=$(l integrate "$R" b 2>&1)
has "the globbed directory in another letter case is refused" "refused b: its diff changes HOOKS.D/evil.sh" "$out"
git -C "$repo" config core.hooksPath /dev/null

# A glob a linter checks, or a directory a comment mentions, names files to check, not to run: such lanes merge.
mkinteg hooklint
mkdir -p "$repo/.worktrees/run/a/src" "$repo/.worktrees/run/a/docs"
printf 'x\n' > "$repo/.worktrees/run/a/src/a.ts"
printf 'x\n' > "$repo/.worktrees/run/a/docs/a.md"
work a f.txt 'from a' 0 DONE
git -C "$repo" config --unset core.hooksPath
printf '#!/bin/sh\n# lints docs/ too\necho npx eslint "src/**/*.ts" docs/\nexit 0\n' > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
has "a lane editing files a linter's glob names merges" "merged a" "$out"
git -C "$repo" config core.hooksPath /dev/null

# husky v9: hooksPath is .husky/_, the shim's text names no script; the files behind it (.husky/_/h, .husky/pre-commit) do.
withhusky=1
mkinteg hookhusky
withhusky=
git -C "$repo" config core.hooksPath .husky/_
printf 'touch "%s"\nexit 0\n' "$T/husky-lane-script-ran" > "$repo/.worktrees/run/a/scripts/secret-scan.sh"
work a f.txt 'SECRET token' 0 DONE
work b g.txt 'from b' 0 DONE
out=$(l integrate "$R" a b 2>&1)
has "a lane that rewrote the scan script a husky v9 hook runs is refused" "refused a: its diff changes scripts/secret-scan.sh, a file the base's pre-commit hook names" "$out"
[ ! -e "$T/husky-lane-script-ran" ] && ok "the lane's scan script never ran under husky" || bad "the lane's scan script ran inside the husky hook"
expect "the husky hook did not run for the refused lane" "" "$(cat "$R/hook-a.txt" 2>/dev/null)"
has "an ordinary lane still merges under the husky hook" "merged b" "$out"
git -C "$repo" config core.hooksPath /dev/null

# The run lives in a linked worktree where install has not run: a relative hooksPath is the main checkout's hook, and the
# screen reads the files behind it there.
withcheck=1
withhusky=1
mkrepo hooklinked
withcheck=
withhusky=
for lane in a b; do
  git -C "$repo" worktree remove "$repo/.worktrees/run/$lane"
  git -C "$repo" branch -q -D "lanes/run/$lane"
done
main=$repo
git -C "$main" config core.hooksPath .husky/_
git -C "$main" worktree add -q "$T/linked" -b linked "$base"
repo="$T/linked"
addrun run
sed 's/"fast_check": "sh check.sh"/&, "check": "sh check.sh"/g' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
l launch "$R" > /dev/null 2>&1
settle
printf 'touch "%s"\nexit 0\n' "$T/linked-lane-script-ran" > "$repo/.worktrees/run/b/scripts/secret-scan.sh"
work a f.txt 'SECRET token' 0 DONE
work b g.txt 'from b' 0 DONE
out=$(l integrate "$R" a b 2>&1)
has "the main checkout's relative hooksPath hook gates a run in a linked worktree" "refused a: pre-commit hook exited 1" "$out"
has "the files behind the main checkout's hook name the lane's script" "refused b: its diff changes scripts/secret-scan.sh" "$out"
[ ! -e "$T/linked-lane-script-ran" ] && ok "the lane's script never ran under the main checkout's hook" ||
  bad "the lane's script ran inside the main checkout's hook"
# A hooksPath that is set but holds no hook merges, and says that nothing gated it.
git -C "$main" config core.hooksPath nowhere
out=$(l integrate "$R" a 2>&1)
has "a set hooksPath with no hook is named in a note" "note: core.hooksPath is nowhere, which holds no pre-commit hook" "$out"
has "the lane merges without a hook" "merged a" "$out"
# A relative core.hooksPath: the hook of the linked worktree the run lives in comes first; the main checkout's only when
# root has no executable one. integrate says which file it is.
git -C "$main" config core.hooksPath myhooks
mkdir -p "$main/myhooks" "$repo/myhooks"
printf '#!/bin/sh\necho "main hook"\nexit 1\n' > "$main/myhooks/pre-commit"
printf '#!/bin/sh\necho "root hook"\nexit 0\n' > "$repo/myhooks/pre-commit"
chmod +x "$main/myhooks/pre-commit" "$repo/myhooks/pre-commit"
work b g.txt 'from b again' 0 DONE
git -C "$repo/.worktrees/run/b" reset -q --hard "$base"
work b g.txt 'from b again' 0 DONE
out=$(l integrate "$R" b 2>&1)
has "root's hook runs before the main checkout's" "merged b" "$out"
has "integrate names the hook file" "note: pre-commit hook file: $repo/myhooks/pre-commit" "$out"
expect "root's hook is what ran" "root hook" "$(grep hook "$R/hook-b.txt")"
chmod -x "$repo/myhooks/pre-commit"
git -C "$repo" worktree remove "$repo/.worktrees/run/_integrate"
git -C "$repo" branch -q -D integrate/run
out=$(l integrate "$R" b 2>&1)
has "a root hook git would skip leaves the main checkout's" "refused b: pre-commit hook exited 1" "$out"
has "and names that file" "note: pre-commit hook file: $main/myhooks/pre-commit" "$out"
git -C "$main" config core.hooksPath /dev/null

# A git config that cannot be read is not "no hooksPath": integrate stops.
mkdir -p "$T/badconfig"
printf '#!/bin/sh\ncase " $* " in *" config --type=path "*) echo "fatal: bad config" >&2; exit 128 ;; esac\nexec "%s" "$@"\n' \
  "$(command -v git)" > "$T/badconfig/git"
chmod +x "$T/badconfig/git"
err=$(PATH="$T/badconfig:$PATH" python3 -I "$lanes" integrate "$R" a 2>&1)
expect "integrate stops when git config fails" 1 $?
has "it says which setting it could not read" "cannot read core.hooksPath: git config exited 128: fatal: bad config" "$err"

# A hook that runs a manager (pre-commit) is decided by the base's config text: the script its entry names is refused too.
withpcc=1
mkinteg hookpcc
withpcc=
git -C "$repo" config --unset core.hooksPath
printf '#!/bin/sh\necho "hook ran"\nexit 0\n' > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
printf 'print(2)\n' > "$repo/.worktrees/run/a/scripts/x.py"
work a f.txt 'from a' 0 DONE
out=$(l integrate "$R" a 2>&1)
has "a lane that rewrote a script the base's pre-commit config runs is refused" "refused a: its diff changes scripts/x.py, a file the base's pre-commit hook names" "$out"
work b README.md 'docs' 0 DONE
out=$(l integrate "$R" b 2>&1)
has "a lane adding README.md merges though a committed yarn plugin names it" "merged b" "$out"
git -C "$repo" config core.hooksPath /dev/null
fi

if part scan; then
# A scanner's inline suppression on a line the lane adds lets its secret past the hook: refused before the hook runs.
mkinteg hooksuppress
# The gitleaks marker is split so this file does not trip CI's gate on added markers.
work a f.txt 'aws_key = "SECRET" # gitleaks:''allow' 0 DONE
work b g.txt 'x = "SECRET" // GGIGNORE' 0 DONE
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a b 2>&1)
has "a lane that adds a gitleaks allow marker is refused" "refused a: its diff adds a scanner suppression comment (gitleaks:""allow) in f.txt" "$out"
has "the marker is matched in any letter case" "refused b: its diff adds a scanner suppression comment (ggignore) in g.txt" "$out"
expect "the hook did not run for the suppressing lane" "" "$(cat "$R/hook-a.txt" 2>/dev/null)"
git -C "$repo" config core.hooksPath /dev/null

# The hook runs on the base's files with only the index holding the lane's commit: a script the lane rewrote (even one the
# screen cannot name, here behind `cd tools`) is not what runs, and the staged diff still shows the lane's secret.
withscan=1
mkinteg hookbase
withscan=
printf 'touch "%s"\nexit 0\n' "$T/lane-scan-ran" > "$repo/.worktrees/run/a/tools/scan.sh"
work a f.txt 'SECRET token' 0 DONE
git -C "$repo" config --unset core.hooksPath
printf '#!/bin/sh\ncd tools && sh scan.sh\n' > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
expect "a lane that rewrote a script behind cd is refused by the base's script" 1 $?
has "the base's scan ran and refused" "refused a: pre-commit hook exited 1" "$out"
has "the base's scan output is kept" "base scan: secret found" "$(cat "$R/hook-a.txt" 2>/dev/null)"
[ ! -e "$T/lane-scan-ran" ] && ok "the lane's rewritten script never ran" || bad "the lane's script ran inside the hook"
git -C "$repo" config core.hooksPath /dev/null

# The design, pinned: the index is the lane's, the files on disk are the base's.
mkinteg hookdesign
work a g.txt 'from a' 0 DONE
git -C "$repo" config --unset core.hooksPath
printf '#!/bin/sh\necho "names: $(git diff --cached --name-only | tr "\\n" " ")"\nf=$(git diff --cached --name-only | grep -v code)\necho "staged: $(git show ":$f")"\necho "disk: $(cat "$f")"\nexit 0\n' > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
has "the staged diff names the lane's changed files" "names: code.txt g.txt" "$(cat "$R/hook-a.txt" 2>/dev/null)"
has "the staged blob is the lane's" "staged: from a" "$(cat "$R/hook-a.txt" 2>/dev/null)"
has "the file on disk is the base's" "disk: one" "$(cat "$R/hook-a.txt" 2>/dev/null)"
git -C "$repo" config core.hooksPath /dev/null

# Scanner allowlists the screen refuses: .gitallowed, and nosemgrep / nosec comments on added lines (not nosecret).
mkinteg hookallow
work a f.txt 'from a' 0 DONE
printf 'SECRET\n' > "$repo/.worktrees/run/a/.gitallowed"
commit "$repo/.worktrees/run/a" "lane a allows its secret"
work b g.txt 'token = "x"  # nosemgrep' 0 DONE
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a b 2>&1)
has "a lane adding .gitallowed is refused as hook config" "refused a: its diff changes .gitallowed" "$out"
has "a lane adding a nosemgrep comment is refused" "refused b: its diff adds a scanner suppression comment (nosemgrep) in g.txt" "$out"
hookwordmatch() { python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print("refused" if m.SUPPRESSION_WORDS.search(sys.argv[2]) else "allowed")' "$lanes" "$1"; }
git -C "$repo" config core.hooksPath /dev/null
mkinteg hooknosec
work a f.txt 'nosecret is just a word' 0 DONE
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
has "a line with nosecret is not refused" "merged a" "$out"
expect "a nosec comment is a suppression" refused "$(hookwordmatch 'x = 1  # nosec')"
expect "nosecret is not a suppression" allowed "$(hookwordmatch 'nosecret is a word')"
for c in 'x = 1  # nosem' 'k = "v"  # pragma:allowlist secret' 'k = "v"  # pragma: allowlist-secret' \
  'k = "v"  # pragma: whitelist secret' '# pragma: allowlist nextline secret'; do
  expect "'$c' is a suppression" refused "$(hookwordmatch "$c")"
done
git -C "$repo" config core.hooksPath /dev/null

# A support text the budget or file cap cut short refuses the lane instead of screening a part of it.
withhusky=1
mkinteg hookcap
withhusky=
work a f.txt 'from a' 0 DONE
printf '#!/bin/sh\nexit 0\n' > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
out=$(python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
cfg, root, rel = m.load(sys.argv[2])
tip = m.git(root, "rev-parse", "refs/heads/lanes/run/a")[1].strip()
print("whole:", m.hook_support_text(root, cfg["base"], ".git/hooks/pre-commit")[2])
m.SUPPORT_FILES = 0
print("capped:", m.hook_support_text(root, cfg["base"], ".git/hooks/pre-commit")[2])
print(m.hook_problem(sys.argv[2], root, cfg, "a", tip, sys.argv[3]))' "$lanes" "$R" "$repo/.git/hooks/pre-commit" 2>&1)
has "the support text read in full is complete" "whole: True" "$out"
has "the support text cut by the file cap is incomplete" "capped: False" "$out"
has "a cut support text refuses the lane" "cannot read the files behind the pre-commit hook in full" "$out"

# git 2.54 runs hooks defined in config (hook.<name>.event); integrate cannot run them, and says so.
mkinteg hookevent
work a f.txt 'from a' 0 DONE
git -C "$repo" config hook.lint.event pre-commit
git -C "$repo" config hook.lint.command 'true'
out=$(l integrate "$R" a 2>&1)
has "a config-defined pre-commit hook is reported as not run" "hook.lint.event" "$out"
has "the report says it is not run" "not run" "$out"
git -C "$repo" config --unset hook.lint.event
out=$(l integrate "$R" a 2>&1)
hasnt "no report without a config-defined hook" "hook.lint.event" "$out"
git -C "$repo" config --unset hook.lint.command

# LANES-03: git diffs a file starting with a NUL byte as binary and a staged secret scan reads ~0 bytes of it; such a file is
# refused before the hook runs, unless it is an image-like binary with no secret pattern in it. The key is assembled from pieces.
key="AKIA""ABCDEFGHIJKLMNOP"
mkinteg hookbinary
work a f.txt 'from a' 0 DONE
printf '\000\n[default]\naws_access_key_id = %s\n' "$key" > "$repo/.worktrees/run/a/creds.ini"
commit "$repo/.worktrees/run/a" "lane a adds a NUL-prefixed creds file"
work b g.txt 'from b' 0 DONE
printf '\211PNG\r\n\032\n\000\000\000\rIHDR\000\000\000\001' > "$repo/.worktrees/run/b/logo.png"
commit "$repo/.worktrees/run/b" "lane b adds a png"
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a b 2>&1)
has "a NUL-prefixed file holding a key is refused" "refused a: its diff adds a binary file outside the allowed extensions (creds.ini)" "$out"
expect "the hook did not run for the NUL-prefixed lane" "" "$(cat "$R/hook-a.txt" 2>/dev/null)"
has "a lane that adds a png still merges" "merged b" "$out"
git -C "$repo" config core.hooksPath /dev/null
mkinteg hookbinary2
work a f.txt 'from a' 0 DONE
printf '\211PNG\r\n\032\n\000\000%s\000' "$key" > "$repo/.worktrees/run/a/icon.png"
commit "$repo/.worktrees/run/a" "lane a hides a key in a png"
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
has "a png holding a key pattern is refused" "refused a: its diff adds a binary file holding a secret pattern (icon.png)" "$out"
git -C "$repo" config core.hooksPath /dev/null

# LANES-03 review: a text file under an image extension, other token shapes, UTF-16 keys and compressed formats.
binrefused() { # NAME FILE WANT CONTENT-COMMAND: one lane adds FILE written by the shell command, integrate output must hold WANT
  mkinteg "$1"
  work a f.txt 'from a' 0 DONE
  (cd "$repo/.worktrees/run/a" && eval "$4")
  commit "$repo/.worktrees/run/a" "lane a adds $2"
  git -C "$repo" config --unset core.hooksPath
  secrethook "$repo/.git/hooks/pre-commit"
  out=$(l integrate "$R" a 2>&1)
  has "$1" "$3" "$out"
  git -C "$repo" config core.hooksPath /dev/null
}
secret="refused a: its diff adds a binary file holding a secret pattern"
binrefused "a text png holding a key is refused" k.png "$secret (k.png)" "printf 'key=%s\n' '$key' > k.png"
pat="github_pat_""AAAAAAAAAAAAAAAAAAAAAAAAAAAA"
binrefused "a binary png holding a github_pat token is refused" t.png "$secret (t.png)" "printf '\211PNG\000%s\000' '$pat' > t.png"
ant="sk-ant-""api03-abcdefghijklmnopqrstuvwxyz"
binrefused "a binary png holding an sk-ant token is refused" t.png "$secret (t.png)" "printf '\211PNG\000%s\000' '$ant' > t.png"
live="sk_""live_abcdefghijklmnopqrstuvwx"
binrefused "a binary png holding a live key is refused" t.png "$secret (t.png)" "printf '\211PNG\000%s\000' '$live' > t.png"
npmt="npm_""abcdefghijklmnopqrstuvwxyz0123456789"
binrefused "a binary png holding an npm token is refused" t.png "$secret (t.png)" "printf '\211PNG\000%s\000' '$npmt' > t.png"
glp="glpat-""abcdefghijklmnopqrst"
binrefused "a binary png holding a gitlab token is refused" t.png "$secret (t.png)" "printf '\211PNG\000%s\000' '$glp' > t.png"
# LANES-07: integrate scans with the guard's own SECRET (read from guard_core.py), so every shape it knows is refused.
text="refused a: its diff adds a text file holding a secret pattern"
binrefused "a Google API key is refused" g.txt "$text (g.txt)" "printf 'k=%s\n' 'AI''zaSyA1234567890abcdefghijklmnopqrstuv' > g.txt"
binrefused "a JWT is refused" j.txt "$text (j.txt)" "printf 'jwt %s\n' 'ey''JhbGciOiJIUzI1NiJ9.ey''JzdWIiOiIxMjM0NTY3ODkwIn0.abc' > j.txt"
binrefused "a Bearer token is refused" b.txt "$text (b.txt)" "printf 'Authorization: Bear''er abcdefghijklmnopqrstuvwxyz012345\n' > b.txt"
binrefused "a Slack webhook is refused" s.txt "$text (s.txt)" "printf 'https://hooks.sl''ack.com/services/T0123/B0123/abcdef\n' > s.txt"
binrefused "URL credentials are refused" u.txt "$text (u.txt)" "printf 'db=postgres://app:hunter22x@db.example.com/x\n' > u.txt"
binrefused "a password= value is refused" p.txt "$text (p.txt)" "printf 'pass''word=correcthorse9\n' > p.txt"
binrefused "a utf-16 key in a png is refused" u.png "$secret (u.png)" "printf '\211PNG\000' > u.png; printf '%s' '$key' | iconv -f utf-8 -t utf-16le >> u.png"
binrefused "a utf-16be key in a png is refused" v.png "$secret (v.png)" "printf '\211PNG\000' > v.png; printf '%s' '$key' | iconv -f utf-8 -t utf-16be >> v.png"
binrefused "a zip is refused" z.zip "refused a: its diff adds a binary file outside the allowed extensions (z.zip)" "printf 'PK\003\004\000\000' > z.zip"
binrefused "a pdf is refused" d.pdf "refused a: its diff adds a binary file outside the allowed extensions (d.pdf)" "printf '%%PDF-1.4\000\000' > d.pdf"

# GUARD-13: a path scanner (gitleaks' allowlist) skips lockfiles, `*.bin` and `*.gltf` by name, so every changed text file is read.
binrefused "a text package-lock.json holding a key is refused" package-lock.json \
  "refused a: its diff adds a text file holding a secret pattern (package-lock.json)" "printf '{\"k\": \"%s\"}\n' '$key' > package-lock.json"
binrefused "a text m.bin holding a key is refused" m.bin "$secret (m.bin)" "printf 'key=%s\n' '$key' > m.bin"
binrefused "a text s.gltf holding a key is refused" s.gltf "$secret (s.gltf)" "printf 'key=%s\n' '$key' > s.gltf"
binrefused "a text notes.lock holding a key is refused" notes.lock \
  "refused a: its diff adds a text file holding a secret pattern (notes.lock)" "printf 'key=%s\n' '$key' > notes.lock"
mkinteg lockclean
work a f.txt 'from a' 0 DONE
printf 'plain=1\n' > "$repo/.worktrees/run/a/notes.lock"
commit "$repo/.worktrees/run/a" "lane a adds a clean lockfile"
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
has "a clean text lockfile still merges" "merged a" "$out"
hasnt "a clean text lockfile is not called a secret" "secret pattern" "$out"
git -C "$repo" config core.hooksPath /dev/null
# Review round 1, A6: a submodule gitlink (mode 160000) is no file to read; adding or bumping one is not "cannot read the changed files"
mkinteg gitlink
work a f.txt 'from a' 0 DONE
git init -q "$repo/.worktrees/run/a/sub"
git -C "$repo/.worktrees/run/a/sub" commit -q --allow-empty -m "sub"
git -C "$repo/.worktrees/run/a" add sub 2>/dev/null
git -C "$repo/.worktrees/run/a" commit -q -m "lane a adds a submodule"
git -C "$repo" config --unset core.hooksPath
secrethook "$repo/.git/hooks/pre-commit"
out=$(l integrate "$R" a 2>&1)
hasnt "a submodule gitlink is not an unreadable file" "cannot read the changed files" "$out"
has "a lane that adds a submodule gitlink merges" "merged a" "$out"
git -C "$repo" config core.hooksPath /dev/null
# ... a commit with more changed files than SCAN_FILES_MAX is refused, not partly read
mkinteg scancap
work a f.txt 'from a' 0 DONE
printf 'one\n' > "$repo/.worktrees/run/a/o1.txt"
printf 'two\n' > "$repo/.worktrees/run/a/o2.txt"
commit "$repo/.worktrees/run/a" "lane a adds two files"
out=$(python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.SCAN_FILES_MAX = 1
cfg, root, rel = m.load(sys.argv[2])
tip = m.git(root, "rev-parse", "refs/heads/lanes/run/a")[1].strip()
print(m.added_binary(root, tip, set()))' "$lanes" "$R" 2>&1)
has "a commit past the file cap is refused" "more than 1 changed files to read for the secret scan" "$out"

# LANES-04: a hook that writes staged files to disk before it runs decides its verdict on lane files; integrate names the kind.
hookkind() { # NAME TEXT: a base hook holding TEXT after `exit 0`, and integrate's output for one clean lane
  mkinteg "$1"
  work a f.txt 'from a' 0 DONE
  git -C "$repo" config --unset core.hooksPath
  printf '#!/bin/sh\necho "hook ran"\nexit 0\n%s\n' "$2" > "$repo/.git/hooks/pre-commit"
  chmod +x "$repo/.git/hooks/pre-commit"
  out=$(l integrate "$R" a 2>&1)
  git -C "$repo" config core.hooksPath /dev/null
}
hookkind hookmat1 'pre-commit run --from-ref HEAD --to-ref HEAD'
has "a pre-commit framework hook is named in a note" "note: the base's pre-commit hook runs the pre-commit framework" "$out"
has "the note says the files are written to disk" "writes staged files to disk" "$out"
has "the lane still merges" "merged a" "$out"
hookkind hookmat2 'npx lint-staged'
has "a lint-staged hook is named in a note" "note: the base's pre-commit hook runs lint-staged" "$out"
hookkind hookmat3 'git stash push --keep-index -q'
has "a git stash --keep-index hook is named in a note" "note: the base's pre-commit hook runs git stash --keep-index" "$out"
hookkind hookmat4 'git checkout-index -a -f'
has "a git checkout-index hook is named in a note" "note: the base's pre-commit hook runs git checkout-index" "$out"
hookkind hookmat5 'git checkout -- .'
has "a git checkout -- . hook is named in a note" "note: the base's pre-commit hook runs git checkout -- ." "$out"
hookkind hookmat6 'echo plain'
hasnt "a hook that writes nothing to disk gets no note" "note: the base's pre-commit hook" "$out"

# A hook that outlives its timeout takes its children with it.
mkinteg hooktimeout
work a f.txt 'from a' 0 DONE
printf '#!/bin/sh\n(sleep 3; touch "%s") &\nsleep 8\n' "$T/hook-child-ran" > "$T/slowhook"
chmod +x "$T/slowhook"
out=$(python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.HOOK_TIMEOUT = 1
cfg, root, rel = m.load(sys.argv[2])
tip = m.git(root, "rev-parse", "refs/heads/lanes/run/a")[1].strip()
print(m.hook_problem(sys.argv[2], root, cfg, "a", tip, sys.argv[3]))' "$lanes" "$R" "$T/slowhook" 2>&1)
has "a hook over its timeout is refused" "ran over" "$out"
sleep 5
[ ! -e "$T/hook-child-ran" ] && ok "the timed-out hook's child was killed with its group" || bad "the timed-out hook's child ran on"
expect "the scratch worktree of a timed-out hook is removed" 0 "$(git -C "$repo" worktree list | grep -c '_hook')"
fi

if part rules; then
mkrepo badcheck
sed 's/"fast_check": "sh check.sh"/&, "check": "sh -c x"/g' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
l launch "$R" > /dev/null 2>&1
expect "a check that opens any command launches: integrate runs it, no lane is granted it" 0 $?
settle
mkrepo gitcheck2
sed 's/"fast_check": "sh check.sh"/&, "check": "git status"/g' "$R/lanes.json" > "$R/lanes.tmp" && mv "$R/lanes.tmp" "$R/lanes.json"
err=$(l launch "$R" 2>&1)
expect "a check that runs git is refused" 1 $?
has "the refusal names the git check" "a: check runs git" "$err"
fi

if part stop; then
# --- stop: killing only the recorded wrapper PID leaves claude running in the lane's group; stop ends the group
mkrepo stopped
: > "$STUB/hold-a"
: > "$STUB/child-a"
rm -f "$STUB/pid-a" "$STUB/childpid-a"
l launch "$R" > /dev/null 2>&1
wa=$(awk '$(1) == "a" { print $(2) }' "$R/pids.txt")
ida=$(awk '$(1) == "a" { print $(3) }' "$R/pids.txt")
# in_group FILE: the PID the stub wrote to FILE, when that process lives in the lane's group.
in_group() {
  p=$(cat "$1" 2>/dev/null)
  case $p in '' | *[!0-9]*) return 1 ;; esac
  [ "$(pgid "$p")" = "$wa" ] && echo "$p"
}
# child_of_a: the PID of the stub's child in the lane's group; it lives while child-a exists.
child_of_a() { in_group "$STUB/childpid-a"; }
child_up() { [ -n "$(child_of_a)" ]; }
# launch returns once the wrapper is spawned, before the stub starts its child: wait until it runs in the lane's group.
within 120 "the stub of lane a did not start its child within 120 s" child_up
kill "$wa"
within 120 "the wrapper of lane a did not end within 120 s" gone "$wa"
out=$(l status "$R")
row=$(printf '%s\n' "$out" | grep -E '^\| (⚠ )?a \|')
has "a lane whose wrapper alone was killed still runs" "| running " "$row"
has "a running lane shows its last action" "Edit f.txt" "$row"
has "status says the wrapper was killed and how to end the lane" "end it with lanes.py stop" "$out"
err=$(l resume "$R" a 2>&1)
expect "resume refuses a lane whose claude outlived its wrapper" 1 $?
has "the refusal says it is still running" "a is still running" "$err"
has "clean keeps a running lane" "keep .worktrees/run/a: the lane is running" "$(l clean "$R")"
# The native claude shows a bare `claude` command line: its child alone, in the lane's group and worktree, still counts.
# An empty $ida once matched every real `claude -p` on the machine and killed the sessions running this test.
case $ida in '' | *[!0-9a-f-]*) bad "lane a has no session id in pids.txt: '$ida'"; exit 1 ;; esac
stub=$(in_group "$STUB/pid-a")
[ -n "$stub" ] || { bad "no stub of lane a in group $wa"; exit 1; }
has "without ps, a lane whose wrapper alone was killed still runs" "| running " \
  "$(nops status "$R" | grep -E '^\| (⚠ )?a \|')"
kill "$stub"
within 120 "the stub of lane a did not end within 120 s" gone "$stub"
has "a lane whose processes show no claude -p still runs in its group and worktree" "| running " \
  "$(l status "$R" | grep -E '^\| (⚠ )?a \|')"
err=$(l resume "$R" a 2>&1)
expect "resume refuses a lane with a process left in its group" 1 $?
has "without ps and lsof, the group and worktree rule still finds the lane" "| running " \
  "$(nops status "$R" | grep -E '^\| (⚠ )?a \|')"
nops resume "$R" a > /dev/null 2>&1
expect "without ps and lsof, resume refuses a lane with a process left in its group" 1 $?
child=$(child_of_a)
[ -n "$child" ] && ok "the lane's child runs in its group" || bad "no child of lane a in group $wa"
nops stop "$R" a > /dev/null 2>&1
expect "without ps, stop exits 0" 0 $?
group_alive "$wa" && bad "stop left a process of lane a" || ok "stop ends every process of the lane"
if [ -n "$child" ] && kill -0 "$child" 2>/dev/null; then bad "stop left the lane's child"; else ok "stop ends the lane's child"; fi
out=$(l status "$R")
has "status shows a stopped lane" "| stopped |" "$(printf '%s\n' "$out" | grep '^| ⚠ a |')"
has "a stopped lane is marked, not called killed" "a: stopped with lanes.py stop" "$out"
has "a stopped lane is resumable" "Resumable: a" "$out"
has "the log marks the stop" "--- stopped " "$(cat "$R/log-a.txt")"
err=$(l stop "$R" a 2>&1)
expect "stop refuses a lane that is not running" 1 $?
has "the refusal says it is not running" "a is not running" "$err"
rm -f "$STUB/hold-a" "$STUB/child-a"
settle

# R-07: a superscript digit is no PID: isdigit() accepts it, int() does not.
mkrepo superscript
l launch "$R" > /dev/null 2>&1
settle
printf 'a ² %s\n' "$(awk '$(1) == "a" { print $(3) }' "$R/pids.txt")" >> "$R/pids.txt"
err=$(l stop "$R" a 2>&1)
hasnt "a superscript PID in pids.txt does not crash stop (R-07)" "Traceback" "$err"
has "stop reads the lane's last valid line (R-07)" "a is not running" "$err"

# R-08: a pids.txt that names no lane is not advice to launch --missing, which refuses it.
mkrepo emptypids
: > "$R/pids.txt"
err=$(l launch "$R" 2>&1)
expect "a launch over an empty pids.txt is refused (R-08)" 1 $?
hasnt "the refusal does not send the user to launch --missing (R-08)" "launch --missing" "$err"
has "the refusal says pids.txt names no lane (R-08)" "names no lane" "$err"

# R-10: stop ends a process of the lane's group that ignores SIGTERM and that no listing by command line or working
# directory finds.
mkrepo orphan
: > "$STUB/hold-a"
: > "$STUB/orphan-a"
rm -f "$STUB/pid-a" "$STUB/orphanpid-a"
l launch "$R" > /dev/null 2>&1
wa=$(awk '$(1) == "a" { print $(2) }' "$R/pids.txt")
orphan_up() { [ "$(pgid "$(cat "$STUB/orphanpid-a" 2>/dev/null)")" = "$wa" ]; }
within 120 "the stub of lane a did not start its orphan within 120 s" orphan_up
orphan=$(cat "$STUB/orphanpid-a")
l stop "$R" a > /dev/null 2>&1
expect "stop of a lane with a SIGTERM-proof group member exits 0 (R-10)" 0 $?
kill -0 "$orphan" 2>/dev/null && bad "stop left a SIGTERM-proof process of the lane's group (R-10)" || ok "stop ends a SIGTERM-proof group member (R-10)"
rm -f "$STUB/hold-a" "$STUB/orphan-a"
settle

# R-09: waiting for a lane to go polls `ps` a few times a second, not ten. A lane that ignores SIGTERM makes stop wait
# the whole 10 s; a stub `ps` counts its calls.
mkrepo pollrate
: > "$STUB/hold-a"
: > "$STUB/ignoreterm-a"
rm -f "$STUB/pid-a"
l launch "$R" > /dev/null 2>&1
wa=$(awk '$(1) == "a" { print $(2) }' "$R/pids.txt")
stub_up() { [ -s "$STUB/pid-a" ]; }
within 120 "the stub of lane a did not start within 120 s" stub_up
mkdir -p "$T/pscount"
printf '#!/bin/sh\necho x >> "%s/pscount.log"\nexec %s "$@"\n' "$T" "$(command -v ps)" > "$T/pscount/ps"
chmod +x "$T/pscount/ps"
rm -f "$T/pscount.log"
PATH="$T/pscount:$PATH" python3 -I "$lanes" stop "$R" a > /dev/null 2>&1
expect "stop of a SIGTERM-proof lane exits 0 (R-09)" 0 $?
calls=$(grep -c x "$T/pscount.log")
[ "$calls" -le 60 ] && ok "stop lists processes at most 60 times in 10 s (R-09)" || bad "stop ran ps $calls times in its 10 s wait (R-09)"
# P2: the wait polls the PIDs it knows, not the whole process table: the listing at the start, one recheck after each wait.
[ "$calls" -le 6 ] && ok "stop lists the process table at most 6 times in its 10 s wait (P2)" || bad "stop listed the process table $calls times in its 10 s wait (P2)"
rm -f "$STUB/hold-a" "$STUB/ignoreterm-a"
settle

# P2: one process listing and one git-dir lookup per command, one git for all the hashes, however many lanes there are.
mkrepo perf
l launch "$R" > /dev/null 2>&1
settle
for lane in a b; do
  mkdir -p "$repo/.worktrees/run/$lane/docs/plans/lanes/run"
  printf 'DONE\n' > "$repo/.worktrees/run/$lane/docs/plans/lanes/run/REPORT-$lane.md"
done
mkdir -p "$T/perfcount"
printf '#!/bin/sh\necho x >> "%s/pscalls.log"\nexec %s "$@"\n' "$T" "$(command -v ps)" > "$T/perfcount/ps"
printf '#!/bin/sh\necho "$*" >> "%s/gitcalls.log"\nexec %s "$@"\n' "$T" "$(command -v git)" > "$T/perfcount/git"
chmod +x "$T/perfcount/ps" "$T/perfcount/git"
# counted CMD...: runs lanes.py CMD with the counting stubs first on PATH, after clearing their logs
counted() { rm -f "$T/pscalls.log" "$T/gitcalls.log"; : > "$T/pscalls.log"; : > "$T/gitcalls.log"; PATH="$T/perfcount:$PATH" python3 -I "$lanes" "$@" > "$T/counted.out" 2>&1; }
counted status "$R"
expect "status lists the process table once for two lanes (P2)" 1 "$(grep -c x "$T/pscalls.log")"
expect "status asks for the git dir once for two lanes (P2)" 1 "$(grep -c 'rev-parse --git-common-dir' "$T/gitcalls.log")"
expect "status hashes the four launch files with one git (P2)" 1 "$(grep -c 'hash-object' "$T/gitcalls.log")"
counted clean "$R"
expect "clean lists the process table once for two lanes (P2)" 1 "$(grep -c x "$T/pscalls.log")"
counted conflicts "$R"
expect "conflicts lists the process table once for two lanes (P2)" 1 "$(grep -c x "$T/pscalls.log")"
# a file hashes.txt names that is gone is still reported as changed: git stops at it, so each file is asked on its own
rm "$R/prompt-b.md"
has "a deleted launch file is still reported changed (P2)" "changed since launch: docs/plans/lanes/run/prompt-b.md" "$(l status "$R")"

# P2: read_log skips a user or system event undecoded and gives the same answer as reading every line. The reference is
# the former implementation, verbatim.
cat > "$T/readlog.py" <<'PY'
import importlib.util, json, re, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
number, action_of = m.number, m.action_of


def old_read_log(path):
    log = {"cost": None, "code": None, "result": None, "last": "", "stopped": False, "action": "", "turns": None}
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            lines = f.read().splitlines()
    except OSError:
        return log
    totals, messages = {}, set()
    for line in lines:
        if line.startswith("--- resumed "):
            log.update(code=None, result=None, last="", stopped=False, action="", turns=None)
            messages = set()
            continue
        if line.startswith("--- stopped "):
            log["stopped"] = True
            continue
        rest = line.strip()
        brace = rest.find("{")
        if brace >= 0:
            try:
                obj, end = json.JSONDecoder().raw_decode(rest[brace:])
            except ValueError:
                obj = None
            if isinstance(obj, dict) and isinstance(obj.get("type"), str):
                rest = rest[brace + end:].strip()
                if obj["type"] == "assistant":
                    message = obj.get("message")
                    mid = message.get("id") if isinstance(message, dict) else None
                    messages.add(mid if isinstance(mid, str) and mid else "#%d" % len(messages))
                    log["action"] = action_of(obj) or log["action"]
                    log["turns"] = len(messages)
            if isinstance(obj, dict) and obj.get("type") == "result":
                log["result"] = obj
                if number(obj.get("num_turns")):
                    log["turns"] = int(obj["num_turns"])
                cost = obj.get("total_cost_usd")
                if number(cost):
                    sid = str(obj.get("session_id") or "")
                    totals[sid] = max(totals.get(sid, 0), cost)
        m_ = re.fullmatch(r"EXIT=(\d+)", rest)
        if m_:
            log["code"] = int(m_.group(1))
        elif rest:
            log["last"] = rest
    log["cost"] = sum(totals.values()) if totals else None
    return log


def event(kind, **more):
    return json.dumps(dict(type=kind, **more), separators=(",", ":"))


blob = "x" * 20000
lines = [event("system", subtype="init", session_id="s1")]
for n in range(1, 301):
    lines.append(event("assistant", message={"id": "m%d" % n, "content": [{"type": "tool_use", "name": "Read", "input": {"file_path": "f%d" % n}}]}))
    lines.append(event("user", message={"content": [{"type": "tool_result", "content": blob}]}))
lines += [event("assistant", message={"content": [{"type": "text", "text": "no id"}]}) + " trailing words",
          '{"type": "user", "message": "spaced"}', "{not json", "plain text line",
          event("user", message={"content": "a\u2028b"}).replace("\\u2028", "\u2028"),
          event("result", subtype="success", session_id="s1", num_turns=301, total_cost_usd=1.25, result="first"),
          "EXIT=3", "--- stopped 2030-01-01T08:00:00Z", "--- resumed 2030-01-01T09:00:00Z",
          event("system", subtype="init", session_id="s1"),
          event("assistant", message={"id": "r1", "content": [{"type": "tool_use", "name": "Bash", "input": {"command": "ls"}}]}),
          event("user", message={"content": "tail"}),
          event("result", subtype="success", session_id="s1", num_turns=3, total_cost_usd=2.5, result="second"),
          "EXIT=0", event("user", message={"content": "cut"})[:-1]]
path = sys.argv[2]
with open(path, "w", encoding="utf-8") as f:
    f.write("\n".join(lines))  # no newline at the end: the log was cut inside its last event, which still ends in `}`
decoded = [0]
real = json.JSONDecoder.raw_decode


def counting(self, *a, **k):
    decoded[0] += 1
    return real(self, *a, **k)


json.JSONDecoder.raw_decode = counting
got = m.read_log(path)
json.JSONDecoder.raw_decode = real
want = old_read_log(path)
print("same" if got == want else "differs: %r != %r" % (got, want))
print("decoded few" if decoded[0] < 330 else "decoded %d lines" % decoded[0])
print("missing log" if m.read_log(path + ".none") == old_read_log(path + ".none") else "missing log differs")
PY
out=$(python3 -I "$T/readlog.py" "$lanes" "$T/events.log" 2>&1)
has "read_log answers as reading every line does (P2)" "same" "$out"
has "read_log does not decode the user and system events (P2)" "decoded few" "$out"
has "read_log of a missing file answers as before (P2)" "missing log" "$out"
hasnt "read_log of a missing file is no difference (P2)" "differs" "$out"

# P2: a git that stalls on the integrate scan path (a diff, a show, a tree listing) is killed at READ_TIMEOUT and the lane is
# refused as unreadable, not waited for.
mkdir -p "$T/stallgit"
cat > "$T/stallgit/git" <<'SH'
#!/bin/sh
case " $* " in *" --numstat "*) printf '1\t1\tf.txt\0'; exit 0 ;; esac
for a in "$@"; do
  case $a in
    show | diff | ls-tree) exec sleep 8 ;;
  esac
done
exit 0
SH
chmod +x "$T/stallgit/git"
cat > "$T/stallgit.py" <<'PY'
import importlib.util, sys, time
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.READ_TIMEOUT = 1
root = sys.argv[2]
for name, call in (("added_suppression", lambda: m.added_suppression(root, "c")),
                   ("added_binary", lambda: m.added_binary(root, "c", set())),
                   ("hook_support_text", lambda: m.hook_support_text(root, "b", ".git/hooks/pre-commit")[2])):
    t = time.time()
    got = call()
    print(name, got, "fast" if time.time() - t < 5 else "slow")
PY
out=$(PATH="$T/stallgit:$PATH" python3 -I "$T/stallgit.py" "$lanes" "$T/slowdir" 2>"$T/stallgit.err")
has "a stalled git diff is unreadable, not waited for (P2)" "added_suppression None fast" "$out"
has "a stalled git show is unreadable, not waited for (P2)" "added_binary None fast" "$out"
has "a stalled tree listing leaves the hook's support text incomplete (P2)" "hook_support_text False fast" "$out"
has "the timeout names the operation (P2)" "git diff --no-renames timed out after 1 s" "$(cat "$T/stallgit.err")"

# P3: the integration worktree and branch are named in one place, from the run's name.
out=$(python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(*m.integration_paths("/r", "/x/y/run-1"))' "$lanes" 2>&1)
expect "integration_paths names the worktree and the branch from the run (P3)" "/r/.worktrees/run-1/_integrate integrate/run-1" "$out"

# --- launch --missing: a launch that stopped at a lane that could not start, then the rest
mkrepo missing
mkdir "$R/log-b.txt"
err=$(l launch "$R" 2>&1)
expect "a lane that cannot start fails the launch" 1 $?
has "the failure names the lanes started before it and the way on" "started before it: a; " "$err"
has "the failure names launch --missing" "launch --missing" "$err"
rmdir "$R/log-b.txt"
err=$(l launch "$R" 2>&1)
expect "a plain second launch still refuses" 1 $?
has "the refusal names launch --missing" "launch --missing" "$err"
printf 'changed\n' >> "$R/LANES.md"
err=$(l launch "$R" --missing 2>&1)
expect "launch --missing refuses after a changed file" 1 $?
has "the refusal names the changed file" "changed since launch: docs/plans/lanes/run/LANES.md" "$err"
printf '# Lanes\n' > "$R/LANES.md"
l launch "$R" --missing > /dev/null 2>&1
expect "launch --missing exits 0" 0 $?
settle
expect "launch --missing starts only the lane that did not start" "1 1" \
  "$(grep -c '^a ' "$R/pids.txt") $(grep -c '^b ' "$R/pids.txt")"
expect "the missing lane ran" "EXIT=0" "$(tail -1 "$R/log-b.txt")"
err=$(l launch "$R" --missing 2>&1)
expect "launch --missing with every lane started exits 1" 1 $?
has "the refusal says every lane has started" "every lane of" "$err"

# --- clean: a plan that changes nothing, then --apply; dirty worktrees and branches with commits stay
mkrepo clean
git -C "$repo" worktree add -q "$repo/.worktrees/run/c" -b lanes/run/c "$base"
l launch "$R" > /dev/null 2>&1
settle
printf 'dirty\n' > "$repo/.worktrees/run/a/f.txt"
mkdir -p "$repo/.worktrees/run/b/docs/plans/lanes/run"
printf 'BLOCKED\n' > "$repo/.worktrees/run/b/docs/plans/lanes/run/REPORT-b.md"
printf 'from c\n' > "$repo/.worktrees/run/c/g.txt"
commit "$repo/.worktrees/run/c" "lane c"
out=$(l clean "$R")
expect "the clean plan exits 0" 0 $?
has "clean keeps a worktree with uncommitted changes" "keep .worktrees/run/a: uncommitted changes" "$out"
has "clean removes a clean worktree and its empty branch" "remove .worktrees/run/b (branch lanes/run/b has no commit past the base: deleted" "$out"
has "clean keeps a branch with commits" "remove .worktrees/run/c (branch lanes/run/c kept: commits past the base: 1" "$out"
[ -d "$repo/.worktrees/run/b" ] && ok "the clean plan changes nothing" || bad "the clean plan removed a worktree"
l clean "$R" --apply > /dev/null 2>&1
expect "clean --apply exits 0" 0 $?
[ ! -e "$repo/.worktrees/run/b" ] && ok "clean --apply removes the stopped lane's worktree" || bad "worktree b is still there"
[ -d "$repo/.worktrees/run/a" ] && ok "clean --apply keeps the dirty worktree" || bad "the dirty worktree a was removed"
expect "clean --apply deletes the empty branch and keeps the others" "lanes/run/a lanes/run/c" \
  "$(git -C "$repo" for-each-ref --format='%(refname:short)' 'refs/heads/lanes/run/' | tr '\n' ' ' | sed 's/ $//')"
expect "clean --apply keeps the lane's report in the run directory" "BLOCKED" "$(cat "$R/REPORT-b.md" 2>/dev/null)"

# --- clean --apply keeps a worktree whose HEAD left the lane branch: commits there are not counted on that branch, and on a
# detached HEAD no ref holds them once the worktree is gone
mkrepo detached
l launch "$R" > /dev/null 2>&1
settle
git -C "$repo/.worktrees/run/a" checkout -q --detach
printf 'detached work\n' > "$repo/.worktrees/run/a/f.txt"
commit "$repo/.worktrees/run/a" "detached work"
git -C "$repo/.worktrees/run/b" checkout -q -b side
out=$(l clean "$R" --apply 2>&1)
has "clean keeps a worktree on a detached HEAD and says why" "keep .worktrees/run/a: HEAD is not on lanes/run/a" "$out"
has "clean keeps a worktree on another branch and says why" "keep .worktrees/run/b: HEAD is not on lanes/run/b" "$out"
expect "the detached commit is still checked out" "detached work" "$(git -C "$repo/.worktrees/run/a" log -1 --format=%s 2>/dev/null)"
expect "clean --apply deletes no branch of a worktree it keeps" "lanes/run/a lanes/run/b" \
  "$(git -C "$repo" for-each-ref --format='%(refname:short)' 'refs/heads/lanes/run/' | tr '\n' ' ' | sed 's/ $//')"

# --- clean --apply keeps a lane worktree that holds another registered worktree: its status does not show the ignored
# .worktrees/ directory, so removing it would delete the inner one's uncommitted files
mkrepo nested
l launch "$R" > /dev/null 2>&1
settle
git -C "$repo/.worktrees/run/a" worktree add -q "$repo/.worktrees/run/a/.worktrees/in" -b inner "$base"
printf 'uncommitted work\n' > "$repo/.worktrees/run/a/.worktrees/in/new.txt"
out=$(l clean "$R" --apply 2>&1)
has "clean says why it keeps a worktree that holds another" "keep .worktrees/run/a: it holds another worktree" "$out"
expect "clean --apply keeps the inner worktree's uncommitted file" "uncommitted work" \
  "$(cat "$repo/.worktrees/run/a/.worktrees/in/new.txt" 2>/dev/null)"
[ ! -e "$repo/.worktrees/run/b" ] && ok "clean --apply still removes a lane that holds no worktree" || bad "worktree b is still there"
# The comparison is by device and inode, not by path text: another spelling of the lane's directory finds the same.
ln -s "$repo/.worktrees/run/a" "$T/nested-alias"
has "another spelling of the directory finds the inner worktree" "it holds another worktree" "$(python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.holds_worktree(sys.argv[2], sys.argv[3]))' "$lanes" "$repo" "$T/nested-alias" 2>&1)"
# ... integrate's own removal of the scratch worktree keeps it too
git -C "$repo" worktree add -q --detach "$repo/.worktrees/run/_hook" "$base"
git -C "$repo" worktree add -q "$repo/.worktrees/run/_hook/.worktrees/in" -b inner-hook "$base"
printf 'uncommitted work\n' > "$repo/.worktrees/run/_hook/.worktrees/in/new.txt"
has "clean keeps a scratch worktree that holds another" "keep .worktrees/run/_hook: it holds another worktree" "$(l clean "$R" 2>&1)"
l integrate "$R" b > /dev/null 2>&1
l clean "$R" --apply > /dev/null 2>&1
expect "integrate and clean --apply keep the worktree inside _hook" "uncommitted work" \
  "$(cat "$repo/.worktrees/run/_hook/.worktrees/in/new.txt" 2>/dev/null)"

# --- clean --apply: a report that is a symlink, or over 1 MiB, is never copied out and its worktree stays
mkrepo badreport
l launch "$R" > /dev/null 2>&1
settle
printf 'secret\n' > "$T/outside.txt"
mkdir -p "$repo/.worktrees/run/a/docs/plans/lanes/run" "$repo/.worktrees/run/b/docs/plans/lanes/run"
ln -s "$T/outside.txt" "$repo/.worktrees/run/a/docs/plans/lanes/run/REPORT-a.md"
head -c 1100000 /dev/zero > "$repo/.worktrees/run/b/docs/plans/lanes/run/REPORT-b.md"
err=$(l clean "$R" --apply 2>&1 > /dev/null)
expect "clean --apply exits 1 when a report cannot be copied" 1 $?
has "clean names the lane whose report is a symlink" "kept .worktrees/run/a: its report could not be copied" "$err"
has "clean names the lane whose report is over 1 MiB" "kept .worktrees/run/b: its report could not be copied" "$err"
[ -d "$repo/.worktrees/run/a" ] && [ -d "$repo/.worktrees/run/b" ] && ok "clean --apply keeps both worktrees" || bad "a worktree with an uncopyable report was removed"
[ ! -e "$R/REPORT-a.md" ] && [ ! -e "$R/REPORT-b.md" ] && ok "clean --apply writes no report for either" || bad "an uncopyable report reached the run directory"

# --- a killed integrate leaves its hook running and a _hook worktree: the next integrate ends both and goes on
mkinteg killed
work a f.txt 'from a' 0 DONE
git -C "$repo" config --unset core.hooksPath
: > "$T/slow-hook"
printf '#!/bin/sh\nif mkdir "%s" 2>/dev/null; then\n  echo $$ > "%s"\n  while [ -e "%s" ]; do sleep 0.1; done\nfi\nexit 0\n' \
  "$T/first-hook" "$T/killed-hook-pid" "$T/slow-hook" > "$repo/.git/hooks/pre-commit"
chmod +x "$repo/.git/hooks/pre-commit"
python3 -I "$lanes" integrate "$R" a > /dev/null 2>&1 &
integrating=$!
busy="$busy $integrating"
hook_up() { [ -s "$T/killed-hook-pid" ]; }
within 120 "the hook of the integrate to kill did not start within 120 s" hook_up
kill "$integrating"
wait "$integrating" 2>/dev/null
orphan=$(cat "$T/killed-hook-pid")
kill -0 "$orphan" 2>/dev/null && ok "the hook outlives the killed integrate (the fixture)" || bad "the hook did not outlive integrate"
out=$(l integrate "$R" a 2>&1)
expect "integrate after a killed one exits 0" 0 $?
has "the lane merges" "merged a" "$out"
has "it says what it removed" "note: removed .worktrees/run/_hook, left by a stopped integrate" "$out"
within 10 "the orphaned hook was not killed" gone "$orphan"
[ ! -e "$repo/.worktrees/run/_hook" ] && ok "the leftover scratch worktree is gone" || bad "the leftover scratch worktree is left"
rm -f "$T/slow-hook"
git -C "$repo" config core.hooksPath /dev/null
# ... and clean lists and removes a _hook that no integrate owns
git -C "$repo" worktree add -q --detach "$repo/.worktrees/run/_hook" "$base"
has "clean names a leftover _hook worktree" "remove .worktrees/run/_hook (a scratch worktree a stopped integrate left)" "$(l clean "$R")"
l clean "$R" --apply > /dev/null 2>&1
[ ! -e "$repo/.worktrees/run/_hook" ] && ok "clean --apply removes a leftover _hook" || bad "clean --apply left _hook"

# --- the group a killed integrate recorded in child.txt is killed only when it is proven to be the run's own. Every
# process here is this case's own: a shell in its own session, with a `sleep` in its group.
cat > "$T/orphan.py" <<'PY'
import importlib.util, os, subprocess, sys, time
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
root, where, case = sys.argv[2], sys.argv[3], sys.argv[4]
run = os.path.join(root, "r")
os.makedirs(run, exist_ok=True)
os.makedirs(where, exist_ok=True)
pidfile, record = os.path.join(root, case + ".pid"), os.path.join(run, "child.txt")
gone = case.startswith("gone")  # the leader ends and leaves its `sleep` in the group
leader = subprocess.Popen(["sh", "-c", 'sleep 60 & echo $! > "%s"%s' % (pidfile, "" if gone else "; wait")],
                          cwd=where, start_new_session=True)
while not (os.path.exists(pidfile) and open(pidfile).read().endswith("\n")):
    time.sleep(0.05)
member = int(open(pidfile).read())
ident = m.process_identity(leader.pid) or "0"
if gone:
    leader.wait()
    ident = "0" if case == "gone-unknown" else "12345.000000"
elif case == "reused":
    head, colon, tail = ident.rpartition(":")
    ident = "%s:%d" % (head, int(tail) - 100) if colon else "%f" % (float(ident) - 100)
with open(record, "w") as f:
    f.write("%d %s" % (leader.pid, ident))
if case.endswith("boot"):  # an mtime before this boot, as a record left by a reboot, or a clock stepped forward, has
    os.utime(record, (1000, 1000))


def alive():
    out = subprocess.run(["ps", "-o", "stat=", "-p", str(member)], stdout=subprocess.PIPE, universal_newlines=True).stdout
    return bool(out.strip()) and not out.strip().startswith("Z")


try:
    m.recover(run, root)
    for _ in range(40):
        if not alive():
            break
        time.sleep(0.05)
    print("member", "alive" if alive() else "killed", "record", "left" if os.path.exists(record) else "removed")
finally:
    try:
        os.killpg(leader.pid, 9)
    except OSError:
        pass
PY
mkdir -p "$T/orphans"
orphan() { python3 -I "$T/orphan.py" "$lanes" "$T/orphans" "$2" "$1" 2>&1; }
# orphan.py asks `ps` whether the member still lives, so these cases need a `ps` that runs; a sandbox may deny it. Such a
# sandbox withholds the boot time too, which the takeover of a lock with no identity needs (further down).
psruns=
if ps -p $$ > /dev/null 2>&1; then psruns=1; fi
if [ -n "$psruns" ]; then
  out=$(orphan gone-unproven "$T/orphans/elsewhere")
  has "a group whose leader is gone and that works elsewhere is left running" "member alive record removed" "$out"
  has "and it says which group it left" "left process group" "$out"
  has "a record with no start time proves nothing by itself" "member alive" "$(orphan gone-unknown "$T/orphans/elsewhere")"
  has "a group with a member under .worktrees/<run>/ is the run's own" "member killed" \
    "$(orphan gone-own "$T/orphans/.worktrees/r/a")"
  has "a leader with another start time is another process" "member alive" "$(orphan reused "$T/orphans/.worktrees/r/a")"
  has "a record written before this boot is dropped" "member alive record removed" \
    "$(orphan gone-boot "$T/orphans/.worktrees/r/a")"
  has "a leader with the recorded identity is killed, whatever the record's mtime says" "member killed" \
    "$(orphan same-boot "$T/orphans/elsewhere")"
  has "a leader with the recorded start time is killed with its group" "member killed" "$(orphan same "$T/orphans/elsewhere")"
else
  echo "SKIP lanes: the recorded process group cases and the lock written before this boot: \`ps\` cannot be run here (a sandbox denies it)"
fi

# --- one lanes.py at a time acts on a run: launch, resume, integrate and clean --apply take the run's lock
mkinteg locked
sleep 3600 &
owner=$!
busy="$busy $owner"
printf '%s' "$owner" > "$R/lock.1"
for sub in launch "resume a" integrate "clean --apply"; do
  # shellcheck disable=SC2086  # the subcommand and its argument are two words
  set -- $sub
  err=$(l "$1" "$R" ${2:+"$2"} 2>&1)
  expect "$sub is refused while another lanes.py holds the run" 1 $?
  has "$sub names the process that holds the run" "another lanes.py (PID $owner)" "$err"
done
l status "$R" > /dev/null 2>&1
expect "status needs no lock" 0 $?
has "the busy message names the lock file" "$R/lock.1" "$(l integrate "$R" a 2>&1)"
# A lock names its owner's identity: the same PID on another process is no owner, and a matching one holds the run
# although the file's mtime reads as before this boot (a clock stepped forward).
identity() { python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
i = m.process_identity(int(sys.argv[2]))
if sys.argv[3] == "other":
    i = i.rsplit(":", 1)[0] + ":1" if ":" in i else "1000.000000"
print(i)' "$lanes" "$1" "$2"; }
printf '%s %s' "$owner" "$(identity "$owner" own)" > "$R/lock.1"
has "a lock with its owner's identity holds the run" "another lanes.py (PID $owner)" "$(l integrate "$R" a 2>&1)"
python3 -I -c 'import os, sys; os.utime(sys.argv[1], (1000, 1000))' "$R/lock.1"
has "and holds it with an mtime before this boot" "another lanes.py (PID $owner)" "$(l integrate "$R" a 2>&1)"
printf '%s %s' "$owner" "$(identity "$owner" other)" > "$R/lock.1"
l clean "$R" --apply > /dev/null 2>&1
expect "a lock whose PID another process reused is taken over" 0 $?
if [ -n "$psruns" ]; then
  printf '%s' "$owner" > "$R/lock.1"
  python3 -I -c 'import os, sys; os.utime(sys.argv[1], (1000, 1000))' "$R/lock.1"
  l clean "$R" --apply > /dev/null 2>&1
  expect "a lock written before this boot is taken over" 0 $?
fi
taken=$(python3 -I -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
with open(m.lock_run(sys.argv[2])) as f:
    pid, started = f.read().split()
import os
print(int(int(pid) == os.getpid() and started == m.process_identity(os.getpid())))' "$lanes" "$R" 2>&1)
expect "a lock records its owner's PID and identity" 1 "$taken"
rm -f "$R"/lock.*
# The identity on both platforms, with the /proc and sysctl readers faked: a clock step changes neither.
cat > "$T/identity.py" <<'PY'
import importlib.util, os, sys, time
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
lock = os.path.join(sys.argv[2], "identity.lock")
open(lock, "w").close()
owner = os.getppid()
proc = {"stat": b"1 (a) b) " + b"0 " * 19 + b"500 0", "boot": b"boot-a\n", "uptime": b"100.0 0"}
m.read_proc = lambda path: proc.get("boot" if path.endswith("boot_id") else path.rsplit("/", 1)[1])
m.sysctl = lambda mib, size=None: None
clock = time.time


def holds(recorded, before=False):
    m.before_boot = lambda path: before
    return int(m.holds_lock(lock, owner, recorded))


first = m.process_identity(owner)
m.time.time = lambda: clock() + 3600
print("linux", first, int(m.process_identity(owner) == first), holds(first, before=True))
print("other", holds("boot-a:499"), holds("boot-b:500"))
# the earlier format on Linux, a start time taken from the clock, and a record with none
print("older", holds("1000.000000"), holds(""), holds("1000.000000", before=True), m.same_process(owner, "1000.000000"))
proc["boot"] = None
print("unknown", m.process_identity(owner), holds("boot-a:500"))
m.read_proc = lambda path: None
raw = bytearray(600)
raw[0:8] = (1700000000).to_bytes(8, sys.byteorder)
raw[40:44] = owner.to_bytes(4, sys.byteorder)
m.sysctl = lambda mib, size=None: bytes(raw)
print("darwin", m.process_identity(owner), holds("1700000000.000000", before=True), holds("1000.000000"), holds("boot-a:500"))
PY
expect "a lock's identity on Linux and macOS, under a clock step and in an older format" \
  "linux boot-a:500 1 1
other 0 0
older 1 1 0 None
unknown None 1
darwin 1700000000.000000 1 0 1" "$(python3 -I "$T/identity.py" "$lanes" "$T" 2>&1)"
# A file system without hard links, and a loser whose lock the winner removed first: a message, no traceback.
cat > "$T/lockfail.py" <<'PY'
import importlib.util, os, sys
s = importlib.util.spec_from_file_location("lanes", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
run, case = sys.argv[2], sys.argv[3]
if case == "nolink":
    def link(a, b):
        raise OSError(1, "Operation not permitted")
    m.os.link = link
else:
    def lock_owner(run, mine=None):
        if mine is None:
            return None
        os.unlink(mine)
        return 4242, os.path.join(run, "lock.1")
    m.lock_owner = lock_owner
m.lock_run(run)
PY
out=$(python3 -I "$T/lockfail.py" "$lanes" "$R" nolink 2>&1)
has "without hard links the message says so" "needs a file system with hard links" "$out"
hasnt "and there is no traceback" "Traceback" "$out"
out=$(python3 -I "$T/lockfail.py" "$lanes" "$R" race 2>&1)
has "a racing loser gets the busy message" "another lanes.py (PID 4242)" "$out"
hasnt "and no traceback" "Traceback" "$out"
rm -f "$R"/lock.*
kill "$owner"
wait "$owner" 2>/dev/null
l clean "$R" > /dev/null 2>&1
l integrate "$R" a > /dev/null 2>&1
[ -z "$(ls "$R" | grep '^lock')" ] && ok "a stale lock is taken over and no lock is left" || bad "a lock is left: $(ls "$R")"

# --- status: a log cut before its EXIT line, and a lane whose worktree is gone
mkrepo gone
l launch "$R" > /dev/null 2>&1
settle
expect "before the damage both lanes are resumable" "Resumable: a, b" \
  "$(l status "$R" | grep -o 'Resumable: .*')"
sed '$d' "$R/log-a.txt" > "$R/log-a.tmp" && mv "$R/log-a.tmp" "$R/log-a.txt"
rm -rf "$repo/.worktrees/run/b"
out=$(l status "$R")
has "a log with no EXIT line is called killed" "a: no EXIT line (killed)" "$out"
has "a lane whose worktree is gone is flagged" "b: " "$out"
has "the flag names the missing worktree" "no worktree at .worktrees/run/b" "$out"
hasnt "a lane with no worktree is not resumable" "Resumable: a, b" "$out"
expect "only the lane with a worktree stays resumable" "Resumable: a" "$(printf '%s\n' "$out" | grep -o 'Resumable: .*')"

# --- clean: every way a worktree is kept or fails to go, each with its message and exit 1
mkrepo cleanfail
git -C "$repo" worktree add -q "$repo/.worktrees/run/c" -b lanes/run/c "$base"
git -C "$repo" worktree add -q "$repo/.worktrees/run/d" -b lanes/run/d "$base"
l launch "$R" > /dev/null 2>&1
settle
printf 'gitdir: /nonexistent\n' > "$repo/.worktrees/run/a/.git"
gdb=$(git -C "$repo/.worktrees/run/b" rev-parse --absolute-git-dir)
printf 'garbage\n' > "$gdb/index"
git -C "$repo" worktree lock "$repo/.worktrees/run/c"
mkdir -p "$repo/.git/refs/heads/lanes/run"
: > "$repo/.git/refs/heads/lanes/run/d.lock"
out=$(l clean "$R")
has "clean keeps a worktree whose .git file points elsewhere" \
  "keep .worktrees/run/a: not a worktree of this repository" "$out"
has "clean keeps a worktree whose git status fails" "keep .worktrees/run/b: git status failed" "$out"
has "clean plans the locked worktree" "remove .worktrees/run/c (" "$out"
has "clean plans the worktree whose branch cannot be deleted" "remove .worktrees/run/d (" "$out"
err=$(l clean "$R" --apply 2>&1 > /dev/null)
expect "clean --apply exits 1 when a removal fails" 1 $?
has "clean says a locked worktree was kept" "kept .worktrees/run/c: git worktree remove failed" "$err"
has "clean says a branch it could not delete was kept" "kept branch lanes/run/d: git branch -D failed" "$err"
[ -d "$repo/.worktrees/run/c" ] && ok "the locked worktree is still there" || bad "the locked worktree was removed"
[ ! -e "$repo/.worktrees/run/d" ] && ok "the worktree of the undeletable branch was removed" || bad "worktree d is still there"

l bogus "$R" > /dev/null 2>&1
expect "an unknown subcommand exits 2" 2 $?
l launch "$R" --apply > /dev/null 2>&1
expect "a flag of another subcommand exits 2" 2 $?

skill="$(dirname "$lanes")/SKILL.md"
allowed=$(sed -n '2,/^---$/{/^allowed-tools:/p;}' "$skill")
expect "allowed-tools pre-approves exactly status and conflicts" \
  'allowed-tools: Bash(python3 -I "${CLAUDE_SKILL_DIR}/lanes.py" status *) Bash(python3 -I "${CLAUDE_SKILL_DIR}/lanes.py" conflicts *)' \
  "$allowed"
for sub in launch resume stop integrate clean; do hasnt "allowed-tools leaves $sub to the user" "lanes.py\" $sub" "$allowed"; done

# --- the macOS KERN_PROCARGS2 parser on crafted answers: the environment after the arguments is never an argument
out=$(python3 -I - "$(dirname "$lanes")" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import lanes
def answer(argc, body):
    return argc.to_bytes(4, sys.byteorder) + body
path, env = b"/bin/sleep" + b"\0" * 6, b"HOME=/x\0"
cases = [("normal", answer(2, path + b"sleep\0" + b"30\0" + env)),
         ("truncated", answer(2, path + b"sleep\0" + b"3")),
         ("argc-larger", answer(3, path + b"sleep\0" + b"30\0")),
         ("empty-argv0", answer(2, path + b"\0" + b"30\0" + env)),
         ("extra-padding", answer(2, path + b"\0" * 8 + b"sleep\0" + b"30\0" + env)),
         ("short-padding", answer(1, b"/bin/sleep\0" + b"sleep\0" + env)),
         ("no-argc", b"\0\0")]
for name, raw in cases:
    print("%s|%r" % (name, lanes.procargs(raw)))
PY
)
row() { printf '%s\n' "$out" | grep "^$1|"; }
expect "procargs reads the arguments" "normal|'sleep 30'" "$(row normal)"
expect "procargs refuses a truncated answer" "truncated|None" "$(row truncated)"
expect "procargs refuses an argc larger than the arguments" "argc-larger|None" "$(row argc-larger)"
expect "procargs refuses an empty argv[0], which padding would hide" "empty-argv0|None" "$(row empty-argv0)"
expect "procargs refuses padding longer than 8-byte alignment" "extra-padding|None" "$(row extra-padding)"
expect "procargs refuses padding shorter than 8-byte alignment" "short-padding|None" "$(row short-padding)"
expect "procargs refuses an answer without argc" "no-argc|None" "$(row no-argc)"
fi

exit $failed
