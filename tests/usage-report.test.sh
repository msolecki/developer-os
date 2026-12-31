#!/bin/sh
# Tests scripts/usage.py and scripts/usage-report.py against synthetic transcripts.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
R=$(cd "$(dirname "$0")/.." && pwd)
U=$R/scripts/usage.py
M=$R/scripts/usage-report.py
# No case may read this machine's own history: a case that names no fixture reads these empty directories.
export HOME="$T/nohome" CLAUDE_CONFIG_DIR="$T/nohome/.claude" CLAUDE_PLUGIN_DATA="$T/nodata" TMPDIR="$T/notmp"
. "$(dirname "$0")/lib.sh" || exit 1
expect() { assert_eq "usage-report: $1" "$2" "$3"; }
today=$(date -u +%F)
mkdir -p "$T/projects/p" "$T/second/projects/s"
call='{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:brain2x"}}]},"uuid":"aaaa-1111","timestamp":"'"$today"'T10:00:00.000Z"}'
{
  printf '%s\n%s\n' "$call" "$call"
  printf '%s\n' '{"message":{"content":"<command-name>/developer-os:spec</command-name>"},"uuid":"bbbb-2222","timestamp":"2020-01-01T10:00:00.000Z"}'
  printf '%s\n' '{"message":{"content":"the pattern <command-name>/developer-os:[a-z-]+ in prose"},"uuid":"cccc-3333","timestamp":"2020-01-02T10:00:00.000Z"}'
  printf '%s\n' '{"wireToolInputs":{"skill":"developer-os:spec"},"uuid":"cccc-4444","timestamp":"2020-01-03T10:00:00.000Z"}'
} > "$T/projects/p/a.jsonl"
printf '%s\n' "$call" > "$T/projects/p/resumed.jsonl"   # a resumed transcript repeats the line

expect "counts calls and typed commands once" "$(printf 'brain2x 1 1 %s\nspec 0 1 2020-01-01' "$today")" \
  "$(CLAUDE_CONFIG_DIR=$T python3 -I "$U")"
expect "--typed counts only typed commands" "spec 0 1 2020-01-01" "$(CLAUDE_CONFIG_DIR=$T python3 -I "$U" --typed)"

printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:spec"}}]},"uuid":"9999-0000","timestamp":"2020-05-01T10:00:00.000Z"}' \
  > "$T/second/projects/s/c.jsonl"
expect "an extra config directory adds its transcripts" "$(printf 'brain2x 1 1 %s\nspec 0 2 2020-05-01' "$today")" \
  "$(CLAUDE_CONFIG_DIR=$T python3 -I "$U" "$T/second")"

# Step 5: --all counts any skill name, plugin-prefixed or not, and typed commands.
mkdir -p "$T/projects/q"
{
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"other-plugin:do-thing"}}]},"uuid":"dddd-4444","timestamp":"'"$today"'T11:00:00.000Z"}'
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"my-skill"}}]},"uuid":"eeee-5555","timestamp":"2020-02-01T10:00:00.000Z"}'
  printf '%s\n' '{"message":{"content":"<command-name>/clear</command-name>"},"uuid":"ffff-6666","timestamp":"2020-03-01T10:00:00.000Z"}'
} > "$T/projects/q/b.jsonl"
expect "--all counts every skill name once" \
  "$(printf 'clear 0 1 2020-03-01\ndeveloper-os:brain2x 1 1 %s\ndeveloper-os:spec 0 1 2020-01-01\nmy-skill 0 1 2020-02-01\nother-plugin:do-thing 1 1 %s' "$today" "$today")" \
  "$(CLAUDE_CONFIG_DIR=$T python3 -I "$U" --all)"

expect "a missing directory is not an error" "0" "$(CLAUDE_CONFIG_DIR=$T/none python3 -I "$U"; echo "$?")"
usage="usage: usage.py [--all] [--typed | --listing | --preloaded | --vault <dir>] [<extra config dir> ...]"
out=$(python3 -I "$U" --bogus 2>&1)
expect "an unknown flag is a usage error" "2 $usage" "$? $out"
out=$(python3 -I "$U" --listing --typed --preloaded 2>&1)
expect "two reports at once are a usage error" "2 $usage" "$? $out"
for flag in --asks --outcomes --source; do
  out=$(python3 -I "$U" $flag 2>&1)
  expect "$flag is a report of usage-report.py, not of usage.py" "2 $usage" "$? $out"
done
report="usage: usage-report.py (--source | --asks | --outcomes [--all] | --vault <dir>) [<extra config dir> ...]"
out=$(python3 -I "$M" 2>&1)
expect "the maintainer script needs one report" "2 $report" "$? $out"
out=$(python3 -I "$M" --asks --source 2>&1)
expect "the maintainer script takes one report" "2 $report" "$? $out"
out=$(python3 -I "$U" --vault "$T/none" 2>&1)
expect "--vault needs a directory" "2 $usage" "$? $out"

