#!/bin/sh
# Tests for plugin/hooks/_devos.py, the helpers the hooks share, and for the hooks loading it under python3 -I.
# Run from anywhere: sh tests/hook-helpers.test.sh
here=$(cd "$(dirname "$0")" && pwd)
hooks=$here/../plugin/hooks
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
. "$here/lib.sh" || exit 1
# The fixture repository ignores the developer's global and system git config (a gpgsign, a hooksPath) (T90).
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

# check NAME GOT WANT
check() { assert_eq "$1" "$3" "$2"; }

# py CODE: runs CODE with _devos imported the way a hook imports it.
py() {
  HOOKS=$hooks python3 -I -c 'import os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.environ["HOOKS"])
import _devos
'"$1"
}

# read_input: json.loads, so escapes are undone and only top-level keys count; anything else is {}.
check "escaped quote and \\u escape are unescaped" \
  "$(printf '{"cwd":"/a\\"b/\\u00e9"}' | py 'print(_devos.field(_devos.read_input(), "cwd"))')" '/a"b/é'
check "nested key is not a top-level field" \
  "$(printf '{"x":{"source":"compact"}}' | py 'print(repr(_devos.field(_devos.read_input(), "source")))')" "''"
check "non-string value reads as empty" \
  "$(printf '{"source":3}' | py 'print(repr(_devos.field(_devos.read_input(), "source")))')" "''"
check "not JSON gives {}" "$(printf 'not json' | py 'print(_devos.read_input())')" "{}"
check "a JSON array gives {}" "$(printf '[1]' | py 'print(_devos.read_input())')" "{}"

# valid_sid: a plain token only.
check "session ids" "$(py 'print([_devos.valid_sid(s) for s in ("abc-1_2", "aaaaaaaa-1111-2222-3333-444444444444", "", "../x", "a/b", "a" * 129, None)])')" \
  "[True, True, False, False, False, False, False]"

# data_dir: private, ours, not a link, parent not a link.
check "data dir created mode 700" \
  "$(CLAUDE_PLUGIN_DATA=$tmp/data py 'd = _devos.data_dir("x"); print(d.endswith("/data/x"), oct(os.stat(d).st_mode & 0o777))')" "True 0o700"
mkdir -p "$tmp/elsewhere" && ln -s "$tmp/elsewhere" "$tmp/data/link"
check "symlinked data dir refused" "$(CLAUDE_PLUGIN_DATA=$tmp/data py 'print(_devos.data_dir("link"))')" None
ln -s "$tmp/data" "$tmp/data-link"
check "symlinked parent refused" "$(CLAUDE_PLUGIN_DATA=$tmp/data-link py 'print(_devos.data_dir("x"))')" None
: > "$tmp/notadir"
check "a file in the way gives None" "$(CLAUDE_PLUGIN_DATA=$tmp/notadir py 'print(_devos.data_dir("x"))')" None
check "without CLAUDE_PLUGIN_DATA: a per-user directory under TMPDIR" \
  "$(env -u CLAUDE_PLUGIN_DATA TMPDIR=$tmp/t HOOKS=$hooks python3 -I -c 'import os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.environ["HOOKS"])
import _devos
print(_devos.data_dir("x"))')" "$tmp/t/developer-os-$(id -u)/x"

# read_regular: bounded, regular files only, links refused on request.
printf 'abcdef' > "$tmp/f"
ln -s "$tmp/f" "$tmp/f-link"
mkfifo "$tmp/fifo"
check "reads a bounded prefix" "$(F=$tmp/f py 'print(_devos.read_regular(os.environ["F"], 3))')" abc
check "symlink followed by default" "$(F=$tmp/f-link py 'print(_devos.read_regular(os.environ["F"], 3))')" abc
check "symlink refused with links=False" \
  "$(F=$tmp/f-link py '
try:
    _devos.read_regular(os.environ["F"], 3, links=False); print("read")
except OSError:
    print("refused")')" refused
check "FIFO refused without blocking" \
  "$(F=$tmp/fifo py '
try:
    _devos.read_regular(os.environ["F"], 3); print("read")
except OSError:
    print("refused")')" refused

