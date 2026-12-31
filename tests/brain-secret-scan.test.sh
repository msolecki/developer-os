#!/bin/sh
# plugin/skills/brain-capture/secret_scan.py: the skills' secret scan uses guard_core.py's SECRET (T61, T12).
# Tokens are built at run time, so this file holds none for gitleaks to find.
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/plugin/skills/brain-capture/secret_scan.py
. "$(dirname "$0")/lib.sh" || exit 1
expect() { assert_eq "secret_scan: $1" "$2" "$3"; }
scan() { printf '%s\n' "$1" | python3 -I "$2" 2>/dev/null; echo "exit=$?"; }

aws="AKIA$(printf 'ABCDEFGHIJKLMNOP')"
pw="$(printf 'pass')word = hunter2hunter"
expect "clean note" "no match
exit=0" "$(scan 'A lesson with no secret.' "$S")"
expect "key on line 2" "line 2: AKIA...
exit=1" "$(scan "first line
key $aws" "$S")"
expect "password assignment" "line 1: pass...
exit=1" "$(scan "$pw" "$S")"
expect "redacted note" "no match
exit=0" "$(scan 'password = [REDACTED]' "$S")"
expect "two hits" "line 1: AKIA...
line 3: pass...
exit=1" "$(scan "$aws
ok
$pw" "$S")"
# PERF-08: files named as arguments are scanned by one process; only hits are printed, each with its file.
printf 'key %s\n' "$aws" > "$T/note.md"
printf 'nothing here\n' > "$T/clean.md"
printf 'ok\n%s\n' "$pw" > "$T/it's a note.md"
paths() { python3 -I "$S" "$@" </dev/null 2>&1; echo "exit=$?"; }
expect "hits in several files name each file and line" "$T/note.md: line 1: AKIA...
$T/it's a note.md: line 2: pass...
exit=1" "$(paths "$T/note.md" "$T/clean.md" "$T/it's a note.md")"
expect "clean files print nothing" "exit=0" "$(paths "$T/clean.md" "$T/clean.md")"
expect "an unreadable file fails the scan, and the others are still scanned" \
"$T/gone.md: scan failed: FileNotFoundError
$T/note.md: line 1: AKIA...
exit=2" "$(paths "$T/gone.md" "$T/note.md")"

v=$(printf 'abcd%s' '1234efgh5678')
for k in "AWS_SECRET_ACCESS_KEY=wJalr$v" "SECRET_KEY=django-insecure-$v" "PRIVATE_KEY=$v" "\"secret_key\": \"$v\""; do
  expect "compound key name: ${k%%[=:]*}" "exit=1" "$(scan "$k" "$S" | tail -n 1)"
  h=$(printf '%s\n' "$k" | python3 -I -B -c 'import sys
sys.path.insert(0, sys.argv[1] + "/plugin/skills/session-retro")
import harvest
print(harvest.redact(sys.stdin.read().strip()))' "$R" 2>&1)
  case "$h" in *"$v"*) echo "FAIL harvest: not redacted: $h" >&2; failed=1 ;; *) echo "ok   harvest redacts: ${k%%[=:]*}" ;; esac
done
expect "ordinary assignment stays clean" "no match
exit=0" "$(scan 'token_count = 3' "$S")"
# A bind placeholder or an env reference after `=` is not a secret value (T2).
for k in 'claimToken = :token)' 'api_key = $API_KEY_FROM_ENV' 'secret = ?placeholder'; do
  expect "placeholder stays clean: $k" "exit=0" "$(scan "$k" "$S" | tail -n 1)"
done
# A real value glued behind a placeholder is still a secret.
for k in "$(printf 'pass')word = \${DB}hunter2xyz" "$(printf 'pass')word = \$FOO-realsecret"; do
  expect "glued value is found: $k" "exit=1" "$(scan "$k" "$S" | tail -n 1)"
done
expect "token = literal still matches" "exit=1" "$(scan "token = $v" "$S" | tail -n 1)"
expect "quoted password still matches" "exit=1" "$(scan "$(printf 'pass')word = \"hunter22x\"" "$S" | tail -n 1)"
expect "AWS secret access key still matches" "exit=1" "$(scan "AWS_SECRET_ACCESS_KEY=$(printf 'wJalrXUtnFEMI%s' '/K7MDENG')" "$S" | tail -n 1)"
# sk- inside a word is a note name, not a key: [[verify-task-premises-against-commits]].
expect "sk- inside a word stays clean" "no match
exit=0" "$(scan '[[verify-ta''sk-premises-against-commits]] and [[client-a''sk-for-instructions-before-x]]' "$S")"
sk="s""k-$(printf 'proj%s' 'ABCDEFGHIJKLMNOPQRSTUV')"
expect "sk- key after a space" "line 1: sk-p...
exit=1" "$(scan "key $sk" "$S")"
expect "sk- key after a quote" "line 1: sk-p...
exit=1" "$(scan "OPENAI_KEY='$sk'" "$S")"