# --listing: a listing entry without its description is a dropped one; listings older than 30 days do not count.
mkdir -p "$T/lst/projects/p"
{
  printf '%s\n' '{"attachment":{"type":"skill_listing","content":"- developer-os:spec\n- developer-os:brain2x: Does x.\n- other:thing\n- some description text: on its own line"},"type":"attachment","uuid":"1111-aaaa","timestamp":"'"$today"'T09:00:00.000Z"}'
  printf '%s\n' '{"attachment":{"type":"skill_listing","content":"- developer-os:spec: Writes a spec.\n- developer-os:brain2x: Does x."},"type":"attachment","uuid":"1111-bbbb","timestamp":"'"$today"'T09:30:00.000Z"}'
  printf '%s\n' '{"attachment":{"type":"skill_listing","content":"- developer-os:brain2x"},"type":"attachment","uuid":"1111-cccc","timestamp":"2020-01-01T09:00:00.000Z"}'
} > "$T/lst/projects/p/a.jsonl"
expect "--listing counts dropped descriptions in the last 30 days" "$(printf 'brain2x 0 2\nspec 1 2')" \
  "$(CLAUDE_CONFIG_DIR=$T/lst python3 -I "$U" --listing)"
expect "--all --listing prints skill names only, never description text" \
  "$(printf 'developer-os:brain2x 0 2\ndeveloper-os:spec 1 2\nother:thing 1 1')" \
  "$(CLAUDE_CONFIG_DIR=$T/lst python3 -I "$U" --all --listing)"

# --source: a call after a hook's added context named the skill is hook-started until the user's next prompt.
mkdir -p "$T/src/projects/p"
nudge='{"attachment":{"type":"hook_additional_context","content":["developer-os: this session made 40 tool calls. Run the developer-os:session-retro skill."],"hookEvent":"Stop"},"type":"attachment","uuid":"UUID","timestamp":"2020-04-01T10:00:00.000Z"}'
retro='{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:session-retro"}}]},"uuid":"UUID","timestamp":"2020-04-01T10:01:00.000Z"}'
{
  printf '%s\n' "$nudge" | sed 's/UUID/2222-0001/'
  printf '%s\n' "$retro" | sed 's/UUID/2222-0002/'
  printf '%s\n' "$nudge" | sed 's/UUID/2222-0003/'
  printf '%s\n' '{"type":"user","message":{"role":"user","content":"thanks, later"},"uuid":"2222-0004","timestamp":"2020-04-01T10:02:00.000Z"}'
  printf '%s\n' "$retro" | sed 's/UUID/2222-0005/'
  printf '%s\n' '{"type":"user","message":{"content":"<command-name>/developer-os:session-retro</command-name>"},"uuid":"2222-0006","timestamp":"2020-04-01T10:03:00.000Z"}'
} > "$T/src/projects/p/d.jsonl"
expect "--source splits user, hook and model calls and counts the nudges" "session-retro 1 1 1 2" \
  "$(CLAUDE_CONFIG_DIR=$T/src python3 -I "$M" --source)"

# --preloaded: skills the plugin's agents preload, with those agents' dispatches in the last 30 days.
mkdir -p "$T/plug/scripts" "$T/plug/plugin/agents" "$T/pre/projects/p"
cp "$U" "$T/plug/scripts/usage.py"
printf -- '---\nname: rev\nskills:\n  - developer-os:testing-conventions\n---\n\nBody.\n' > "$T/plug/plugin/agents/rev.md"
printf -- '---\nname: qa\nskills: [developer-os:testing-conventions, developer-os:spec]\n---\n' > "$T/plug/plugin/agents/qa.md"
{
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Agent","input":{"description":"x","subagent_type":"developer-os:rev","prompt":"y"}}]},"uuid":"3333-0001","timestamp":"'"$today"'T10:00:00.000Z"}'
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Agent","input":{"description":"x","subagent_type":"developer-os:qa","prompt":"y"}}]},"uuid":"3333-0002","timestamp":"2020-01-01T10:00:00.000Z"}'
} > "$T/pre/projects/p/e.jsonl"
expect "--preloaded lists preloaded skills, so none is taken for unused" "$(printf 'spec qa 0\ntesting-conventions qa,rev 1')" \
  "$(CLAUDE_CONFIG_DIR=$T/pre python3 -I "$T/plug/scripts/usage.py" --preloaded)"
# The user's own agents preload the user's own skills: without them such a skill would read as unused.
mkdir -p "$T/pre/agents"
printf -- '---\nname: mine\nskills: [my-skill]\n---\n' > "$T/pre/agents/mine.md"
printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Agent","input":{"description":"x","subagent_type":"mine","prompt":"y"}}]},"uuid":"3333-0003","timestamp":"'"$today"'T10:00:00.000Z"}' \
  >> "$T/pre/projects/p/e.jsonl"