# vault_path: the settings.json option wins, then the CLAUDE.md line; never a relative or missing path.
mkdir -p "$tmp/config" "$tmp/vault-a" "$tmp/vault-b"
printf 'Brain vault: %s\n' "$tmp/vault-b" > "$tmp/config/CLAUDE.md"
check "CLAUDE.md line" "$(CLAUDE_CONFIG_DIR=$tmp/config py 'print(_devos.vault_path())')" "$tmp/vault-b"
printf '{"pluginConfigs":{"developer-os@x":{"options":{"brain_vault":"%s"}}}}' "$tmp/vault-a" > "$tmp/config/settings.json"
check "settings.json option wins" "$(CLAUDE_CONFIG_DIR=$tmp/config py 'print(_devos.vault_path())')" "$tmp/vault-a"
printf '{"pluginConfigs":{"developer-os@x":{"options":{"brain_vault":"rel/vault"}}}}' > "$tmp/config/settings.json"
check "relative vault refused" "$(CLAUDE_CONFIG_DIR=$tmp/config py 'print(_devos.vault_path())')" None
rm "$tmp/config/settings.json"
printf '# me\r\nBrain vault: %s  \r\nmore\r\n' "$tmp/vault-b" > "$tmp/config/CLAUDE.md"
check "CRLF CLAUDE.md line" "$(CLAUDE_CONFIG_DIR=$tmp/config py 'print(_devos.vault_path())')" "$tmp/vault-b"

# off: the environment switch or a false option in the user-level settings.json; anything else leaves the hook on.
off='print(_devos.off("DEVELOPER_OS_X", "x"))'
check "no settings.json: on" "$(CLAUDE_CONFIG_DIR=$tmp/config py "$off")" False
check "env off" "$(DEVELOPER_OS_X=off CLAUDE_CONFIG_DIR=$tmp/config py "$off")" True
for v in false '"false"' '" False "'; do
  printf '{"pluginConfigs":{"developer-os@x":{"options":{"x":%s,"brain_vault":"%s"}}}}' "$v" "$tmp/vault-a" > "$tmp/config/settings.json"
  check "option $v: off" "$(CLAUDE_CONFIG_DIR=$tmp/config py "$off")" True
done
check "a toggle does not change the vault option" "$(CLAUDE_CONFIG_DIR=$tmp/config py 'print(_devos.vault_path())')" "$tmp/vault-a"
for v in true '"true"' 0 null '"off"' '[false]'; do
  printf '{"pluginConfigs":{"developer-os@x":{"options":{"x":%s}}}}' "$v" > "$tmp/config/settings.json"
  check "option $v: on" "$(CLAUDE_CONFIG_DIR=$tmp/config py "$off")" False
done
printf '{"pluginConfigs":{"other@x":{"options":{"x":false}}}}' > "$tmp/config/settings.json"
check "another plugin's option: on" "$(CLAUDE_CONFIG_DIR=$tmp/config py "$off")" False
printf '{"pluginConfigs":{"developer-os@x":"bad"}}' > "$tmp/config/settings.json"
check "malformed entry: on" "$(CLAUDE_CONFIG_DIR=$tmp/config py "$off")" False
check "CLAUDE_PLUGIN_OPTION_X is not read" "$(CLAUDE_PLUGIN_OPTION_X=false CLAUDE_CONFIG_DIR=$tmp/config py "$off")" False
rm "$tmp/config/settings.json"

# NOTICES-CFG-01: a CLAUDE_CONFIG_DIR inside the session's repository (a project `env` block can set it) is ignored.
mkdir -p "$tmp/repo/.git" "$tmp/repo/cfg" "$tmp/repo/sub" "$tmp/home"
printf 'Brain vault: %s\n' "$tmp/vault-b" > "$tmp/repo/cfg/CLAUDE.md"
printf '{"pluginConfigs":{"developer-os@x":{"options":{"x":false}}}}' > "$tmp/repo/cfg/settings.json"
in_repo() { (cd "$tmp/repo/sub" && HOME=$tmp/home CLAUDE_CONFIG_DIR=$tmp/repo/cfg py "$1"); }
check "config dir in the session repo: vault ignored" "$(in_repo 'print(_devos.vault_path())')" None
check "config dir in the session repo: off option ignored" "$(in_repo "$off")" False
check "config dir in the session repo: named by in_session_repo" "$(in_repo 'print(_devos.in_session_repo(os.environ["CLAUDE_CONFIG_DIR"]))')" True
# GUARD-04: a macOS volume ignores case, so the repository in capitals is the same directory.
check "config dir in the session repo, spelled in capitals: named by in_session_repo" \
  "$(in_repo 'import re
