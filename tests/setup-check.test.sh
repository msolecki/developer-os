#!/bin/sh
# Tests plugin/skills/setup-check/check.py with a fake PATH (stub tools) and a fake config directory.
# Run from the repository root: sh tests/setup-check.test.sh
script="$(pwd)/plugin/skills/setup-check/check.py"
py=$(command -v python3) || exit 1
tmp=$(mktemp -d) || exit 1
trap 'chmod -R u+rwx "$tmp" 2>/dev/null; rm -rf "$tmp"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
bin=$tmp/bin
cfg=$tmp/config

# stub NAME BODY: an executable sh script on the fake PATH; only shell builtins, the PATH holds nothing else.
stub() { printf '#!/bin/sh\n%s\n' "$2" > "$bin/$1"; chmod +x "$bin/$1"; }
tools() {
  rm -rf "$bin"; mkdir -p "$bin"
  stub python3 'echo "Python 3.11.4"'
  stub rg 'echo "ripgrep 14.1.0"'
  stub jq 'echo "jq-1.7.1"'
  stub gh 'if [ "$1" = auth ]; then echo "Logged in to github.com"; exit 0; fi; echo "gh version 2.60.0 (2030-01-01)"'
  stub git 'echo "git version 2.39.5 (Apple Git-154)"'
  stub claude 'echo "2.1.353 (Claude Code)"'
}
# run [ENV=VALUE...]: sets $out and $code; own plugin data dir, never the /tmp one holding the developer's crash log.
run() {
  out=$(env -i PATH="$bin" HOME="$tmp/home" CLAUDE_CONFIG_DIR="$cfg" CLAUDE_PLUGIN_DATA="$tmp/data" "$@" "$py" -I "$script" 2>/dev/null)
  code=$?
}
# check NAME GOT WANT
check() { assert_eq "setup-check: $1" "$3" "$2"; }
# line NAME: the output line of one check.
line() { printf '%s\n' "$out" | grep -e "^[a-z]* $1: "; }
status() { line "$1" | cut -d' ' -f1; }
count() { printf '%s\n' "$out" | grep -c -e "^$1 "; }

mkdir -p "$cfg" "$tmp/home" "$tmp/vault" "$tmp/other-vault" "$tmp/project/.claude"
printf 'Brain vault: %s\n' "$tmp/vault" > "$cfg/CLAUDE.md"
printf '{"autoMemoryEnabled": false}\n' > "$cfg/settings.json"
tools

