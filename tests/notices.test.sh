#!/bin/sh
# Tests for plugin/hooks/notices.py with a fake plugin root, config directory and vault.
# Run from anywhere: sh tests/notices.test.sh
hook="$(cd "$(dirname "$0")/.." && pwd)/plugin/hooks/notices.py"
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1

ago() { date -v-"$1"d +%F 2>/dev/null || date -d "$1 days ago" +%F; }
version() { mkdir -p "$tmp/root/.claude-plugin"; printf '{"name":"developer-os","version":"%s"}\n' "$1" > "$tmp/root/.claude-plugin/plugin.json"; }
note() { printf -- '---\ntype: knowledge\nstatus: inbox\ncreated: %s\n---\n' "$2" > "$tmp/vault/_inbox/$1.md"; }

# check NAME GOT WANT
check() { assert_eq "$1" "$3" "$2"; }

# quiet LABEL: fails on any stderr, such as a crash traceback (T18); a case that crashes on purpose sets crash=1 first.
quiet() {
  if [ "${crash:-0}" = 1 ] || [ ! -s "$tmp/stderr" ]; then return; fi
  echo "FAIL stderr after: $1" >&2; sed 's/^/  /' "$tmp/stderr" >&2; failed=1
}

# run [SOURCE] [ENV=VALUE...]: runs the hook with a fresh environment, sets $code and $out.
run() {
  src=${1:-startup}
  [ $# -gt 0 ] && shift
  out=$(printf '{"session_id":"s","hook_event_name":"SessionStart","source":"%s"}' "$src" | env -i PATH="$PATH" \
    HOME="$tmp/home" CLAUDE_PLUGIN_ROOT="$tmp/root" CLAUDE_PLUGIN_DATA="$tmp/data" CLAUDE_CONFIG_DIR="$tmp/config" \
    DEVELOPER_OS_HOOK_TRACE=1 "$@" python3 "$hook" 2>"$tmp/stderr")
  code=$?
  quiet "run $src $*"
}

has() { case $out in *"$1"*) echo yes ;; *) echo no ;; esac; }

mkdir -p "$tmp/config"
version 9.9.9

run
check "first run exits 0" "$code" 0
check "first run shows the version and changelog link" "$(has 'developer-os 9.9.9 is active. What'"'"'s new: https://msolecki.github.io/developer-os/docs/changelog.html')" yes
check "first run without a vault suggests brain-setup" "$(has brain-setup)" yes
check "first run suggests setup-check" "$(has 'ask for setup-check')" yes
check "output is a systemMessage" "$(has '"systemMessage": "')" yes
check "the agent gets the same notices as context" "$(has '"hookEventName": "SessionStart", "additionalContext": "')" yes
check "output parses as SessionStart JSON with the notices in both fields" "$(python3 -c 'import json, sys
d = json.loads(sys.argv[1]); h = d["hookSpecificOutput"]
print(h["hookEventName"], h["additionalContext"].endswith("\n" + d["systemMessage"]))' "$out")" "SessionStart True"
check "version marker written" "$(cat "$tmp/data/notices/version")" 9.9.9

run
check "same version again is silent" "$out" ""

version 9.10.0
run
check "update shows old and new version" "$(has 'developer-os updated 9.9.9 -> 9.10.0')" yes
check "update has no setup line" "$(has brain-setup)" no
check "update has no setup-check line" "$(has setup-check)" no

run resume
check "resume is silent" "$out" ""

mkdir -p "$tmp/vault/_inbox" "$tmp/vault/_reports"
mkdir -p "$tmp/project"
printf 'Brain vault: %s\n' "$tmp/vault" > "$tmp/project/CLAUDE.md"
note secret-client-name "$(ago 10)"
cd "$tmp/project" && run && cd - >/dev/null
check "vault only in a project file: no inbox notice" "$(has inbox)" no

printf '# me\n\nBrain vault: %s\n' "$tmp/vault" > "$tmp/config/CLAUDE.md"
rm -rf "$tmp/data"
note old-two "$(ago 8)"
note fresh "$(ago 2)"
note nodate-x "nope"
ln -s "$tmp/vault/_inbox/old-two.md" "$tmp/vault/_inbox/linked.md"
run
check "fresh install with a vault states upkeep is manual" "$(has 'does not run on its own')" yes
check "stale inbox notes counted, links and undated notes skipped" "$(has 'Vault: 2 inbox notes older than 7 days. Ask for brain-review.')" yes
check "no vault file name in the output" "$(has secret-client-name)" no
check "first run with no garden log does not nag" "$(has brain-garden.)" no