print(_devos.in_session_repo(re.sub(r"[a-z]", lambda m: m.group().upper(), os.environ["CLAUDE_CONFIG_DIR"])))')" True
mkdir -p "$tmp/home/.claude" && printf 'Brain vault: %s\n' "$tmp/vault-a" > "$tmp/home/.claude/CLAUDE.md"
check "config dir in the session repo: the user-level one is read" "$(in_repo 'print(_devos.vault_path())')" "$tmp/vault-a"
check "config dir outside the session repo is read" \
  "$(cd "$tmp/repo/sub" && HOME=$tmp/home CLAUDE_CONFIG_DIR=$tmp/config py 'print(_devos.vault_path())')" "$tmp/vault-b"

# Without os.getuid (native Windows) nothing raises: no data dir, so state that needs an owner check is off.
check "no os.getuid: data_dir is None" \
  "$(CLAUDE_PLUGIN_DATA=$tmp/data py 'del os.getuid
print(_devos.data_dir("y"), _devos.data_base() == os.environ["CLAUDE_PLUGIN_DATA"])')" "None True"
check "no os.getuid and no CLAUDE_PLUGIN_DATA: a data base still forms" \
  "$(env -u CLAUDE_PLUGIN_DATA TMPDIR=$tmp/t HOOKS=$hooks python3 -I -c 'import os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.environ["HOOKS"])
import _devos
del os.getuid
print(_devos.data_base())')" "$tmp/t/developer-os-nouid"

# run_git: a missing git or one past the timeout gives (-1, b"").
mkdir -p "$tmp/bin"
printf '#!/bin/sh\nsleep 5\n' > "$tmp/bin/git" && chmod +x "$tmp/bin/git"
check "git past the timeout" "$(PATH=$tmp/bin:$PATH py 'print(_devos.run_git("status", timeout=1))')" "(-1, b'')"
check "no git on PATH" "$(PATH=$tmp/none "$(command -v python3)" -I -c 'import sys; sys.dont_write_bytecode = True; sys.path.insert(0, sys.argv[1]); import _devos; print(_devos.run_git("status"))' "$hooks")" "(-1, b'')"

# git_dirs and main_checkout: only a linked worktree leads to the main checkout.
git -C "$tmp" init -q -b main repo 2>/dev/null
git -C "$tmp/repo" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init >/dev/null 2>&1
git -C "$tmp/repo" worktree add -q -b lane "$tmp/lane" 2>/dev/null
mkdir -p "$tmp/repo/sub" "$tmp/plain"
mc='d = _devos.git_dirs(os.environ["D"]); print(d and _devos.main_checkout(d[0], d[2]) == os.path.realpath(os.environ["M"]), d and _devos.main_checkout(d[0], d[2]))'
check "linked worktree: main checkout found" "$(D=$tmp/lane M=$tmp/repo py "$mc" | cut -d' ' -f1)" True
check "main checkout subdirectory: none" "$(D=$tmp/repo/sub M=$tmp/repo py "$mc")" "False None"
check "outside git: no dirs" "$(D=$tmp/plain py 'print(_devos.git_dirs(os.environ["D"]))')" None

# TEST-13: a switch the developer exported must not reach a test, so lib.sh drops every one a hook or skill reads
# (DEVELOPER_OS_HOOK_TRACE only adds a traceback; the tests set it themselves).
for v in $(grep -rhoE --include='*.py' 'DEVELOPER_OS_[A-Z_]+' "$hooks" "$here/../plugin/skills" | sort -u |
  grep -v '^DEVELOPER_OS_HOOK_TRACE$'); do
  check "lib.sh drops $v" "$(export "$v=off"; . "$here/lib.sh"; printenv "$v" || echo unset)" unset
done

# Each hook loads the module under python3 -I (no script directory on sys.path) and fails open without it.
for h in "$hooks"/*.py; do
  n=${h##*/}
  case $n in _*|guard.py|guard_core.py|patterns.py) continue ;; esac
  check "${n%.py} imports _devos" "$(grep -c '^    import _devos$' "$h")" 1
done
mkdir -p "$tmp/lone"
cp "$hooks/state-card.py" "$tmp/lone/"
check "missing module: exit 0, no output" \
  "$(printf '{"source":"compact"}' | python3 -I "$tmp/lone/state-card.py" 2>&1; echo "exit=$?")" "exit=0"