expect "--all --preloaded counts the user's own agents" \
  "$(printf 'developer-os:spec qa 0\ndeveloper-os:testing-conventions qa,rev 1\nmy-skill mine 1')" \
  "$(CLAUDE_CONFIG_DIR=$T/pre python3 -I "$T/plug/scripts/usage.py" --all --preloaded)"
# One agent home reached twice (here through a symlink), and a project agent named as a user agent, count once.
ln -s "$T/pre" "$T/pre-link"
expect "--preloaded counts an agent home given twice once" \
  "$(printf 'developer-os:spec qa 0\ndeveloper-os:testing-conventions qa,rev 1\nmy-skill mine 1')" \
  "$(CLAUDE_CONFIG_DIR=$T/pre python3 -I "$T/plug/scripts/usage.py" --all --preloaded "$T/pre-link")"
mkdir -p "$T/prj/.git" "$T/prj/.claude/agents"
cp "$T/pre/agents/mine.md" "$T/prj/.claude/agents/mine.md"
expect "--preloaded counts same-named user and project agents once" \
  "$(printf 'developer-os:spec qa 0\ndeveloper-os:testing-conventions qa,rev 1\nmy-skill mine 1')" \
  "$(cd "$T/prj" && CLAUDE_CONFIG_DIR=$T/pre python3 -I "$T/plug/scripts/usage.py" --all --preloaded)"

# --asks: per-rule counts from the guard ask log and its rotated file, and the sessions the asks came from.
G=$T/ask/plugins/data/developer-os-developer-os/guard
mkdir -p "$G" "$T/tmp"
{
  printf '%s\n' '{"ts":"'"$today"'T10:00:00Z","reason":"tests","rule":"tests","tool":"Edit"}'
  printf '%s\n' '{"ts":"2020-01-01T10:00:00Z","reason":"destroy","rule":"rm-rf","tool":"Bash"}'
  printf '%s\n' 'not json'
} > "$G/asks.jsonl"
printf '%s\n' '{"ts":"2020-01-01T10:00:00Z","reason":"destroy","rule":"rm-rf","tool":"Bash"}' > "$G/asks.jsonl.1"
expect "--asks counts asks per rule" "$(printf 'rm-rf 0 2 n/a\ntests 1 1 n/a')" \
  "$(CLAUDE_CONFIG_DIR=$T/ask CLAUDE_PLUGIN_DATA= TMPDIR=$T/tmp python3 -I "$M" --asks)"
{
  printf '%s\n' '{"ts":"'"$today"'T11:00:00Z","reason":"tests","rule":"tests","tool":"Edit","session":"s1","id":"a1"}'
  printf '%s\n' '{"ts":"'"$today"'T11:00:01Z","ran":"a1"}'
  printf '%s\n' '{"ts":"'"$today"'T11:05:00Z","reason":"tests","rule":"tests","tool":"Write","session":"s1","id":"a2"}'
  printf '%s\n' '{"ts":"'"$today"'T11:06:00Z","reason":"tests","rule":"tests","tool":"Write","session":"s2"}'
} >> "$G/asks.jsonl"
expect "--asks counts each session of a rule once and ignores old ran lines" "$(printf 'rm-rf 0 2 n/a\ntests 4 4 2')" \
  "$(CLAUDE_CONFIG_DIR=$T/ask CLAUDE_PLUGIN_DATA= TMPDIR=$T/tmp python3 -I "$M" --asks)"
# T93: without os.getuid (native Windows) --asks reads the plugin data logs and skips the per-user /tmp one.
expect "--asks without os.getuid" "$(printf 'rm-rf 0 2 n/a\ntests 4 4 2')" \
  "$(CLAUDE_CONFIG_DIR=$T/ask CLAUDE_PLUGIN_DATA= TMPDIR=$T/tmp python3 -I -c 'import os, runpy, sys
del os.getuid
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")' "$M" --asks 2>&1)"

# --asks reads the per-user /tmp guard log only from this user's own real directories and regular files, and prints
# no control character of a rule.
me=$(id -u)
mkdir -p "$T/noask" "$T/tmp2/developer-os-$me/guard" "$T/tmp3/developer-os-$me" "$T/elsewhere"
printf '%s\n' '{"ts":"'"$today"'T10:00:00Z","reason":"x","rule":"own\nrule","tool":"Edit"}' > "$T/tmp2/developer-os-$me/guard/asks.jsonl"
expect "--asks reads the user's own /tmp guard log and replaces control characters of a rule" "own?rule 1 1 n/a" \
  "$(CLAUDE_CONFIG_DIR=$T/noask CLAUDE_PLUGIN_DATA= TMPDIR=$T/tmp2 python3 -I "$M" --asks)"
printf '%s\n' '{"ts":"'"$today"'T10:00:00Z","reason":"x","rule":"planted","tool":"Edit"}' > "$T/elsewhere/asks.jsonl"
ln -s "$T/elsewhere" "$T/tmp3/developer-os-$me/guard"
expect "--asks ignores a symlinked guard directory" "" \
  "$(CLAUDE_CONFIG_DIR=$T/noask CLAUDE_PLUGIN_DATA= TMPDIR=$T/tmp3 python3 -I "$M" --asks)"