# More credential shapes, each built from split strings. harvest redacts what the scan finds.
rep() { printf "$1%.0s" $(seq 1 "$2"); }
redacted() { printf '%s\n' "$1" | python3 -I -B -c 'import sys
sys.path.insert(0, sys.argv[1] + "/plugin/skills/session-retro")
import harvest
print(harvest.redact(sys.stdin.read().strip()))' "$R" 2>&1; }
pv="Zq7$(rep x 8)"
b64="dXNlcjpw$(printf 'YXNzd29yZA%s' '==')"
for k in "redis:""//:$pv@cache:6379/0""DB_P""ASS=$pv" "MYSQL_P""WD=$pv" "export SMTP_P""ASS=\"$pv\"" "db_p""ass: $pv" \
  "Authorization: Bas""ic $b64" "curl -u admin:$pv https://x.example" "curl -sS --user 'admin:$pv' https://x.example" \
  "xa""pp-1-A0$(rep B 8)-$(rep 1 12)-$(rep c 32)" "S""G.$(rep a 22).$(rep b 43)" "h""f_$(rep a 34)" \
  "py""pi-AgEIcHlwaS5vcmc$(rep a 40)" "ya""29.$(rep a 40)" "dop""_v1_$(rep a 64)" "shp""at_$(rep a 32)" \
  "AGE-SECRET-""KEY-1$(rep Q 58)"; do
  expect "shape found: ${k%%[=:@ ]*}" "exit=1" "$(scan "x $k" "$S" | tail -n 1)"
  case "$(redacted "x $k")" in *'[REDACTED]'*) ;; *) echo "FAIL harvest: not redacted: ${k%%[=:@ ]*}" >&2; failed=1 ;; esac
done
for t in 'http://localhost:5173/@vite/client' 'http://localhost:8080/?next=@home' 'http://:8080/@fs/x' 'the first_pass = 1' \
  'BY_PASS=$BY_PASS_VALUE' 'DB_P''ASS=$DB_PASSWORD' 'DB_P''ASS=${DB_PASSWORD}' 'MYSQL_P''WD=[REDACTED]' 'cd "$OLDPWD" && ls' \
  'a_passes = compute_passes()' 'Basic understanding of the flow' 'Basic authentication is off' 'basic internationalization' \
  'Basic read/write/execute permissions' 'curl -u "$GH_USER:$GH_TOKEN" https://x.example' 'curl -u admin:<password> x' \
  'curl -u admin x' 'curl --user-agent "Mozilla:5.0" x' 'the pypi-package-name-of-this-project-is-long' 'see SG.md.txt' \
  'the hf_hub_download function' 'a dop_v1_ prefix marks a token'; do
  expect "stays clean: $t" "exit=0" "$(scan "$t" "$S" | tail -n 1)"
done