# The guard (guard.py, guard_core.py) and patterns.py do not load _devos.py, so they may keep their own helpers.
names=$(<"$hooks/_devos.py" sed -n 's/^def \([A-Za-z0-9_]*\)(.*/\1/p' | tr '\n' '|')
names=${names%|}
check "helper names come from _devos.py" "$(has "|$names|" '|read_regular|')" yes
dups=$(grep -lE "^def ($names)\(" "$hooks"/*.py | grep -vE '/(_devos|guard|guard_core|patterns)\.py$' || true)
check "no copied helper outside _devos.py" "$dups" ""

# guard_core.vault_path() delegates to _devos.vault_path(): both read the same vault from the same config.
vb=$tmp/vb && mkdir -p "$vb/opt" "$vb/md" "$vb/cfg"
both() {
  CLAUDE_CONFIG_DIR=$vb/cfg HOOKS=$hooks python3 -I -c 'import os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.environ["HOOKS"])
import _devos, guard_core
r = lambda p: p and os.path.realpath(p)
print(r(_devos.vault_path()) == r(guard_core.vault_path()), r(guard_core.vault_path()))'
}
printf '{"pluginConfigs":{"developer-os@m":{"options":{"brain_vault":" %s "}}}}' "$vb/opt" > "$vb/cfg/settings.json"
printf 'Brain vault: %s\r\n' "$vb/md" > "$vb/cfg/CLAUDE.md"
check "vault_path copies agree: the option wins" "$(both)" "True $(cd "$vb/opt" && pwd -P)"
printf '{"pluginConfigs":{"developer-os@m":{"options":{"brain_vault":""}}}}' > "$vb/cfg/settings.json"
check "vault_path copies agree: an empty option falls back to a CRLF CLAUDE.md line" "$(both)" "True $(cd "$vb/md" && pwd -P)"
printf 'Brain vault: %s/none\n' "$vb" > "$vb/cfg/CLAUDE.md"
check "vault_path copies agree: a missing directory is None" "$(both)" "True None"
rm -f "$vb/cfg/settings.json" "$vb/cfg/CLAUDE.md"
check "vault_path copies agree: no config is None" "$(both)" "True None"
# HOOKS-10: one reader of the `Backlog:` rule: backticks, `./` and case are dropped; absolute and `..` entries refused; the defaults stay.
mkdir -p "$vb/bl"
printf 'Backlog: `Docs/Plans/Tasks.md`, ./notes/b.md , /etc/x.md, ../up.md, a/../b.md\n' > "$vb/bl/CLAUDE.md"
check "backlog_paths: normalised entries and the defaults" \
  "$(D=$vb/bl py 'print(sorted(_devos.backlog_paths(os.environ["D"])))')" \
  "['docs/plans/backlog-done.md', 'docs/plans/backlog.md', 'docs/plans/tasks.md', 'notes/b.md']"
check "backlog_paths: no file gives the defaults" "$(D=$vb/none py 'print(sorted(_devos.backlog_paths(os.environ["D"])))')" \
  "['docs/plans/backlog-done.md', 'docs/plans/backlog.md']"
mkdir -p "$vb/blf" && mkfifo "$vb/blf/AGENTS.md"
check "backlog_paths: a FIFO AGENTS.md is refused without blocking" \
  "$(D=$vb/blf py 'import signal
signal.alarm(5)
print(len(_devos.backlog_paths(os.environ["D"])))')" 2
# HOOKS-09: a FIFO planted as CLAUDE.md or settings.json blocks a plain open() until the hook timeout; both copies refuse it.
mkdir -p "$vb/fifo" && mkfifo "$vb/fifo/CLAUDE.md" "$vb/fifo/settings.json"
check "guard vault_path: a FIFO CLAUDE.md or settings.json is refused without blocking" \
  "$(CLAUDE_CONFIG_DIR=$vb/fifo HOOKS=$hooks python3 -I -c 'import os, signal, sys
signal.alarm(5)
sys.dont_write_bytecode = True
sys.path.insert(0, os.environ["HOOKS"])
import guard_core
print(guard_core.vault_path())')" None
check "guard vault_path: the hook input cwd decides whether the config dir is inside the repository" \
  "$(mkdir -p "$vb/repo/.git" "$vb/repo/cfg" "$vb/other" && printf 'Brain vault: %s\n' "$vb/md" > "$vb/repo/cfg/CLAUDE.md" &&
    CLAUDE_CONFIG_DIR=$vb/repo/cfg HOME=$vb/nohome HOOKS=$hooks C=$vb/repo python3 -I -c 'import os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.environ["HOOKS"])
import _devos
print(_devos.vault_path(os.environ["C"]), _devos.vault_path(os.environ["C"] + "/..") is not None)')" "None True"
# HOOKS-18: a hook run by plain python3 leaves no __pycache__ in the (installed) plugin directory. guard.py keeps its
# bytecode on purpose. The list comes from the files, so a hook that drops the flag stays on it.
cp -R "$hooks" "$tmp/hookcopy"
mkdir -p "$tmp/bc-home"
for h in "$tmp/hookcopy"/*.py; do
  n=${h##*/}
  case $n in _*|guard.py|guard_core.py) continue ;; esac
  rm -rf "$tmp/hookcopy/__pycache__"
  (cd "$tmp/bc-home" && printf '{}' | env -u PYTHONDONTWRITEBYTECODE -u PYTHONPYCACHEPREFIX HOME="$tmp/bc-home" \
    CLAUDE_CONFIG_DIR="$tmp/bc-home" CLAUDE_PLUGIN_DATA="$tmp/bc-home/data" python3 "$h" >/dev/null 2>&1)
  check "$n writes no bytecode into the plugin" "$?$([ -e "$tmp/hookcopy/__pycache__" ] && echo ' __pycache__')" 0