mkdir -p "$T/tmp4/developer-os-$me/guard"
ln -s "$T/elsewhere/asks.jsonl" "$T/tmp4/developer-os-$me/guard/asks.jsonl"
expect "--asks ignores a log that is a symlink, not a regular file" "" \
  "$(CLAUDE_CONFIG_DIR=$T/noask CLAUDE_PLUGIN_DATA= TMPDIR=$T/tmp4 python3 -I "$M" --asks)"
other=$((me + 1))
mkdir -p "$T/tmp5/developer-os-$other/guard"
cp "$T/tmp2/developer-os-$me/guard/asks.jsonl" "$T/tmp5/developer-os-$other/guard/asks.jsonl"
expect "--asks ignores a guard directory owned by another user" "" \
  "$(CLAUDE_CONFIG_DIR=$T/noask CLAUDE_PLUGIN_DATA= TMPDIR=$T/tmp5 python3 -I -c 'import os, runpy, sys
real = os.getuid
os.getuid = lambda: real() + 1
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")' "$M" --asks 2>&1)"

# --vault: Reads of vault notes and the sessions that made them, the brain-search trend and the inbox size.
mkdir -p "$T/vault/_inbox" "$T/vault/DEV" "$T/vlt/projects/p"
: > "$T/vault/_inbox/a.md"; : > "$T/vault/_inbox/b.md"; : > "$T/vault/DEV/x.md"
old=$(python3 -c 'import datetime as d; print(d.datetime.now(d.timezone.utc).date() - d.timedelta(days=40))')
read_line() { printf '%s\n' '{"sessionId":"'"$1"'","message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"'"$2"'"}}]},"uuid":"'"$3"'","timestamp":"'"$today"'T10:00:00.000Z"}'; }
{
  read_line s1 "$T/vault/DEV/x.md" 4444-0001
  read_line s2 "$T/vault/DEV/x.md" 4444-0002
  read_line s2 "$T/other.md" 4444-0003
  read_line s3 "$T/vault-other/x.md" 4444-0004
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:brain-search"}}]},"uuid":"4444-0005","timestamp":"'"$today"'T10:00:00.000Z"}'
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:brain-search"}}]},"uuid":"4444-0006","timestamp":"'"$old"'T10:00:00.000Z"}'
} > "$T/vlt/projects/p/f.jsonl"
expect "--vault reports read-through, the brain-search trend and the inbox" \
  "$(printf 'vault-reads 2 2 2 2\nvault-list 0 0 0 0\nbrain-search 1 1\ninbox 2')" \
  "$(CLAUDE_CONFIG_DIR=$T/vlt python3 -I "$U" --vault "$T/vault")"

# vault-list: sessions given the brain-index list, those of them that read a note, and notes read on and off the list.
# usage.py parses what brain-index.py prints, so the list is that hook's own output for this vault.
mkdir -p "$T/idx/config" "$T/idx/repo"
git init -q "$T/idx/repo"
printf '**Vault project slug:** `p`\n' > "$T/idx/repo/_Context.md"
printf 'Brain vault: %s\n' "$T/vault" > "$T/idx/config/CLAUDE.md"
printf -- '---\nstatus: active\nupdated: %s\nsummary: "X."\nproject: p\n---\n' "$today" > "$T/vault/DEV/x.md"
printf -- '---\nstatus: inbox\nupdated: %s\nsummary: "A."\nproject: p\n---\n' "$today" > "$T/vault/_inbox/a.md"
index=$(printf '{"source":"startup","cwd":"%s"}' "$T/idx/repo" |
  env -i PATH="$PATH" HOME="$T/idx" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 CLAUDE_CONFIG_DIR="$T/idx/config" \
    CLAUDE_PLUGIN_DATA="$T/idx/data" DEVELOPER_OS_HOOK_TRACE=1 python3 "$R/plugin/hooks/brain-index.py" 2>&1)
listed() {
  python3 -I -c 'import json, sys
body, session, uid, day = sys.argv[1:]
att = {"type": "hook_success", "hookName": "SessionStart:startup", "content": body}
print(json.dumps({"type": "attachment", "attachment": att, "sessionId": session, "uuid": uid,
                  "timestamp": day + "T09:00:00.000Z"}, separators=(",", ":"), ensure_ascii=False))' "$index" "$1" "$2" "$3"
}
{
  listed s1 5555-0001 "$today"
  listed s4 5555-0002 "$today"
  listed s5 5555-0003 "$old"
  read_line s1 "$T/vault/_inbox/a.md" 5555-0004
  read_line s5 "$T/vault/DEV/x.md" 5555-0005
} > "$T/vlt/projects/p/g.jsonl"
expect "--vault vault-list counts listed sessions and reads on and off the list" \
  "$(printf 'vault-reads 4 4 3 3\nvault-list 2 1 2 0\nbrain-search 1 1\ninbox 2')" \
  "$(CLAUDE_CONFIG_DIR=$T/vlt python3 -I "$U" --vault "$T/vault")"