run
check "exits 0" "$code" 0
check "ten checks, one line each" "$(printf '%s\n' "$out" | grep -c .)" 10
check "every check ok on a complete machine" "$(count ok)" 10
check "no crash log: hook errors ok" "$(status 'hook errors')" ok
# A hook crash logged today (T18, _devos.crashed()) is a warn line with the hook, class and place.
mkdir -p "$tmp/data"
printf '{"ts":"%s","hook":"notices","error":"ValueError","at":"notices.py:12"}\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$tmp/data/errors.jsonl"
run
check "a crash this week warns with hook, class and place" "$(line 'hook errors')" "warn hook errors: notices ValueError at notices.py:12 x1"
# A --data that still reads as a literal ${...} names no directory.
out=$(env -i PATH="$bin" HOME="$tmp/home" CLAUDE_CONFIG_DIR="$cfg" CLAUDE_PLUGIN_DATA="$tmp/data" "$py" -I "$script" --data '${CLAUDE_PLUGIN_DATA}' 2>/dev/null)
check "a literal --data falls back to CLAUDE_PLUGIN_DATA" "$(line 'hook errors')" "warn hook errors: notices ValueError at notices.py:12 x1"
out=$(env -i PATH="$bin" HOME="$tmp/home" CLAUDE_CONFIG_DIR="$cfg" "$py" -I "$script" --data '${CLAUDE_PLUGIN_DATA}' 2>/dev/null)
check "a literal --data without CLAUDE_PLUGIN_DATA is unknown, not ok" "$(line 'hook errors' | cut -d' ' -f1,4)" "warn unknown:"
rm -rf "$tmp/data"
# hook_errors window, rotation, aggregation and owner guard. ts DAYS: an absolute UTC instant DAYS from now.
ts() { "$py" -c 'import sys, time; print(time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + float(sys.argv[1]) * 86400)))' "$1"; }
entry() { printf '{"ts":"%s","hook":"%s","error":"E","at":"f.py:%s"}\n' "$(ts "$1")" "$2" "$3"; }
mkdir -p "$tmp/data"
{ entry -8 old 1; entry 1 future 2; } > "$tmp/data/errors.jsonl"
run
check "entries older than 7 days or in the future are ignored" "$(line 'hook errors')" "ok hook errors: no crash logged in the last 7 days"
{ entry -6 dup 3; printf 'not json\n'; entry -8 old 1; } > "$tmp/data/errors.jsonl.1"
{ entry -1 dup 3; entry -9 old 1; } > "$tmp/data/errors.jsonl"
run
check "equal crashes in errors.jsonl.1 and errors.jsonl are summed, a malformed line is skipped" "$(line 'hook errors')" "warn hook errors: dup E at f.py:3 x2"
rm "$tmp/data/errors.jsonl.1"
{ entry -1 h1 1; entry -1 h1 1; entry -1 h1 1; entry -1 h2 1; entry -1 h2 1; entry -1 h3 1; entry -1 h4 1; entry -1 h5 1; entry -1 h6 1; } > "$tmp/data/errors.jsonl"
run
check "only the five most frequent hooks are shown, most frequent first" "$(line 'hook errors')" "warn hook errors: h1 E at f.py:1 x3; h2 E at f.py:1 x2; h3 E at f.py:1 x1; h4 E at f.py:1 x1; h5 E at f.py:1 x1"
mv "$tmp/data" "$tmp/realdata"
ln -s "$tmp/realdata" "$tmp/data"
run
check "a symlinked data directory reads as no crash log" "$(line 'hook errors')" "ok hook errors: no crash log"
rm "$tmp/data"
rm -rf "$tmp/realdata"
run
check "python3 line names the version" "$(line python3)" "ok python3: 3.11.4"
check "git with a vendor suffix is ok" "$(line git)" "ok git: 2.39.5"
check "vault from the user-level CLAUDE.md" "$(line vault)" "ok vault: $tmp/vault (Brain vault: line in CLAUDE.md)"
check "gh auth ok" "$(status 'gh auth')" ok
check "claude version" "$(line claude)" "ok claude: 2.1.353"

rm "$bin/rg"
run
check "missing rg exits 0" "$code" 0
check "missing rg is one missing line" "$(count missing)" 1
check "and it names rg" "$(status rg)" missing
check "the rest stays ok" "$(count ok)" 9
tools

stub git 'echo "git version 2.9.0"'
run
check "git 2.9.0 is older than 2.38" "$(status git)" warn
stub git 'echo "git version 2.38.0"'
run
check "git 2.38.0 is ok" "$(status git)" ok
stub python3 'echo "Python 3.7.9"'
run
check "python3 3.7 is too old" "$(status python3)" warn
stub gh 'if [ "$1" = auth ]; then exit 0; fi; echo "gh version 2.49.2 (2024-05-13)"'
run
check "gh 2.49 is older than 2.50 (pr checks --json)" "$(line gh)" "warn gh: 2.49.2, older than 2.50; merge-when-green reads \`gh pr checks --json\`"
stub gh 'if [ "$1" = auth ]; then echo "You are not logged into any GitHub hosts" >&2; exit 1; fi; echo "gh version 2.45.0 (2024-03-04)"'
run
check "an old logged-out gh still gets its login line" "$(line 'gh auth')" "warn gh auth: You are not logged into any GitHub hosts"
stub gh 'if [ "$1" = auth ]; then exit 0; fi; echo "gh version 2.50.0 (2024-06-03)"'
run
check "gh 2.50.0 is ok" "$(status gh)" ok
stub claude 'echo "2.1.352 (Claude Code)"'
run
check "claude 2.1.352 is older than the release CI tests" "$(line claude)" "warn claude: 2.1.352, older than 2.1.353; CI tests developer-os on that release"
rm "$bin/python3"
run
check "no python3 on PATH is missing" "$(status python3)" missing
tools

stub gh 'if [ "$1" = auth ]; then echo "You are not logged into any GitHub hosts" >&2; exit 1; fi; echo "gh version 2.60.0 (2030-01-01)"'
run
check "gh without a login warns" "$(status 'gh auth')" warn
check "a real logged-out gh reports gh's own line, not the timeout message" "$(line 'gh auth' | grep -c 'no answer within')" 0
check "gh itself is still ok" "$(status gh)" ok
rm "$bin/gh"
run
check "missing gh" "$(status gh)" missing
check "missing gh has no auth line" "$(line 'gh auth')" ""
rm "$bin/claude" "$bin/jq"
run
check "missing claude" "$(status claude)" missing
check "missing jq" "$(status jq)" missing
check "three missing lines" "$(count missing)" 3
stub jq 'exit 3'
run
check "a tool that fails to run is missing" "$(status jq)" missing
tools