done

# PRUNE-01: prune(dir, days=8) removes regular files older than the limit; links, directories and young files stay; a
# missing or unreadable directory raises nothing. repeat-failure.py prunes its state dir with this helper too (HOOKS-16).
mkdir -p "$tmp/pr/sub" && : > "$tmp/pr/old" && : > "$tmp/pr/young" && : > "$tmp/pr/mid" && ln -s "$tmp/f" "$tmp/pr/oldlink"
touch -t 202001010000 "$tmp/pr/old"
touch -t 202001010000 "$tmp/pr/sub"
check "prune: an old file goes, a young file, a directory and a link stay" \
  "$(D=$tmp/pr py '_devos.prune(os.environ["D"]); print(sorted(os.listdir(os.environ["D"])))')" "['mid', 'oldlink', 'sub', 'young']"
check "prune: days=7 takes a file 7.5 days old, the default 8 keeps it" \
  "$(D=$tmp/pr py 'import time
for n in ("a", "b"):
    open(os.path.join(os.environ["D"], n), "w").close()
    os.utime(os.path.join(os.environ["D"], n), (time.time() - 7.5 * 86400,) * 2)
_devos.prune(os.environ["D"]); kept = os.path.exists(os.path.join(os.environ["D"], "a"))
_devos.prune(os.environ["D"], days=7); print(kept, os.path.exists(os.path.join(os.environ["D"], "a")))')" "True False"
check "prune: a missing directory and a plain file raise nothing" \
  "$(T=$tmp F=$tmp/f py '_devos.prune(os.environ["T"] + "/none"); _devos.prune(os.environ["F"]); print("ok")' 2>&1)" "ok"

# HOOKS-06: crashed() rotates errors.jsonl at ERRORS_BYTES: the full file becomes errors.jsonl.1, a fresh one holds the record.
mkdir -p "$tmp/rot" && head -c 65536 /dev/zero | tr '\0' 'x' > "$tmp/rot/errors.jsonl"
CLAUDE_PLUGIN_DATA=$tmp/rot py '
try:
    raise ValueError("x")
except ValueError:
    _devos.crashed("x")'
check "crashed: a full errors.jsonl moves to errors.jsonl.1 whole" "$(wc -c < "$tmp/rot/errors.jsonl.1" | tr -d ' ')" 65536
check "crashed: the new errors.jsonl holds one record" "$(wc -l < "$tmp/rot/errors.jsonl" | tr -d ' ') $(grep -c '"hook":"x"' "$tmp/rot/errors.jsonl")" "1 1"

# HOOKS-07: a planted errors.jsonl link is not written through (O_NOFOLLOW) and a FIFO there does not block (O_NONBLOCK).
crash='import signal
signal.alarm(5)
try:
    raise ValueError("x")
except ValueError:
    try:
        _devos.crashed("x"); print("returned")
    except OSError:
        print("returned")'
mkdir -p "$tmp/lnk" && : > "$tmp/outside" && ln -s "$tmp/outside" "$tmp/lnk/errors.jsonl"
check "crashed: a symlinked errors.jsonl is not written through" \
  "$(CLAUDE_PLUGIN_DATA=$tmp/lnk py "$crash") $(wc -c < "$tmp/outside" | tr -d ' ')" "returned 0"