printf '%s\n' '{"sessionId":"s1","message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"'"$T/vault/DEV/y.md"'"}}]},"uuid":"5555-0006","timestamp":"'"$today"'T10:00:00.000Z"}' >> "$T/vlt/projects/p/g.jsonl"
expect "--vault vault-list counts a note read off the list" \
  "$(printf 'vault-reads 5 5 3 3\nvault-list 2 1 2 1\nbrain-search 1 1\ninbox 2')" \
  "$(CLAUDE_CONFIG_DIR=$T/vlt python3 -I "$U" --vault "$T/vault")"
expect "--all --vault counts the plugin-prefixed brain-search call" \
  "$(printf 'vault-reads 5 5 3 3\nvault-list 2 1 2 1\nbrain-search 1 1\ninbox 2')" \
  "$(CLAUDE_CONFIG_DIR=$T/vlt python3 -I "$U" --all --vault "$T/vault")"
expect "usage-report.py --vault prints the vault counts, vault-list included" \
  "$(printf 'vault-reads 5 5 3 3\nvault-list 2 1 2 1\nbrain-search 1 1\ninbox 2')" \
  "$(CLAUDE_CONFIG_DIR=$T/vlt python3 -I "$M" --vault "$T/vault" 2>&1)"
out=$(python3 -I "$M" --vault "$T/none" 2>&1)
expect "usage-report.py --vault needs a directory" \
  "2 usage: usage-report.py (--source | --asks | --outcomes [--all] | --vault <dir>) [<extra config dir> ...]" "$? $out"
out=$(python3 -I "$M" --vault "$T/vault" --asks 2>&1)
expect "usage-report.py takes one report, --vault included" \
  "2 usage: usage-report.py (--source | --asks | --outcomes [--all] | --vault <dir>) [<extra config dir> ...]" "$? $out"

# The 30-day window includes the day exactly 30 days back and excludes the 31st.
day30=$(python3 -c 'import datetime as d; print(d.date.today() - d.timedelta(days=30))')
day31=$(python3 -c 'import datetime as d; print(d.date.today() - d.timedelta(days=31))')
mkdir -p "$T/edge/projects/p"
{
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:edge30"}}]},"uuid":"6666-0001","timestamp":"'"$day30"'T10:00:00.000Z"}'
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:edge31"}}]},"uuid":"6666-0002","timestamp":"'"$day31"'T10:00:00.000Z"}'
} > "$T/edge/projects/p/h.jsonl"
expect "the 30d column counts a call 30 days ago and not one 31 days ago" \
  "$(printf 'edge30 1 1 %s\nedge31 0 1 %s' "$day30" "$day31")" \
  "$(CLAUDE_CONFIG_DIR=$T/edge python3 -I "$U")"

# S8-8: "today" is the local date, as everywhere else in the plugin. A POSIX zone whose date differs from UTC's now
# (UTC+14 or UTC-11: one of them always differs) must move the 30-day window with it.
for zone in UTC-14 UTC+11; do
  [ "$(TZ=$zone date +%F)" != "$(date -u +%F)" ] && break
done
ldate=$(TZ=$zone date +%F)
lday30=$(python3 -c 'import datetime as d, sys; print(d.date.fromisoformat(sys.argv[1]) - d.timedelta(days=30))' "$ldate")
lday31=$(python3 -c 'import datetime as d, sys; print(d.date.fromisoformat(sys.argv[1]) - d.timedelta(days=31))' "$ldate")
mkdir -p "$T/tz/projects/p"
{
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:tz30"}}]},"uuid":"6a66-0001","timestamp":"'"$lday30"'T10:00:00.000Z"}'
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:tz31"}}]},"uuid":"6a66-0002","timestamp":"'"$lday31"'T10:00:00.000Z"}'
} > "$T/tz/projects/p/h.jsonl"
expect "the 30-day window counts back from the local date" \
  "$(printf 'tz30 1 1 %s\ntz31 0 1 %s' "$lday30" "$lday31")" \
  "$(TZ=$zone CLAUDE_CONFIG_DIR=$T/tz python3 -I "$U")"

# S8-2: a CLAUDE_CONFIG_DIR inside the repository of the working directory is ignored, as the hooks and setup-check
# ignore it (a project's settings `env` block can set it); ~/.claude is read instead.
mkdir -p "$T/repo/.git" "$T/repo/cfg/projects/p" "$T/home/.claude/projects/p"
cp "$T/lst/projects/p/a.jsonl" "$T/repo/cfg/projects/p/a.jsonl"
printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:homeskill"}}]},"uuid":"6b66-0001","timestamp":"2020-07-01T10:00:00.000Z"}' \
  > "$T/home/.claude/projects/p/h.jsonl"