# CAP bounds only the model's copy, cut between whole notices; the user still sees every notice.
rm -rf "$tmp/data"
out=$(printf '{"session_id":"s","hook_event_name":"SessionStart","source":"startup"}' | env -i PATH="$PATH" \
  HOME="$tmp/home" CLAUDE_PLUGIN_ROOT="$tmp/root" CLAUDE_PLUGIN_DATA="$tmp/data" CLAUDE_CONFIG_DIR="$tmp/config" \
  python3 -c 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("notices", sys.argv[1]); m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m); m.CAP = 300; m.main()' "$hook" 2>"$tmp/stderr")
quiet "capped run"
check "a capped context keeps whole notices within CAP, the message keeps all" "$(python3 -c 'import json, sys
d = json.loads(sys.argv[1]); ctx = d["hookSpecificOutput"]["additionalContext"]; msg = d["systemMessage"].split("\n")
kept = ctx.split("\n")[1:]
print(len(ctx) <= 300, len(msg) > len(kept) >= 1, all(k in msg for k in kept))' "$out")" "True True True"
check "garden clock started" "$(cat "$tmp/data/notices/garden")" "$(date +%F)"

run
check "inbox notice waits a week" "$out" ""

ago 8 > "$tmp/data/notices/inbox"
run
check "inbox notice returns after a week" "$(has '2 inbox notes')" yes

ago 31 > "$tmp/data/notices/garden"
printf '%s notes 10, orphans 1 (10%%), inbox 0\n' "$(ago 40)" > "$tmp/vault/_reports/garden-log.md"
run
check "overdue garden named with its last run" "$(has "no brain-garden run in 30 days (last run $(ago 40))")" yes
run
check "garden notice waits a month" "$out" ""

printf '%s notes 10, orphans 1 (10%%), inbox 0\n' "$(ago 3)" >> "$tmp/vault/_reports/garden-log.md"
ago 40 > "$tmp/data/notices/garden"
run
check "recent garden log line: no notice" "$(has brain-garden)" no

printf 'not a dated line\n' >> "$tmp/vault/_reports/garden-log.md"
ago 31 > "$tmp/data/notices/garden"
run
check "undated last garden log line counts as no run" "$(has 'no brain-garden run in 30 days. Ask for brain-garden.')" yes

mkdir -p "$tmp/vault/_inbox/x"
printf 'created: %s\n' "$(ago 20)" > "$tmp/vault/_inbox/no-frontmatter.md"
rm -f "$tmp/vault/_reports/garden-log.md"
mkfifo "$tmp/vault/_reports/garden-log.md"
rm "$tmp/data/notices/inbox"
run
check "a FIFO garden log does not block, a note without frontmatter is not counted" "$(has '2 inbox notes')" yes

rm -rf "$tmp/data"
mkdir -p "$tmp/elsewhere" "$tmp/data"
ln -s "$tmp/elsewhere" "$tmp/data/notices"
run
check "symlinked marker directory: silent" "$out" ""
check "symlinked marker directory: exit 0" "$code" 0