# SEC-26: fixed vendor prefixes, each with its own fake token; the label is the prefix, never the token.
a32="$(rep a 16)$(rep 7 16)"
for k in "hvs~h""vs.$a32" "GOCSPX~GOCS""PX-$a32" "lin_api~lin_api_""$a32" "ntn~nt""n_$a32" "sntrys~sntr""ys_eyJpYXQiOj$a32" \
  "sntryu~sntr""yu_$a32" "sbp~sb""p_$a32" "sb_secret~sb_se""cret_$a32" "dckr_pat~dckr_""pat_$a32" "ATATT3~ATA""TT3xFfGF0$a32" \
  "figd~fi""gd_$a32" "glsa~gl""sa_${a32}_1a2b3c4d" "gsk~gs""k_$a32" "xai~xa""i-$a32" "rubygems~ruby""gems_$(rep a 48)" \
  "dp.pt~dp.p""t.$a32$(rep b 8)" "pscale_pw~pscale_""pw_$a32" "NRAK~NR""AK-$(rep A 14)$(rep 7 13)" \
  "PMAK~PM""AK-$(rep a 24)-$(rep b 34)" "gldt~gl""dt-$a32" "glrt~gl""rt-$a32" "glptt~glp""tt-$(rep a 40)" \
  "xoxe~xo""xe-1-$a32" "dapi~da""pi$(rep a 32)" "AccountKey~DefaultEndpointsProtocol=https;Account""Key=$(rep a 86)==" \
  "discord~https://discord.com/api/web""hooks/$(rep 1 18)/$(rep a 68)" \
  "discordapp~https://ptb.discordapp.com/api/v10/web""hooks/$(rep 1 19)/$(rep a 68)" \
  "PuTTY~PuTTY-User-""Key-File-3: ssh-ed25519" "after_underscore~MY_gs""k_$a32"; do
  expect "token found: ${k%%~*}" "exit=1" "$(scan "x ${k#*~}" "$S" | tail -n 1)"
  case "$(redacted "x ${k#*~}")" in *'[REDACTED]'*) ;; *) echo "FAIL harvest: not redacted: ${k%%~*}" >&2; failed=1 ;; esac
done
# A short prefix inside a word, a prefix in an ordinary name and a placeholder stay clean.
for t in "docu""ment_$a32" "xntn_$a32" "dsbp_$a32" "bgsk_$a32" "foxai-$a32" "mdapi$(rep a 32)" "mdp.pt.$a32" "shvs.$a32" \
  'the ntn_token_refresh_handler_function_name' 'an xai-powered-recommendation-system-for-users' 'call dapi_client_session_factory_builder()' \
  'sbp_update_user_profile_from_the_request_body' 'gsk_load_model_weights_from_the_local_cache' 'rubygems_api_key_for_the_release_workflow_step' \
  'AccountKey=getAccountKeyFromConfiguration()' 'AccountKey=<your-storage-account-key>' \
  'POST https://discord.com/api/webhooks/{webhook.id}/{webhook.token}' 'the PuTTY-User-Key-File header marks a .ppk file' \
  'sb_secret_key_from_environment_variable' 'dckr_pat_for_the_release_workflow' 'hvs.get_health_value_status_for_user' \
  'ATATT3_is_the_token_prefix_we_use' 'gl''rt-runner-registration-tokens-guide' 'x.pscale_''pw_rotation_schedule_for_production_db' \
  'figd_file_import_graph_definition_loader_v' 'xoxe-exchange-token-rotation-guide' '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ok' \
  'sntrys_token_environment_variable_name_for_ci'; do
  expect "stays clean: $t" "exit=0" "$(scan "$t" "$S" | tail -n 1)"
done

# `_pass` and `_pwd` name ordinary variables too: code, references and placeholders stay clean.
P="P""ASS" p="pa""ss" W="P""WD" w="pw""d"
for t in "const db_$w = process.env.DB_$W" "db_$p = os.getenv('X')" "tests_$p = result.returncode == 0" "all_$p = all(checks)" \
  "render_$p = encoder.beginRenderPass()" "render_$p: RenderPass2D" "num_$p=100000" "SCRIPT_$W=\$(pwd)" "DB_$P='\$DB_$P'" \
  "DB_$P=\${DB_$P:-}" "DB_$P=\${DB_$P:?missing}" "DB_$P=\"\$apiKeyValue\"" "DB_$P=<your-password>" "DB_$P=changeme" \
  "db_$p: process.env.DB_$P" "db_$p: \${DB_$P}" 'Basic HttpAuthentication' 'Basic TypeScriptConfiguration' \
  'class Basic AuthenticationProvider' 'curl -u "$apiUser:$apiPass" h' 'curl -u "$U:$(op read x)" h' 'curl -u "$U:${P:-x}" h' \
  "curl -u user:${p}word h" "curl -u USERNAME:${P}WORD h" "curl -u {user}:{${p}word} h" \
  'Install curl, then docker run -u 1000:1000 node:20' 'curl -Lu https://h/' 'https://h.example:443/a?x=@y' \
  'wss://h.example:8443/@x'; do
  expect "stays clean: $t" "exit=0" "$(scan "$t" "$S" | tail -n 1)"
done
pv2="S3cr3t$(rep P 2)w99"
for k in "DB_$P=$pv2" "DB_$W=\"$pv2\"" "MYSQL_$W='$pv2'" "DB_$P = $pv2" "db_$p: \"$pv2\"" "db_$w: $pv2" "DB_$P=48213957" \
  "db_$p: SuperSecret1" "DB_$P=\$ecret.$pv2" "DB_$P=\${DB_$P:-$pv2}" "curl -u admin:$pv2 h" "curl -u \"\$U:$pv2\" h" \
  "curl -u \"\$U:\${P:-$pv2}\" h" "postgres:""//u:12345/abc@h/db" "postgres:""//u:123?x@h/db" "redis:""//:1234#x@h" \
  "http:""//u:$pv2@h/"; do
  expect "still found: ${k%%[=:]*}" "exit=1" "$(scan "x $k" "$S" | tail -n 1)"
  case "$(redacted "x $k")" in *'[REDACTED]'*) ;; *) echo "FAIL harvest: not redacted: ${k%%[=:]*}" >&2; failed=1 ;; esac