expect "a CLAUDE_CONFIG_DIR inside the repository is ignored" "homeskill 0 1 2020-07-01" \
  "$(cd "$T/repo" && HOME=$T/home CLAUDE_CONFIG_DIR=$T/repo/cfg python3 -I "$U" 2>&1)"
expect "a CLAUDE_CONFIG_DIR outside the repository is read" "homeskill 0 1 2020-07-01" \
  "$(cd "$T/repo" && HOME=$T/none CLAUDE_CONFIG_DIR=$T/home/.claude python3 -I "$U" 2>&1)"

# N07: transcript lines that no record envelope matches name the likely cause on stderr; the exit status stays 0.
mkdir -p "$T/fmt/projects/p"
printf '%s\n%s\n' '{"kind":"msg","id":"1","at":"2026-01-01T00:00:00Z"}' 'not json at all' > "$T/fmt/projects/p/x.jsonl"
fmt=$(CLAUDE_CONFIG_DIR=$T/fmt python3 -I "$U" 2>&1 >/dev/null)
expect "unrecognised transcript lines: one stderr line naming the cause" \
  "usage.py: read 2 transcript lines but recognised no record; the transcript format may have changed" "$fmt"
expect "unrecognised transcript lines: stdout empty, exit 0" "|0" \
  "$(CLAUDE_CONFIG_DIR=$T/fmt python3 -I "$U" 2>/dev/null)|$?"
expect "--outcomes names the cause too" \
  "usage-report.py: read 2 transcript lines but recognised no record; the transcript format may have changed" \
  "$(CLAUDE_CONFIG_DIR=$T/fmt python3 -I "$M" --outcomes 2>&1 >/dev/null)"
expect "recognised transcripts print nothing on stderr" "" "$(CLAUDE_CONFIG_DIR=$T/edge python3 -I "$U" 2>&1 >/dev/null)"

# --listing and --preloaded read no transcript last written before the 30-day window; the all-time modes read it.
mkdir -p "$T/mt/projects/p"
{
  printf '%s\n' '{"attachment":{"type":"skill_listing","content":"- developer-os:spec"},"type":"attachment","uuid":"7777-0001","timestamp":"'"$today"'T09:00:00.000Z"}'
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:spec"}}]},"uuid":"7777-0002","timestamp":"'"$today"'T10:00:00.000Z"}'
} > "$T/mt/projects/p/old.jsonl"
touch -t 202001010000 "$T/mt/projects/p/old.jsonl"
expect "--listing skips a transcript last written before the window" "" "$(CLAUDE_CONFIG_DIR=$T/mt python3 -I "$U" --listing)"
expect "the all-time default reads that transcript" "spec 1 1 $today" "$(CLAUDE_CONFIG_DIR=$T/mt python3 -I "$U")"
touch "$T/mt/projects/p/old.jsonl"
expect "--listing reads a recently written transcript" "spec 1 1" "$(CLAUDE_CONFIG_DIR=$T/mt python3 -I "$U" --listing)"

# --outcomes: open-pr is corrected ("nie, ...") after its turn, its commit is reverted and its first `gh pr checks`
# fails (a later pass does not count); fix-pr's first checks pass and "now merge it" is no correction. A tool result
# and a typed command between are not the user's answer; a resumed copy of the file counts once.
mkdir -p "$T/out/projects/p"
sk() { printf '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:%s"}}]},"uuid":"%s","timestamp":"2020-06-01T10:00:00.000Z"}\n' "$1" "$2"; }
sh_() { printf '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"%s","name":"Bash","input":{"command":"%s"}}]},"uuid":"%s","timestamp":"2020-06-01T10:00:00.000Z"}\n' "$1" "$2" "$3"; }
res() { printf '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"%s","content":"%s"}]},"uuid":"%s","timestamp":"2020-06-01T10:00:00.000Z"}\n' "$1" "$2" "$3"; }
say() { printf '{"type":"user","message":{"role":"user","content":"%s"},"uuid":"%s","timestamp":"2020-06-01T10:00:00.000Z"}\n' "$1" "$2"; }
{
  sk open-pr 8888-0001
  sh_ t1 'gh pr checks 12' 8888-0002
  res t1 'test\tfail\t1m\nlint\tpass\t10s' 8888-0003
  sh_ t2 'gh pr checks 12' 8888-0004
  res t2 'test\tpass\t1m' 8888-0005
  printf '%s\n' '{"type":"user","message":{"content":"<command-name>/clear</command-name>"},"uuid":"8888-0006","timestamp":"2020-06-01T10:00:00.000Z"}'
  say 'nie, to nie ten branch' 8888-0007
  sh_ t3 'git revert --no-edit HEAD' 8888-0008
  say 'no' 8888-0009
  sk fix-pr 8888-0010
  sh_ t4 'gh pr checks 12' 8888-0011
  res t4 'test\tpass\t1m' 8888-0012
  say 'now merge it' 8888-0013
} > "$T/out/projects/p/o.jsonl"
cp "$T/out/projects/p/o.jsonl" "$T/out/projects/p/resumed.jsonl"
expect "--outcomes: corrections, reverts and the first gh pr checks per skill" "$(printf 'fix-pr 0 0 1/1\nopen-pr 1 1 0/1')" \
  "$(CLAUDE_CONFIG_DIR=$T/out python3 -I "$M" --outcomes)"