mkdir -p "$tmp/t"
out=$(printf '{"source":"startup"}' | env -i PATH="$PATH" HOME="$tmp/home" CLAUDE_PLUGIN_ROOT="$tmp/root" TMPDIR="$tmp/t" \
  CLAUDE_CONFIG_DIR="$tmp/config" DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" 2>"$tmp/stderr")
quiet "markers under TMPDIR"
[ -f "$tmp/t/developer-os-$(id -u)/notices/version" ] && r=yes || r=no
check "without plugin data the markers go to TMPDIR/developer-os-<uid>" "$r" yes

mkdir -p "$tmp/home/.claude" "$tmp/home/v"
printf 'Brain vault: ~/v\n' > "$tmp/home/.claude/CLAUDE.md"
rm -rf "$tmp/data"
out=$(printf '{"source":"startup"}' | env -i PATH="$PATH" HOME="$tmp/home" CLAUDE_PLUGIN_ROOT="$tmp/root" CLAUDE_PLUGIN_DATA="$tmp/data" \
  DEVELOPER_OS_HOOK_TRACE=1 python3 "$hook" 2>"$tmp/stderr")
quiet "default config dir"
check "default config dir and a ~ vault path are read" "$(has 'does not run on its own')" yes

# The option's environment variable is never trusted: a project env could set it.
mkdir -p "$tmp/vault2/_inbox"
printf -- '---\ncreated: %s\n---\n' "$(ago 9)" > "$tmp/vault2/_inbox/only.md"
printf 'Brain vault: %s\n' "$tmp/vault" > "$tmp/config/CLAUDE.md"
opt() { printf '{"pluginConfigs":{"developer-os@developer-os":{"options":{"brain_vault":"%s"}}}}\n' "$1" > "$tmp/config/settings.json"; }
opt "$tmp/vault2"
rm -rf "$tmp/data"
run
check "brain_vault option is preferred over the line" "$(has 'Vault: 1 inbox note older')" yes
opt ""
rm -rf "$tmp/data"
run
check "empty brain_vault option falls back to the line" "$(has 'Vault: 2 inbox notes older')" yes
rm -f "$tmp/config/settings.json"
rm -rf "$tmp/data"
run startup CLAUDE_PLUGIN_OPTION_BRAIN_VAULT="$tmp/vault2"
check "the option's environment variable is not trusted" "$(has 'Vault: 2 inbox notes older')" yes
rm -f "$tmp/config/CLAUDE.md"
opt "$tmp/vault2"
rm -rf "$tmp/data"
run
check "brain_vault option alone is enough" "$(has 'Vault: 1 inbox note older')" yes
opt vault2
rm -rf "$tmp/data"
run
check "relative brain_vault option counts as no vault" "$(has brain-setup)" yes
printf 'not json' > "$tmp/config/settings.json"
rm -rf "$tmp/data"
run
check "a broken settings.json counts as no option and exits 0" "$code $(has brain-setup)" "0 yes"
rm -f "$tmp/config/settings.json"

for v in "vault" "$tmp/missing"; do
  printf 'Brain vault: %s\n' "$v" > "$tmp/config/CLAUDE.md"
  rm -rf "$tmp/data"
  run
  check "vault path '$v' (relative or missing) counts as no vault" "$(has brain-setup)" yes
done

# Notes expiring within 7 days (on `expires:`, or 30 days after `created`) are counted next to the stale ones.
ahead() { date -v+"$1"d +%F 2>/dev/null || date -d "$1 days" +%F; }
mkdir -p "$tmp/vault3/_inbox"
for d in 23 22 30 31; do printf -- '---\nstatus: inbox\ncreated: %s\n---\n' "$(ago "$d")" > "$tmp/vault3/_inbox/c$d.md"; done
printf -- '---\nstatus: "Inbox"\ncreated: %s\nexpires: "%s"\n---\n' "$(ago 2)" "$(ahead 3)" > "$tmp/vault3/_inbox/soon.md"
printf -- '---\nstatus: inbox\ncreated: %s\nexpires: %s\n---\n' "$(ago 2)" "$(ago 1)" > "$tmp/vault3/_inbox/gone.md"
opt "$tmp/vault3"
rm -rf "$tmp/data"
run
check "expiring notes counted with both boundaries" "$(has 'Vault: 4 inbox notes older than 7 days, 3 expiring within 7 days. Ask for brain-review.')" yes
rm "$tmp/vault3/_inbox/c"*.md "$tmp/vault3/_inbox/gone.md"
rm -rf "$tmp/data"
run
check "expiring notes alone still give a notice" "$(has 'Vault: 1 inbox note expiring within 7 days. Ask for brain-review.')" yes
# An approved note (status: active) has no expiry (D4): never counted as expiring, still counted as old.
printf -- '---\nstatus: active\ncreated: %s\n---\n' "$(ago 25)" > "$tmp/vault3/_inbox/approved.md"
rm -rf "$tmp/data"
run
check "an active note without expires counts as old, not as expiring" "$(has 'Vault: 1 inbox note older than 7 days, 1 expiring within 7 days. Ask')" yes
rm "$tmp/vault3/_inbox/approved.md"
# Only `status: inbox` expires, as brain-search and brain-garden read it: another status, or none, counts by age only.
for s in superseded rejected archived ''; do
  printf -- '---\nstatus: %s\ncreated: %s\n---\n' "$s" "$(ago 25)" > "$tmp/vault3/_inbox/other-$s.md"
done
rm -rf "$tmp/data"
run
check "only an inbox-status note is counted as expiring" "$(has 'Vault: 4 inbox notes older than 7 days, 1 expiring within 7 days. Ask')" yes
rm "$tmp/vault3/_inbox/other-"*.md
# A long `sources:` list still closes within the head that expired.py reads.
{ printf -- '---\nstatus: inbox\ncreated: %s\nsources:\n' "$(ago 25)"
  i=0; while [ "$i" -lt 200 ]; do printf '  - "[[a-source-note-with-a-long-name-%s]]"\n' "$i"; i=$((i + 1)); done
  printf -- '---\n'; } > "$tmp/vault3/_inbox/long.md"
rm -rf "$tmp/data"
run
check "a note with over 4 KB of frontmatter is counted" "$(has 'Vault: 1 inbox note older than 7 days, 2 expiring within 7 days. Ask')" yes
rm "$tmp/vault3/_inbox/long.md"
# HOOKS-35: a note whose content is still in the cloud (SF_DATALESS on macOS) is not opened, which would download it, and
# the scan has a deadline. scan CODE: runs CODE with notices.py loaded as m and the vault's _inbox/ holding two old notes.
rm -f "$tmp/vault3/_inbox/"*.md
for f in local cloud; do printf -- '---\nstatus: inbox\ncreated: %s\n---\n' "$(ago 10)" > "$tmp/vault3/_inbox/$f.md"; done
scan() {
  HOOK=$hook VAULT=$tmp/vault3 python3 -I -c 'import datetime, importlib.util, os, sys
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("notices", os.environ["HOOK"])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
vault, today = os.environ["VAULT"], datetime.date.today()
'"$1" 2>&1
}
check "a dataless cloud placeholder is not opened and not counted" "$(scan 'opened, read, real = [], m._devos.read_regular, os.lstat
def read_regular(path, *a, **k):
    opened.append(os.path.basename(path))
    return read(path, *a, **k)
class Dataless:
    st_flags, st_mode = 0x40000000, 0o100644
m._devos.read_regular = read_regular
os.lstat = lambda p, *a, **k: Dataless() if str(p).endswith("cloud.md") else real(p, *a, **k)
print(m.stale_inbox(vault, today), opened)')" "(1, 0) ['local.md']"
check "the inbox scan stops at its deadline" "$(scan 'print(m.stale_inbox(vault, today)[0])
m.SCAN_SECONDS = -1
print(m.stale_inbox(vault, today))' | tr '\n' ' ')" "2 (0, 0) "
rm -f "$tmp/config/settings.json"

rm -rf "$tmp/data"
run startup DEVELOPER_OS_NOTICES=off
check "off switch is silent" "$out" ""
mkdir -p "$tmp/off"
printf '{"pluginConfigs":{"developer-os@x":{"options":{"notices":false}}}}' > "$tmp/off/settings.json"
run startup CLAUDE_CONFIG_DIR="$tmp/off"
check "notices option false is silent" "$out" ""
run startup CLAUDE_CODE_ENTRYPOINT=sdk-cli
check "sdk entrypoint is silent" "$out" ""

# A CRLF user-level CLAUDE.md still names the vault (T14).
printf '# me\r\nBrain vault: %s\r\n' "$tmp/vault" > "$tmp/config/CLAUDE.md"
rm -rf "$tmp/data"
run
check "a CRLF CLAUDE.md names the vault" "$(has 'does not run on its own')" yes

# S8-11: a marker is written without following a link planted at its path: the victim is never created or changed.
version 9.9.9
rm -rf "$tmp/data"; mkdir -p "$tmp/data/notices" "$tmp/outside"
ln -s "$tmp/outside/victim" "$tmp/data/notices/version"
run
check "a link at the marker path is not written through" "$([ -e "$tmp/outside/victim" ] && echo created || echo absent)" absent
check "the link is replaced by the marker" "$([ -L "$tmp/data/notices/version" ] && echo link || cat "$tmp/data/notices/version")" 9.9.9
check "marker mode is 0600" "$(python3 -c 'import os, sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$tmp/data/notices/version")" 0o600

printf 'not json' > "$tmp/root/.claude-plugin/plugin.json"
crash=1; run; crash=0
check "broken manifest exits 0" "$code" 0
check "broken manifest is silent" "$out" ""
check "broken manifest: the trace names the crash" "$(grep -c '^json.decoder.JSONDecodeError' "$tmp/stderr")" 1
check "broken manifest: errors.jsonl has one line with the class only" "$(python3 -c 'import json, sys
lines = open(sys.argv[1]).read().splitlines()
e = json.loads(lines[0])
print(len(lines), sorted(e), e["hook"], e["error"], "not json" in lines[0])' "$tmp/data/errors.jsonl" 2>&1)" \
  "1 ['at', 'error', 'hook', 'ts'] notices JSONDecodeError False"

exit $failed