done

same=$(python3 -I -B -c 'import sys
sys.path[:0] = [sys.argv[1] + "/plugin/hooks", sys.argv[1] + "/plugin/skills/brain-capture"]
import guard_core, secret_scan
p = secret_scan.pattern()
print(p.pattern == guard_core.SECRET.pattern and p.flags == guard_core.SECRET.flags)' "$R" 2>&1)
expect "same pattern and flags as guard_core.SECRET" "True" "$same"
grep -q 'AKIA' "$S" && { echo "FAIL secret_scan: secret_scan.py holds a pattern copy" >&2; failed=1; }

mkdir -p "$T/plugin/skills/brain-capture"
cp "$S" "$T/plugin/skills/brain-capture/"
expect "guard_core.py missing" "exit=2" "$(scan "$pw" "$T/plugin/skills/brain-capture/secret_scan.py")"
mkdir -p "$T/plugin/hooks"
printf 'import sys\n' > "$T/plugin/hooks/guard_core.py"
expect "guard_core.py without SECRET" "exit=2" "$(scan "$pw" "$T/plugin/skills/brain-capture/secret_scan.py")"
printf 'SECRET = re.compile(compute())\n' > "$T/plugin/hooks/guard_core.py"
expect "SECRET in another form" "exit=2" "$(scan "$pw" "$T/plugin/skills/brain-capture/secret_scan.py")"
printf 'SECRET = re.compile(r"ab"\n                    r"c\\"d", re.I)\n' > "$T/plugin/hooks/guard_core.py"
expect "split literal with a flag" "line 1: ABC\"...
exit=1" "$(scan 'x ABC"D' "$T/plugin/skills/brain-capture/secret_scan.py")"

grep -q 'skills/brain-capture/secret_scan.py' "$R/plugin/skills/brain-capture/SKILL.md" ||
  { echo "FAIL secret_scan: brain-capture does not call secret_scan.py" >&2; failed=1; }
if grep -rl 'AKIA\[' "$R/plugin/skills" >/dev/null; then
  echo "FAIL secret_scan: a skill holds a copy of the secret pattern:" >&2; grep -rl 'AKIA\[' "$R/plugin/skills" >&2; failed=1
fi
exit $failed