expect "--outcomes prints no transcript text" 0 "$(CLAUDE_CONFIG_DIR=$T/out python3 -I "$M" --outcomes | grep -c -e branch -e merge)"

# --outcomes reads the status column: a pending run waits for the next one, a passing check named error-handling-tests
# or no-fail-fast is a pass, "no problem" is no correction, a second call of the skill gets its own first run, and a
# tool call and result without ids are not paired.
mkdir -p "$T/out2/projects/p"
{
  sk pr-cycle 9999-0001
  sh_ c1 'gh pr checks 3' 9999-0002
  res c1 'build\tpending\t0\nlint\tpass\t1s' 9999-0003
  sh_ c2 'gh pr checks 3' 9999-0004
  res c2 'error-handling-tests\tpass\t1m\nno-fail-fast\tpass\t2s' 9999-0005
  say 'no problem, thanks' 9999-0006
  sk pr-cycle 9999-0007
  sh_ c3 'gh pr checks 3' 9999-0008
  res c3 'test\tfail\t1m' 9999-0009
  sk spec 9999-0010
  printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"gh pr checks 3"}}]},"uuid":"9999-0011","timestamp":"2020-06-01T10:00:00.000Z"}'
  printf '%s\n' '{"type":"user","message":{"content":[{"type":"tool_result","content":"test\tpass\t1m"}]},"uuid":"9999-0012","timestamp":"2020-06-01T10:00:00.000Z"}'
} > "$T/out2/projects/p/o.jsonl"
expect "--outcomes reads check status, not names, and waits out pending" "$(printf 'pr-cycle 0 0 1/2\nspec 0 0 0/0')" \
  "$(CLAUDE_CONFIG_DIR=$T/out2 python3 -I "$M" --outcomes)"

# An interrupt line (a rejected tool call writes one too) and a compaction summary are not the user's next prompt, and
# merge-when-green reads checks as `gh pr checks <n> --json name,bucket`, after a background --watch with no rows.
mkdir -p "$T/out4/projects/p"
{
  sk spec 7c00-0001
  say '[Request interrupted by user for tool use]' 7c00-0002
  say 'no, that is wrong' 7c00-0003
  sk open-pr 7c00-0004
  printf '%s\n' '{"type":"user","isCompactSummary":true,"message":{"content":"This session is being continued from a previous conversation."},"uuid":"7c00-0005","timestamp":"2020-06-01T10:00:00.000Z"}'
  say 'nie, inaczej' 7c00-0006
  sk merge-when-green 7c00-0007
  sh_ j1 'gh pr checks 4 --watch --interval 30' 7c00-0008
  res j1 'Command running in background with ID: b1' 7c00-0009
  sh_ j2 'gh pr checks 4 --json name,bucket' 7c00-0010
  res j2 '[{\"bucket\":\"pending\",\"name\":\"check\"}]' 7c00-0011
  sh_ j3 'gh pr checks 4 --json name,bucket' 7c00-0012
  res j3 '[{\"bucket\":\"pass\",\"name\":\"check\"},{\"bucket\":\"skipping\",\"name\":\"docs\"}]' 7c00-0013
  sk fix-pr 7c00-0014
  sh_ j4 'gh pr checks 4 --json name,bucket' 7c00-0015
  res j4 'Exit code 1\n[{\"bucket\":\"fail\",\"name\":\"check\"}]' 7c00-0016
} > "$T/out4/projects/p/o.jsonl"
expect "--outcomes reads past interrupts and compaction, and reads the JSON rows of gh pr checks" \
  "$(printf 'fix-pr 0 0 0/1\nmerge-when-green 0 0 1/1\nopen-pr 1 0 0/0\nspec 1 0 0/0')" \
  "$(CLAUDE_CONFIG_DIR=$T/out4 python3 -I "$M" --outcomes)"