# D5: only the user level names the vault; project files and the option's environment variable are ignored.
rm "$cfg/CLAUDE.md"
printf 'Brain vault: %s\n' "$tmp/other-vault" > "$tmp/project/CLAUDE.md"
printf '{"pluginConfigs":{"developer-os@developer-os":{"options":{"brain_vault":"%s"}}},"autoMemoryEnabled":false}\n' "$tmp/other-vault" > "$tmp/project/.claude/settings.json"
cd "$tmp/project" && run CLAUDE_PLUGIN_OPTION_BRAIN_VAULT="$tmp/other-vault" && cd - >/dev/null
check "a vault only in project files is not configured" "$(line vault)" "warn vault: not configured"
check "the project vault path is never printed" "$(printf '%s\n' "$out" | grep -c other-vault)" 0

printf 'Brain vault: %s\n' "$tmp/vault" > "$cfg/CLAUDE.md"
printf '{"pluginConfigs":{"developer-os@developer-os":{"options":{"brain_vault":"%s"}}},"autoMemoryEnabled":false}\n' "$tmp/other-vault" > "$cfg/settings.json"
run
check "the settings.json option wins over the line" "$(line vault)" "ok vault: $tmp/other-vault (brain_vault option in settings.json)"
printf '{"pluginConfigs":{"developer-os@developer-os":{"options":{"brain_vault":""}}},"autoMemoryEnabled":false}\n' > "$cfg/settings.json"
run
check "an empty option falls back to the line" "$(line vault)" "ok vault: $tmp/vault (Brain vault: line in CLAUDE.md)"
printf '{"pluginConfigs":{"developer-os@old":{"options":{}},"developer-os@new":{"options":{"brain_vault":"%s"}}},"autoMemoryEnabled":false}\n' "$tmp/other-vault" > "$cfg/settings.json"
run
check "an entry without the option does not hide a later one, as in the hooks" "$(line vault)" "ok vault: $tmp/other-vault (brain_vault option in settings.json)"
printf '{"pluginConfigs":{"developer-os@developer-os":{"options":["brain_vault"]}},"autoMemoryEnabled":false}\n' > "$cfg/settings.json"
run
check "options that are no object count as unset" "$(line vault)" "ok vault: $tmp/vault (Brain vault: line in CLAUDE.md)"
printf '{"autoMemoryEnabled":false}\n' > "$cfg/settings.json"

printf 'Brain vault: %s\n' "$tmp/gone" > "$cfg/CLAUDE.md"
run
check "a vault path that is no directory is missing" "$(line vault)" "missing vault: $tmp/gone is not a readable directory (Brain vault: line in CLAUDE.md)"
printf 'Brain vault: relative/vault\n' > "$cfg/CLAUDE.md"
run
check "a relative vault path is missing" "$(status vault)" missing
if [ "$(id -u)" -ne 0 ]; then
  mkdir -p "$tmp/locked" && chmod 000 "$tmp/locked"
  printf 'Brain vault: %s\n' "$tmp/locked" > "$cfg/CLAUDE.md"
  run
  check "an unreadable vault is missing" "$(status vault)" missing
fi
printf 'Brain vault: %s\r\n' "$tmp/vault" > "$cfg/CLAUDE.md"
run
check "a CRLF CLAUDE.md line resolves the vault" "$(line vault)" "ok vault: $tmp/vault (Brain vault: line in CLAUDE.md)"
printf 'Brain vault: %s\n' "$tmp/vault" > "$cfg/CLAUDE.md"

# The vault is optional (roadmap rank 4): without one, auto memory is no second store to warn about.
rm "$cfg/CLAUDE.md"
printf '{"autoMemoryEnabled": true}\n' > "$cfg/settings.json"
run
check "no vault: auto memory on is not a warning" "$(line autoMemoryEnabled)" "ok autoMemoryEnabled: not checked, no vault configured"
check "no vault: the only warn line is the vault" "$(count warn)" 1
rm "$cfg/settings.json"
run
check "no vault and no settings.json: not a warning" "$(status autoMemoryEnabled)" ok
printf 'Brain vault: %s\n' "$tmp/gone" > "$cfg/CLAUDE.md"
printf '{"autoMemoryEnabled": true}\n' > "$cfg/settings.json"
run
check "a configured but missing vault holds no promoted note: the advice waits" "$(status autoMemoryEnabled)" ok
printf 'Brain vault: %s\n' "$tmp/vault" > "$cfg/CLAUDE.md"

