#!/bin/sh
# Tests scripts/og/render.py, which renders the Open Graph cards in a local Chrome: find_browser() with a CHROME
# override and with no browser at all, the home card's headline against the <h1> and og:image:alt of site/index.html,
# and a whole run against a stub browser (no Chrome is needed).
# Run from anywhere: sh tests/og-render.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
root=$(cd "$(dirname "$0")/.." && pwd)
og="$root/scripts/og"

# check NAME GOT WANT
check() { assert_eq "og-render: $1" "$3" "$2"; }

# py SNIPPET: runs SNIPPET with render.py imported as `render`; prints what the snippet prints.
py() {
  python3 -I -c 'import sys
sys.path.insert(0, sys.argv[1])
import render
'"$1" "$og" 2>&1
}

# 1. CHROME names an executable: find_browser returns it, ahead of every other candidate.
printf '%s\n' '#!/bin/sh' 'exit 0' > "$T/chrome"
chmod +x "$T/chrome"
check "CHROME override wins" "$(CHROME="$T/chrome" py 'print(render.find_browser())')" "$T/chrome"

# 2. No browser anywhere: a message that names CHROME and a non-zero exit, not a traceback.
out=$(py 'import os, shutil
os.access = lambda *a, **k: False
shutil.which = lambda *a, **k: None
render.find_browser()'); rc=$?
check "no browser exits 1" "$rc" 1
case $out in *"og: no Chrome or Chromium found (set CHROME="*) echo "ok   og-render: no browser names CHROME" ;;
  *) echo "FAIL og-render: no browser message: $out" >&2; failed=1 ;; esac
case $out in *Traceback*) echo "FAIL og-render: no browser prints a traceback" >&2; failed=1 ;; esac

# 3. A CHROME that is not executable is skipped, not returned.
: > "$T/not-exec"
check "a non-executable CHROME is skipped" "$(CHROME="$T/not-exec" py 'import os, shutil
os.access = lambda p, m: p != "'"$T"'/not-exec" and p == "'"$T"'/chrome"
shutil.which = lambda *a, **k: None
try:
    print(render.find_browser())
except SystemExit as e:
    print("exit")')" "exit"

# 4. The home card's headline is the <h1> of site/index.html, and og:image:alt is "developer-os: <headline>".
headline=$(python3 -I -c 'import html, re, sys
page = open(sys.argv[1], encoding="utf-8").read()
h1 = re.search(r"<h1>(.*?)</h1>", page, re.S).group(1)
print(re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", "", h1))).strip())' "$root/site/index.html")
alt=$(python3 -I -c 'import html, re, sys
page = open(sys.argv[1], encoding="utf-8").read()
print(html.unescape(re.search(r"<meta property=\"og:image:alt\" content=\"([^\"]*)\"", page).group(1)))' "$root/site/index.html")
check "the home card headline is the landing <h1>" "$(py 'print(render.CARDS["home"][1])')" "$headline"
check "og:image:alt is the product name and the headline" "$alt" "developer-os: ${headline%.}"

# The skills card's lede names every group heading of the skills index.
check "the skills card names every group of the skills index" "$(py 'import re
lede = render.CARDS["skills"][2].lower()
page = open(sys.argv[1] + "/../../site/skills/index.html", encoding="utf-8").read()
groups = re.findall(r"<h2 id=\"[^\"]*\">([^<]*)</h2>", page)
assert groups, "no group heading in site/skills/index.html"
print([g for g in groups if g.lower() not in lede])')" "[]"

# 5. A whole run against a stub browser: four PNG paths, the template filled in (no {{ left), the output directory made.
cat > "$T/stub" <<'EOF'
#!/bin/sh
for a in "$@"; do
  case $a in
    --screenshot=*) dest=${a#--screenshot=} ;;
    file://*) src=${a#file://} ;;
  esac
done
cp "$src" "$dest"
EOF
chmod +x "$T/stub"
CHROME="$T/stub" python3 -I "$og/render.py" "$T/out/nested" > "$T/run.log" 2>&1
check "the stub run exits 0" "$?" 0
check "four cards are written" "$(find "$T/out/nested" -name '*.png' | wc -l | tr -d ' ')" 4
check "no placeholder is left in a card" "$(grep -l '{{' "$T"/out/nested/*.png | wc -l | tr -d ' ')" 0
check "the home card holds its headline" "$(grep -c 'Claude Code that works like a careful engineer' "$T/out/nested/home.png")" 1

# 6. A browser that fails stops the run with its name and exit status.
printf '%s\n' '#!/bin/sh' 'echo boom >&2' 'exit 7' > "$T/bad"
chmod +x "$T/bad"
out=$(CHROME="$T/bad" python3 -I "$og/render.py" "$T/out/bad" 2>&1); rc=$?
check "a failing browser exits 1" "$rc" 1
case $out in *"og: home: browser failed (exit 7): boom"*) echo "ok   og-render: a failing browser is named" ;;
  *) echo "FAIL og-render: failing browser message: $out" >&2; failed=1 ;; esac

# 7. A browser that exits 0 without writing the card does not pass off an old file as the new one.
mkdir -p "$T/out/stale"
printf 'old' > "$T/out/stale/home.png"
printf '%s\n' '#!/bin/sh' 'exit 0' > "$T/silent"
chmod +x "$T/silent"
out=$(CHROME="$T/silent" python3 -I "$og/render.py" "$T/out/stale" 2>&1); rc=$?
check "a browser that writes nothing exits 1" "$rc" 1
case $out in *"og: home: browser failed"*) echo "ok   og-render: a stale card is not taken for a new one" ;;
  *) echo "FAIL og-render: stale card message: $out" >&2; failed=1 ;; esac

# 8. A browser that hangs is killed after OG_TIMEOUT seconds; the run exits 1 naming the card, leaving no process behind.
printf '%s\n' '#!/bin/sh' 'exec sleep 30' > "$T/hang"
chmod +x "$T/hang"
start=$(date +%s)
out=$(OG_TIMEOUT=1 CHROME="$T/hang" python3 -I "$og/render.py" "$T/out/hang" 2>&1); rc=$?
elapsed=$(( $(date +%s) - start ))
check "a hanging browser exits 1" "$rc" 1
case $out in *"og: home: browser timed out"*) echo "ok   og-render: a hanging browser is named" ;;
  *) echo "FAIL og-render: timeout message: $out" >&2; failed=1 ;; esac
[ "$elapsed" -lt 10 ] && echo "ok   og-render: the timeout ends the run quickly" || { echo "FAIL og-render: the run took ${elapsed}s" >&2; failed=1; }
check "no hung browser is left" "$(pgrep -f "$T/hang" | wc -l | tr -d ' ')" 0

[ "$failed" -eq 0 ] && echo "og-render: all passed"
exit "$failed"