# SCRIPT-08: a command tag counts only in the user's own text. A tool result (as a string or a text block), assistant
# text and a meta line that quote one do not; a typed command does, as a string or a list of text blocks; a Skill call
# on a line whose text quotes a tag still counts.
mkdir -p "$T/quo/projects/p"
rec() { printf '{"type":"%s","message":{"content":%s},"uuid":"%s","timestamp":"2020-06-01T10:00:00.000Z"}\n' "$1" "$2" "$3"; }
tag() { printf '<command-name>/developer-os:%s</command-name>' "$1"; }
{
  rec user '[{"type":"tool_result","tool_use_id":"x","content":"'"$(tag quoted-result)"'"}]' 7a00-0001
  rec user '[{"type":"tool_result","tool_use_id":"x","content":[{"type":"text","text":"'"$(tag quoted-block)"'"}]}]' 7a00-0002
  rec assistant '[{"type":"text","text":"'"$(tag quoted-answer)"'"}]' 7a00-0003
  printf '%s\n' '{"type":"user","isMeta":true,"message":{"content":"'"$(tag quoted-meta)"'"},"uuid":"7a00-0004","timestamp":"2020-06-01T10:00:00.000Z"}'
  rec user '"<command-message>typed-string</command-message>\n'"$(tag typed-string)"'"' 7a00-0005
  rec user '[{"type":"text","text":"'"$(tag typed-block)"'"}]' 7a00-0006
  rec assistant '[{"type":"text","text":"'"$(tag quoted-beside)"'"},{"type":"tool_use","name":"Skill","input":{"skill":"developer-os:called"}}]' 7a00-0007
} > "$T/quo/projects/p/q.jsonl"
expect "a command tag quoted in a tool result or assistant text is not counted" \
  "$(printf 'called 0 1 2020-06-01\ntyped-block 0 1 2020-06-01\ntyped-string 0 1 2020-06-01')" \
  "$(CLAUDE_CONFIG_DIR=$T/quo python3 -I "$U")"
expect "a command tag quoted in a tool result is no typed command (--typed)" \
  "$(printf 'typed-block 0 1 2020-06-01\ntyped-string 0 1 2020-06-01')" \
  "$(CLAUDE_CONFIG_DIR=$T/quo python3 -I "$U" --typed)"
expect "a command tag quoted in a tool result is no user call (--source)" \
  "$(printf 'called 0 0 1 0\ntyped-block 1 0 0 0\ntyped-string 1 0 0 0')" \
  "$(CLAUDE_CONFIG_DIR=$T/quo python3 -I "$M" --source)"

# SCRIPT-10: a compaction summary and prose that quotes a tag were not typed; a typed command's text starts with one of
# its two tags, in either order, after any whitespace.
mkdir -p "$T/sum/projects/p"
{
  printf '%s\n' '{"type":"user","isCompactSummary":true,"message":{"content":"'"$(tag summary-start)"'"},"uuid":"7d00-0001","timestamp":"2020-06-01T10:00:00.000Z"}'
  printf '%s\n' '{"type":"user","isCompactSummary":true,"message":{"content":"This session is being continued. You ran '"$(tag summary-quote)"' before."},"uuid":"7d00-0002","timestamp":"2020-06-01T10:00:00.000Z"}'
  rec user '"what does '"$(tag prose-string)"' mean?"' 7d00-0003
  rec user '[{"type":"text","text":"see this: '"$(tag prose-block)"'"}]' 7d00-0004
  rec user '"  \n'"$(tag name-first)"'\n<command-message>name-first</command-message>"' 7d00-0005
  rec user '[{"type":"text","text":"<command-message>message-first</command-message>\n'"$(tag message-first)"'"}]' 7d00-0006
} > "$T/sum/projects/p/s.jsonl"
expect "a command tag quoted in a compaction summary or in prose is not counted" \
  "$(printf 'message-first 0 1 2020-06-01\nname-first 0 1 2020-06-01')" \
  "$(CLAUDE_CONFIG_DIR=$T/sum python3 -I "$U" --typed)"

# SCRIPT-08: a typed skill command takes over from the previous skill as a Skill call does; a built-in such as /clear
# does not, with or without --all.
mkdir -p "$T/out3/projects/p"
typed() { printf '{"type":"user","message":{"content":"<command-name>/%s</command-name>"},"uuid":"%s","timestamp":"2020-06-01T10:00:00.000Z"}\n' "$1" "$2"; }
{
  sk open-pr 7b00-0001
  say 'thanks' 7b00-0002
  typed developer-os:fix-pr 7b00-0003
  say 'no, the other one' 7b00-0004
  typed clear 7b00-0005
  n=0
  for builtin in background branch btw cd chrome copy desktop diff extra-usage feedback fork goal import \
    install-slack-app new remote-control sandbox setup-bedrock setup-vertex stats tui usage-credits web-setup; do
    n=$((n + 1))
    typed "$builtin" "7b01-$n"
  done
  sh_ r1 'git revert --no-edit HEAD' 7b00-0006
} > "$T/out3/projects/p/o.jsonl"
expect "--outcomes: a typed skill command takes over the outcomes" "$(printf 'fix-pr 1 1 0/0\nopen-pr 0 0 0/0')" \
  "$(CLAUDE_CONFIG_DIR=$T/out3 python3 -I "$M" --outcomes)"
expect "--all --outcomes: a typed skill command takes over the outcomes, /clear does not" \
  "$(printf 'developer-os:fix-pr 1 1 0/0\ndeveloper-os:open-pr 0 0 0/0')" \
  "$(CLAUDE_CONFIG_DIR=$T/out3 python3 -I "$M" --all --outcomes)"

exit "$failed"