# Native Windows has no os.getuid.
out=$(env -i PATH="$bin" HOME="$tmp/home" CLAUDE_CONFIG_DIR="$cfg" CLAUDE_PLUGIN_DATA="$tmp/nouid-data" "$py" -I -c 'import os, runpy, sys
del os.getuid
runpy.run_path(sys.argv[1], run_name="__main__")' "$script" 2>/dev/null)
check "no os.getuid: no early stop" "$(printf '%s\n' "$out" | grep -c 'stopped early')" 0
check "no os.getuid: the hook errors line prints" "$(line 'hook errors')" "ok hook errors: no crash log"

# D24 amended 2026-12-09: advise turning auto memory off only once a promoted note (active, outside _inbox/) exists.
printf '{"autoMemoryEnabled": true}\n' > "$cfg/settings.json"
run
check "an empty vault: auto memory on is not advised yet" "$(line autoMemoryEnabled | cut -d' ' -f1-2)" "ok autoMemoryEnabled:"
check "the held-back line says why" "$(line autoMemoryEnabled | grep -c 'no promoted note')" 1
mkdir -p "$tmp/vault/_inbox" "$tmp/vault/DEV" "$tmp/vault/PROJECTS" "$tmp/vault/_archive" "$tmp/vault/templates"
printf -- '---\nstatus: active\n---\n' > "$tmp/vault/_inbox/approved.md"
printf -- '---\nstatus: inbox\n---\n' > "$tmp/vault/DEV/waiting.md"
printf -- '---\nstatus: archived\n---\n' > "$tmp/vault/_archive/old.md"
printf -- '---\nstatus: active\n---\n' > "$tmp/vault/templates/note.md"
printf -- '---\nstatus: active\n---\n' > "$tmp/vault/PROJECTS/example-shop.md"
printf 'status: active\n' > "$tmp/vault/DEV/no-frontmatter.md"
run
check "an approved capture in _inbox/, an inbox note, an archived one, a template and a shipped sample do not count" "$(status autoMemoryEnabled)" ok
# The brain skills search `status:` with `rg -i` and optional quotes; a note they find active counts here too.
printf -- "---\nstatus: 'Active'\n---\n" > "$tmp/vault/DEV/capitalized.md"
run
check "a quoted, capitalized active status is a promoted note" "$(status autoMemoryEnabled)" warn
rm "$tmp/vault/DEV/capitalized.md"
printf -- '---\ntitle: "x"\nstatus: "active"\n---\n' > "$tmp/vault/DEV/promoted.md"
run
check "a promoted note makes auto memory on a warning" "$(status autoMemoryEnabled)" warn
check "the vault line is not touched by the scan" "$(line vault | cut -d' ' -f1)" ok
printf '{"autoMemoryEnabled": false}\n' > "$cfg/settings.json"
run
check "auto memory already off stays ok with a promoted note" "$(line autoMemoryEnabled)" "ok autoMemoryEnabled: false"
printf '{"autoMemoryEnabled": true}\n' > "$cfg/settings.json"
run
check "auto memory on warns" "$(status autoMemoryEnabled)" warn
# Attachments do not use up the scan limit: only notes count toward it.
mkdir "$tmp/vault/ATT"
i=0; while [ "$i" -lt 3100 ]; do : > "$tmp/vault/ATT/a$i.png"; i=$((i + 1)); done
run
check "3100 attachments before the promoted note do not hide it" "$(status autoMemoryEnabled)" warn
rm -rf "$tmp/vault/ATT"
printf '{}\n' > "$cfg/settings.json"
printf '{"autoMemoryEnabled": false}\n' > "$tmp/project/.claude/settings.json"
cd "$tmp/project" && run && cd - >/dev/null
check "auto memory unset warns, project settings ignored" "$(status autoMemoryEnabled)" warn
printf 'not json' > "$cfg/settings.json"
run
check "invalid settings.json warns" "$(status autoMemoryEnabled)" warn
check "invalid settings.json still exits 0" "$code" 0
rm "$cfg/settings.json"
run
check "no settings.json warns" "$(status autoMemoryEnabled)" warn
run CLAUDE_CODE_DISABLE_AUTO_MEMORY=1
check "the environment switch turns auto memory off without settings.json" "$(line autoMemoryEnabled)" "ok autoMemoryEnabled: off (CLAUDE_CODE_DISABLE_AUTO_MEMORY=1)"
printf '{"autoMemoryEnabled": true}\n' > "$cfg/settings.json"
run CLAUDE_CODE_DISABLE_AUTO_MEMORY=1
check "the environment switch wins over autoMemoryEnabled: true" "$(status autoMemoryEnabled)" ok
run CLAUDE_CODE_DISABLE_AUTO_MEMORY=0
check "the switch set to 0 does not turn it off" "$(status autoMemoryEnabled)" warn

# A hanging `gh auth status` meets the 10 s timeout; the stub spins because the fake PATH holds no sleep.
stub gh 'if [ "$1" = auth ]; then while :; do :; done; fi; echo "gh version 2.60.0 (2030-01-01)"'
run
check "a hanging gh auth status exits 0" "$code" 0
check "a hanging gh auth status warns that it gave no answer" "$(line 'gh auth')" "warn gh auth: no answer within 10 s"
check "the checks after it still print" "$(status claude)" ok
tools

# A hanging `--version` is a timeout, not a missing tool.
stub claude 'while :; do :; done'
run
check "a hanging claude --version warns" "$(line claude)" "warn claude: timed out after 5s"
tools

mkdir -p "$tmp/home/.claude"
printf 'Brain vault: %s\n' "$tmp/other-vault" > "$tmp/home/.claude/CLAUDE.md"
out=$(env -i PATH="$bin" HOME="$tmp/home" "$py" -I "$script" 2>/dev/null)
check "the default config directory is ~/.claude" "$(line vault)" "ok vault: $tmp/other-vault (Brain vault: line in CLAUDE.md)"

check "no platform line on this platform" "$(line platform)" ""
out=$(env -i PATH="$bin" HOME="$tmp/home" CLAUDE_CONFIG_DIR="$cfg" "$py" -I -c 'import runpy, sys
sys.platform = "win32"
runpy.run_path(sys.argv[1], run_name="__main__")' "$script" 2>/dev/null)
check "win32 warns that native Windows is unsupported" "$(status platform)" warn
check "and points to WSL" "$(line platform | grep -c WSL)" 1

printf '{"autoMemoryEnabled": true}\n' > "$cfg/settings.json"
before=$(ls -A "$cfg"; cat "$cfg/settings.json" "$cfg/CLAUDE.md")
vbefore=$(find "$tmp/vault" -type f | sort | xargs cat | cksum)
run
check "the config directory is unchanged" "$(ls -A "$cfg"; cat "$cfg/settings.json" "$cfg/CLAUDE.md")" "$before"
check "the vault is unchanged" "$(find "$tmp/vault" -type f | sort | xargs cat | cksum)" "$vbefore"

# A CLAUDE_CONFIG_DIR inside the repository is ignored, as _devos._config_dir ignores it: both name the ~/.claude vault.
mkdir -p "$tmp/repo/.git" "$tmp/repo/cfg" "$tmp/repo/sub"
printf 'Brain vault: %s\n' "$tmp/vault" > "$tmp/repo/cfg/CLAUDE.md"
out=$(cd "$tmp/repo/sub" && env -i PATH="$bin" HOME="$tmp/home" CLAUDE_CONFIG_DIR="$tmp/repo/cfg" CLAUDE_PLUGIN_DATA="$tmp/data" "$py" -I "$script" 2>/dev/null)
check "a CLAUDE_CONFIG_DIR inside the repository is ignored and says so" "$(line vault)" "ok vault: $tmp/other-vault (Brain vault: line in CLAUDE.md); CLAUDE_CONFIG_DIR inside the repository is ignored, as the hooks do"
out=$(cd "$tmp/repo/sub" && env -i PATH="$bin" HOME="$tmp/home" CLAUDE_CONFIG_DIR="$cfg" CLAUDE_PLUGIN_DATA="$tmp/data" "$py" -I "$script" 2>/dev/null)
check "a CLAUDE_CONFIG_DIR outside the repository is used" "$(line vault)" "ok vault: $tmp/vault (Brain vault: line in CLAUDE.md)"

[ "$failed" -eq 0 ] && echo "setup-check: all passed"
exit "$failed"