mkdir -p "$tmp/fif" && mkfifo "$tmp/fif/errors.jsonl"
check "crashed: a FIFO errors.jsonl returns without blocking" "$(CLAUDE_PLUGIN_DATA=$tmp/fif py "$crash")" returned

# R-04: one copy of the safe append: crashed() and the guard's ask log both call _devos.append_line().
check "only _devos.py opens a log for append" "$(grep -l 'O_APPEND' "$hooks"/*.py | sed 's|.*/||' | tr '\n' ' ')" "_devos.py "
check "append_line: a subdirectory of mode 700, one line" \
  "$(CLAUDE_PLUGIN_DATA=$tmp/al py '_devos.append_line("guard", "x.jsonl", "a\n", 100)
p = os.environ["CLAUDE_PLUGIN_DATA"] + "/guard"
print(oct(os.stat(p).st_mode & 0o777), open(p + "/x.jsonl").read().strip())')" "0o700 a"
check "append_line: a symlinked subdirectory is not written through" \
  "$(mkdir -p "$tmp/al2" "$tmp/al2-out" && ln -s "$tmp/al2-out" "$tmp/al2/guard" &&
    CLAUDE_PLUGIN_DATA=$tmp/al2 py '_devos.append_line("guard", "x.jsonl", "a\n", 100)'; ls "$tmp/al2-out" | wc -l | tr -d ' ')" 0

# write_file: mode 0600, the whole text, a planted link replaced and never written through, no temporary left behind.
mkdir -p "$tmp/wf/out"
ln -s "$tmp/wf/out/victim" "$tmp/wf/link"
check "write_file: private file, link replaced, victim untouched, no temporary left" \
  "$(P=$tmp/wf py 'p = os.environ["P"]
_devos.write_file(p + "/link", "a\n")
_devos.write_file(p + "/plain", "b\n")
print(open(p + "/link").read().strip(), os.path.islink(p + "/link"), os.path.exists(p + "/out/victim"),
      oct(os.stat(p + "/plain").st_mode & 0o777), sorted(os.listdir(p)))')" \
  "a False False 0o600 ['link', 'out', 'plain']"

# emit_context: the bytes the hooks printed before they shared it.
check "emit_context: one hook's output" \
  "$(py '_devos.emit_context("Stop", "a\nb")')" '{"hookSpecificOutput": {"hookEventName": "Stop", "additionalContext": "a\nb"}}'
check "emit_context: systemMessage first" \
  "$(py '_devos.emit_context("SessionStart", "c", system_message="m")')" \
  '{"systemMessage": "m", "hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": "c"}}'

# skill_started: an assistant Skill call (plugin prefix or not) or a typed command; never a tool result, never another skill.
check "skill_started" "$(py 'sk = lambda c, t="assistant": {"type": t, "message": {"content": c}}
call = lambda n: [{"type": "tool_use", "name": "Skill", "input": {"skill": n}}]
print([_devos.skill_started(e, "brain-search") for e in (
  sk(call("brain-search")), sk(call("developer-os:brain-search")), sk(call("my-brain-search")), sk(call("x")),
  sk("<command-name>/developer-os:brain-search</command-name>", "user"),
  sk([{"type": "text", "text": "<command-name>/brain-search</command-name>"}], "user"),
  sk([{"type": "tool_result", "content": "<command-name>/brain-search</command-name>"}], "user"),
  sk("<command-name>/brain-searches</command-name>", "user"), None, [], {"type": "user"})])')" \
  "[True, True, False, False, True, True, False, False, False, False, False]"
# A typed command's text starts with one of its two tags; a compaction summary, a meta line or prose only quotes one.
check "skill_started: a quoted command tag is no typed command" "$(py 'tag = "<command-name>/brain-search</command-name>"
u = lambda c, **k: dict({"type": "user", "message": {"content": c}}, **k)
print([_devos.skill_started(e, "brain-search") for e in (
  u(tag, isCompactSummary=True), u("It ran " + tag + " before.", isCompactSummary=True), u(tag, isMeta=True),
  u("what does " + tag + " mean?"), u([{"type": "text", "text": "see " + tag}]),
  u("  \n" + tag + "\n<command-message>brain-search</command-message>"),
  u("<command-message>brain-search</command-message>\n" + tag))])')" \
  "[False, False, False, False, False, True, True]"

[ "$failed" -eq 0 ] && echo PASS || { echo "FAIL"; exit 1; }
