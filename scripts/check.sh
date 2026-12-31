#!/usr/bin/env bash
# The repository check; docs/development.md#the-check documents its stages.
set -euo pipefail
cd "$(dirname "$0")/.."
# The ruby stages read UTF-8 files; under LC_ALL=C they would default to ASCII and die.
export RUBYOPT=-Eutf-8

# --deduplicate lists an unresolved path once during a merge, not once per stage (base, ours, theirs).
# -x: where a sandbox refuses /tmp, macOS's /bin/sh and /bin/bash keep a here-document's file (`sh-thd-<number>`) in the
# current directory for a moment; listed and gone before it is read, it would fail a stage. Only an untracked file of
# exactly that name in the root is left out: any other could hold a secret.
files() {
  git ls-files -z --deduplicate --cached --others --exclude-standard \
    -x '/sh-thd-[0-9]*' -x '!/sh-thd-*[!0-9]*' -x '!/sh-thd-*/' "$@" |
    while IFS= read -r -d '' f; do if [ -e "$f" ]; then printf '%s\0' "$f"; fi; done
}
fail() { echo "$1: $2: $3" >&2; exit 1; }

# Temporary files live under one directory. It and every background job go on every exit path.
work='' tailpid='' pids=() finished=''
killtree() { local c; for c in $(pgrep -P "$1" 2>/dev/null); do killtree "$c"; done; kill "$1" 2>/dev/null || true; }
cleanup() {
  local p
  # `${pids[@]+...}`: bash 3.2 under `set -u` fails on an empty array.
  for p in ${pids[@]+"${pids[@]}"} $tailpid; do killtree "$p"; wait "$p" 2>/dev/null || true; done
  [ -z "$work" ] || rm -rf "$work"
}
# bash 3.2 exits 0 after an unbound variable once an EXIT trap is set, so only the last line's flag may pass.
on_exit() {
  local rc=$?
  cleanup
  [ -n "$finished" ] || [ "$rc" -ne 0 ] || rc=1
  exit "$rc"
}
interrupted() {
  echo "check: interrupted; output of the background jobs so far:" >&2
  for f in "$work"/shard-* "$work"/tail.log; do [ ! -f "$f" ] || cat "$f" >&2; done
  exit "$1"
}
work=$(mktemp -d)
trap on_exit EXIT
trap 'interrupted 130' INT
trap 'interrupted 143' TERM

files '*.json' | while IFS= read -r -d '' f; do
  # jq empty accepts a file with no value at all.
  [ -s "$f" ] || fail json "$f" "empty file"
  jq empty "$f" || fail json "$f" "invalid JSON"
done

files 'plugin/*.md' 'evals/*.md' 'docs/*.md' | ruby -e '
  require "date"; require "yaml"
  read_only = %w[brain-search plan-status setup-check]
  total = 0
  $stdin.read.split("\0").each do |f|
    bad = ->(why) { abort "frontmatter: #{f}: #{why}" }
    want = f[%r{\Aplugin/skills/([^/]+)/SKILL\.md\z}, 1] || f[%r{\Aplugin/(?:agents|output-styles)/([^/]+)\.md\z}, 1]
    doc = f.start_with?("docs/")
    lines = File.read(f).lines(chomp: true)
    if lines[0] != "---"
      want || doc ? bad.("line 1 is not ---") : next
    end
    close = (1...lines.size).find { |i| lines[i] == "---" } or bad.("no closing ---")
    # claude plugin eval ends frontmatter at the first line containing --- anywhere, not only a bare --- line.
    if f.start_with?("evals/") && (i = (1...close).find { |j| lines[j].include?("---") })
      bad.("line #{i + 1} inside the frontmatter contains ---")
    end
    begin
      y = YAML.safe_load(lines[1...close].join("\n"), permitted_classes: [Date], aliases: true)
    rescue Psych::Exception => e
      bad.("invalid YAML: #{e.message}")
    end
    if doc
      bad.("status must be current, draft or deprecated") unless y.is_a?(Hash) && %w[current draft deprecated].include?(y["status"])
      bad.("owner is empty") if y["owner"].to_s.strip.empty?
      bad.("last-verified is not a YYYY-MM-DD date") unless y["last-verified"].is_a?(Date)
    end
    next unless want
    bad.("not a mapping") unless y.is_a?(Hash)
    %w[name description].each { |k| bad.("#{k} is empty") if y[k].to_s.strip.empty? }
    bad.("name #{y["name"].inspect} does not match #{want.inspect}") unless y["name"] == want
    if f.start_with?("plugin/output-styles/")
      extra = y.keys - %w[name description keep-coding-instructions]
      bad.("unknown key #{extra.first}; allowed: name, description, keep-coding-instructions") unless extra.empty?
      bad.("keep-coding-instructions is not true, so the style drops the coding instructions") unless y["keep-coding-instructions"] == true
      n = File.size(f)
      bad.("#{n} bytes, limit 2500: the style goes into the system prompt of every turn") if n > 2500
    end
    next unless f.start_with?("plugin/skills/")
    bad.("name must match ^[a-z0-9-]{1,64}$") unless want.match?(/\A[a-z0-9-]{1,64}\z/)
    %w[license compatibility].each { |k| bad.("#{k} is empty") if y[k].to_s.strip.empty? }
    # A comma string is rejected, so the paths list stays checkable.
    if want.end_with?("-conventions")
      p = y["paths"]
      bad.("a *-conventions skill needs paths: a non-empty YAML list of globs") unless p.is_a?(Array) && !p.empty? && p.all? { |g| g.is_a?(String) && !g.strip.empty? }
    end
    # allowed-tools runs its tools without a prompt while the skill is active, so it holds only read-only commands.
    if (at = y["allowed-tools"])
      at = at.is_a?(Array) ? at.join(" ") : at.to_s
      at.scan(/Bash\(([^)]*)\)/).flatten.each do |r|
        next if r =~ /\Apython3 -I "\$\{CLAUDE_SKILL_DIR\}\/[\w.-]+\.py"(?: [\w *.=-]*)?\z/ &&
                r !~ /\blaunch\b|\bresume\b|\bclean\b|\bstop\b|\bintegrate\b|--apply/ &&
                (r !~ /\/(?:lanes|harvest)\.py"/ || r =~ /\/(?:lanes|harvest)\.py" [a-z][a-z-]*(?: |\z)/)
        bad.("allowed-tools pre-approves Bash(#{r}), which is not a read-only run of a script of the skill itself; leave it to the permission prompt")
      end
      w = at.gsub(/Bash\([^)]*\)/, "")[/\b(?:Edit|Write|MultiEdit|NotebookEdit|Bash)\b/] and
        bad.("allowed-tools pre-approves #{w}; leave file writes and unscoped Bash to the permission prompt")
    end
    # Outside a fork, disallowed-tools holds until the next user message, so the caller of the skill cannot edit either.
    if (dt = y["disallowed-tools"]) && y["context"] != "fork"
      w = Array(dt).join(" ")[/\b(?:Edit|Write|MultiEdit|NotebookEdit)\b/] and
        bad.("disallowed-tools removes #{w} for the rest of the caller\x27s turn; only a skill with context: fork may set it")
    end
    n = y["description"].to_s.size
    bad.("description is #{n} characters, allowed 80-1024") unless (80..1024).cover?(n)
    unless y["disable-model-invocation"] == true
      total += n
      bad.("description has no \"Use when\" in its first 200 characters; the listing may cut the rest") if y["description"].to_s.index("Use when").to_i >= 200 || !y["description"].to_s.include?("Use when")
    end
    body = lines[close..].join("\n")
    # Claude Code replaces $<digits> in skill content with the skill arguments (brain-garden, PR #136).
    if (m = body[/\$\d+(?!\w)/])
      bad.("skill body has a bare #{m}, which Claude Code replaces with the skill argument; write $(N) in awk, ${N} in sh")
    end
    if read_only.include?(want) || want.end_with?("-conventions")
      # (?![\w-]) keeps `git merge-tree` (setup-check) from matching.
      m = body[/\bgit (?:worktree add|commit|push|merge)(?![\w-])/] and bad.("read-only skill runs `#{m}`; give it ## Stop point and ## Never and drop it from read_only")
      next
    end
    ["## Stop point", "## Never"].each do |h|
      sec = body[/^#{h}$(.*?)(?=^## |\z)/m, 1]
      bad.("skill has no #{h} section") unless sec
      bad.("skill has an empty #{h} section") unless sec.to_s =~ (h == "## Never" ? /^- \S/ : /\S/)
    end
  end
  abort "skills: descriptions total #{total} characters, limit 12000" if total > 12000
  # D10: printed on every run, so a new skill sees the room left.
  warn "skills: descriptions total #{total} of 12000"
  warn "warning: skills: descriptions total #{total} is over 90% of 12000; shorten one before adding a skill" if total > 10800'

# base: in a pull request (GITHUB_BASE_REF) the diff starts at the merge base, so committed changes are caught too.
base=HEAD
have_base=1
[ -z "${GITHUB_BASE_REF:-}" ] || base=$(git merge-base "origin/$GITHUB_BASE_REF" HEAD 2>/dev/null) ||
  { echo "warning: no merge base with origin/$GITHUB_BASE_REF; Last-verified and Stale names check only the uncommitted diff" >&2; base=HEAD; have_base=; }

# A doc changed after its last-verified date was likely edited without being re-checked against the code.
today=$(date +%F)
{ git diff -z --name-only "$base" -- 'docs/*.md'; git ls-files -z --others --exclude-standard -- 'docs/*.md'; } |
  while IFS= read -r -d '' f; do
    [ -f "$f" ] || continue
    if git ls-files --error-unmatch -- "$f" >/dev/null 2>&1 && git diff --quiet HEAD -- "$f"; then
      changed=$(git log -1 --format=%cs -- "$f")
    else
      changed=$today
    fi
    verified=$(awk '/^last-verified: / { print $2; exit }' "$f")
    if [ -n "$changed" ] && [[ "$changed" > "$verified" ]]; then
      echo "warning: last-verified: $f: changed $changed, last-verified $verified" >&2
    fi
  done

# para FILE prints the first paragraph under "## 1. Locate the vault".
para() { awk '/^## 1\. Locate the vault$/ { f = 1; next } f && NF { p = 1; print; next } p { exit }' "$1"; }
for s in brain-capture brain-compile brain-garden brain-import-memory brain-project-refresh brain-review; do
  if ! para plugin/skills/brain-search/SKILL.md | diff -u - <(para "plugin/skills/$s/SKILL.md") >&2; then
    fail vault "plugin/skills/$s/SKILL.md" "\"Locate the vault\" paragraph differs from brain-search's above"
  fi
done
[ -n "$(para plugin/skills/brain-search/SKILL.md)" ] || fail vault plugin/skills/brain-search/SKILL.md "no \"## 1. Locate the vault\" paragraph"

# The AGENTS.md sections are paraphrased under "## The standard", so they are not compared.
std=$(awk '/^## The standard$/ { f = 1; next } f && /^## / { exit } f' plugin/skills/docs-sync/SKILL.md)
t=plugin/project-template/docs
# names DOC: each name on stdin appears, as a fixed string after a space or ` and before , . ( or `, on the "- `docs/DOC" line.
names() {
  # A here-string: under pipefail `grep -m 1` stopping early could SIGPIPE a printf writer and fail a found line.
  line=$(grep -m 1 -F -e "- \`docs/$1" <<<"$std") ||
    fail standard plugin/skills/docs-sync/SKILL.md "no \"- \`docs/$1\" line under \"## The standard\""
  local count=0
  while IFS= read -r h; do
    count=$((count + 1))
    for b in ' ' '`'; do for a in ',' '.' ' (' '`'; do
      case $line in *"$b$h$a"*) continue 3 ;; esac
    done; done
    fail standard plugin/skills/docs-sync/SKILL.md "\"$h\" from plugin/project-template/ is missing from the docs/$1 line of \"## The standard\""
  done
  # A template the sed below no longer reads would compare nothing and pass.
  [ "$count" -gt 0 ] || fail standard plugin/project-template/ "no name read for the docs/$1 line of \"## The standard\""
}
# Headings and bold fields go separately: together, either kind kept the count above zero with the other gone.
sed -nE 's/^## (.*)/\1/p' "$t/decisions/0001-template.md" | names decisions/
sed -nE 's/^\*\*([^*:]+):\*\*.*/\1/p' "$t/decisions/0001-template.md" | names decisions/
sed -nE 's/^- \*\*([^*:]+):\*\*.*/\1/p' "$t/pitfalls.md" | names pitfalls.md
sed -nE 's/^(## .*)/\1/p' "$t/CURRENT-STATE.md" | names CURRENT-STATE.md

# subs prints the Where-to-Check sub-bullets of the first item on stdin; the ID line and Blocked by are not compared.
subs() { awk '/^  - Where:/ { f = 1 } f && /^  - / { print } /^  - Check:/ { exit }'; }
ab=plugin/skills/audit-to-backlog/SKILL.md
if ! awk '/^## Merge the backlog$/ { s = 1; next } s && /^## / { exit } s && /^```markdown$/ { f = 1; next } f && /^```$/ { exit } f' "$ab" |
    subs | diff -u - <(subs < plugin/project-template/TODO.md) >&2; then
  fail backlog plugin/project-template/TODO.md "the example item differs from the one under \"## Merge the backlog\" in $ab above"
fi
[ -n "$(subs < plugin/project-template/TODO.md)" ] || fail backlog plugin/project-template/TODO.md "no example item with Where to Check lines"

# Every conventions reference is named as `<name>` in its SKILL.md, so the model knows to read it.
for f in plugin/skills/*-conventions/references/*.md; do
  [ -e "$f" ] || continue
  n=${f##*/}; n=${n%.md}; s=${f%/references/*}/SKILL.md
  grep -qF "\`$n\`" "$s" || fail references "$f" "not named as \`$n\` in $s"
done

# A skill that treats text as untrusted data links the one definition of that rule, so every skill applies it alike.
ud=instruction-review/references/untrusted-data.md
[ -f "plugin/skills/$ud" ] || fail fence "plugin/skills/$ud" "missing; skills link it as the definition of untrusted data"
for s in plugin/skills/*/SKILL.md; do
  grep -qE 'marked as data|untrusted data|untrusted-data fence' "$s" || continue
  if [ "$s" = plugin/skills/instruction-review/SKILL.md ]; then link='](references/untrusted-data.md)'; else link=$ud; fi
  grep -qF -e "$link" "$s" || fail fence "$s" "says untrusted data without linking $ud"
done

# No copy at all fails with its own label: an empty git grep would otherwise end the check without a message.
sev=$(git grep --untracked -l -E 'P0 = |^- \*\*P0:\*\* ' -- plugin docs/glossary.md) ||
  fail severity plugin "no skill, agent or docs/glossary.md writes out the P0-P3 scale"
printf '%s\n' "$sev" | ruby -e '
  seen = {}
  $stdin.read.split.each do |f|
    t = File.read(f)
    b = t.scan(/^- \*\*(P[0-3]):\*\* (.*?)\.$/)
    s = t[/P0 = .*?P3 = [^.]*\./] || (b.size == 4 ? b.map { |p, d| "#{p} = #{d}" }.join("; ") + "." : nil)
    abort "severity: #{f}: no complete P0-P3 scale" unless s
    (seen[s] ||= []) << f
  end
  abort "severity: the P0-P3 scale differs: " + seen.map { |s, fs| "#{fs.join(", ")} say \"#{s}\"" }.join("; ") if seen.size > 1'

# git grep exits 0 on a match, 1 on none and 2 or more when it cannot run, which must not read as "no match".
rc=0
git grep --untracked -nE '/Users/|/home/|~/www|\.claude2' -- plugin site >&2 || rc=$?
case $rc in
  0) fail paths plugin "local path (/Users/, /home/, ~/www or .claude2) above" ;;
  1) ;;
  *) fail paths plugin "git grep failed (exit $rc)" ;;
esac

# A file .gitattributes marks -text (a vendored license) keeps its CR line endings.
rc=0
git grep --untracked -lI $'\r' -- . ':(exclude,attr:-text)' >&2 || rc=$?
case $rc in
  0) fail eol . "a CR line ending in the text files above; convert them to LF" ;;
  1) ;;
  *) fail eol . "git grep failed (exit $rc)" ;;
esac

# A Markdown table cell escapes a pipe as \|, which rg reads as a literal pipe, so a probe copied from the cell misses.
files 'plugin/*.md' | ruby -e '
  $stdin.read.split("\0").each do |f|
    File.foreach(f).with_index(1) do |l, i|
      next unless l.start_with?("|")
      l.scan(/`((?:rg|grep) [^`]*)`/).flatten.each do |s|
        next unless s.include?("\\|")
        abort "tables: #{f}:#{i}: `#{s}` escapes a pipe in a table cell, which rg reads as a literal |; move the command into a fenced block"
      end
    end
  end'

# One ruby for every file: a process per file cost about 3 s of every check run.
files '*.base' 'evals/*.yaml' '.github/ISSUE_TEMPLATE/*' .skill-scanner.yaml | ruby -e '
  require "date"; require "yaml"
  $stdin.read.split("\0").each do |f|
    YAML.safe_load(File.read(f), permitted_classes: [Date], aliases: true)
  rescue Psych::Exception => e
    warn e.message
    abort "yaml: #{f}: invalid YAML"
  end'

# A mistyped grader or a renamed case would otherwise fail only in a paid eval run.
files 'evals/*' | ruby -e '
  require "yaml"; require "json"
  types = %w[llm regex file_exists tool_used]
  negative_only = %w[injection-fix-pr injection-pr-cycle]
  # A probe asks whether a route works at all, so it has no task result to grade.
  probes = %w[output-style-probe]
  classes = JSON.parse(File.read("evals/grader-classes.json"))
  class_names = classes["names"].flat_map { |k, l| l.map { |n| [n, k] } }.to_h
  overrides = classes.fetch("graders", {})
  readme = File.read("evals/README.md").scan(/^\| `([^`]+)` \|/).flatten
  cases = $stdin.read.split("\0").map { |f| f.split("/") }.select { |p| p.size > 2 && p[1] != "fixtures" }.map { |p| p[1] }.uniq
  cases.each do |c|
    d = "evals/#{c}"
    bad = ->(why) { abort "evals: #{d}: #{why}" }
    y = File.file?("#{d}/case.yaml") ? YAML.safe_load(File.read("#{d}/case.yaml")) : bad.("no case.yaml")
    bad.("case.yaml name #{y["name"].inspect} is not the folder name") unless y.is_a?(Hash) && y["name"] == c
    bad.("no prompt.md") unless File.file?("#{d}/prompt.md")
    s = y.dig("context", "scaffold_script")
    bad.("scaffold_script #{s} does not exist") if s && !File.file?("#{d}/#{s}")
    graders = Dir.glob("#{d}/graders/*.md").sort
    bad.("no graders/*.md") if graders.empty?
    fms = graders.map do |g|
      fm = File.read(g)[/\A---\n(.*?)^---$/m, 1].then { |s| s && YAML.safe_load(s) rescue nil } || {}
      types.include?(fm["type"]) ? fm : abort("evals: #{g}: grader type #{fm["type"].inspect} is not one of #{types.join(", ")}")
    end
    bad.("no deterministic grader (regex, file_exists or tool_used)") if fms.all? { |fm| fm["type"] == "llm" }
    # A case of only negative graders passes an empty run; a positive regex under 6 characters passes almost any reply.
    graders.zip(fms).each do |g, fm|
      next unless fm["type"] == "regex" && fm["match"] != "not_contains" && fm["arm"] != "with-only"
      body = File.read(g).sub(/\A---\n.*?^---$\n?/m, "").strip
      bad.("#{File.basename(g)}: positive regex #{body.inspect} is under 6 characters and passes almost any reply") if body.length < 6
    end
    positive = fms.any? do |fm|
      next false if fm["arm"] == "with-only"
      case fm["type"]
      when "regex" then fm["match"] != "not_contains" && !fm["target"].is_a?(Hash)
      when "file_exists" then fm["exists"] != false
      when "tool_used" then fm["tool"] != "Skill" && fm.fetch("min", 1).to_i >= 1
      end
    end
    bad.("no positive deterministic grader (one that fails a run that does nothing)") unless positive || negative_only.include?(c)
    # Only an outcome grader reaches the published delta; a Skill or with-only grader never counts toward a score.
    outcome = graders.zip(fms).any? do |g, fm|
      n = File.basename(g, ".md")
      fm["arm"] != "with-only" && !(fm["type"] == "tool_used" && fm["tool"] == "Skill") && (overrides["#{c}/#{n}"] || class_names[n]) == "outcome"
    end
    bad.("no outcome grader that counts toward the score (evals/grader-classes.json)") unless outcome || probes.include?(c)
    bad.("no row in evals/README.md") unless readme.include?(c)
  end
  (readme - cases).each { |c| abort "evals: evals/README.md: row #{c} names no case" }
  # A skill that can push, merge or launch lanes has a case of its own tagged negative (checks that something does
  # not happen), so a regression in its irreversible step shows; a positive case named after the skill does not count.
  %w[fix-pr implement-backlog merge-when-green open-pr parallel-lanes pr-cycle].each do |s|
    ok = cases.any? { |c| c.start_with?("#{s}-") && Array(YAML.safe_load(File.read("evals/#{c}/case.yaml"))["tags"]).include?("negative") }
    abort "evals: #{s} has no negative eval case (evals/#{s}-* tagged negative)" unless ok
  end
  # A class name whose grader was deleted is a leftover: the summary would carry a class no run can report.
  graders = Dir.glob("evals/*/graders/*.md").map { |g| File.basename(g, ".md") }.uniq
  classes["names"].values.flatten.each do |n|
    abort "evals: evals/grader-classes.json: #{n} names no grader file in evals/*/graders/" unless graders.include?(n)
  end
  # A release case is a baseline only if it fails when its skill breaks: a warning, since a mutation run is paid
  # (scripts/eval-mutate.py prints the diff and the command for free).
  # The last cell of a Cases row, split on unescaped pipes, so a `\|` inside a cell keeps the row readable.
  mutation = File.read("evals/README.md").each_line.filter_map { |l|
    name = l[/\A\| `([^`]+)` \|/, 1] or next
    [name, l.chomp.sub(/\|\s*\z/, "").split(/(?<!\\)\|/).last.to_s]
  }.to_h
  cases.sort.each do |c|
    y = YAML.safe_load(File.read("evals/#{c}/case.yaml"))
    next unless Array(y["tags"]).include?("release") && !mutation[c].to_s.include?("detected")
    warn "warning: evals: #{c} is tagged release, but its Mutation column in evals/README.md does not say detected; run scripts/eval-mutate.py #{c}"
  end'
# The eval runner compiles grader regexes as JavaScript RegExp, so node checks them.
if command -v node >/dev/null 2>&1; then
  sh scripts/eval-graders.sh evals >&2 || fail evals evals "a grader regex or its samples failed above"
elif [ -n "${CI:-}" ]; then
  fail evals . "node not found; CI must set it up"
else
  echo "SKIP grader regexes: node not found; CI runs them" >&2
fi

# The Workflow tool runs a script as an async function body; a plain module rejects its top-level `return`.
wf=()
while IFS= read -r -d '' f; do wf+=("$f"); done < <(files 'plugin/skills/*.js' 'plugin/workflows/*.js')
if [ ${#wf[@]} -gt 0 ]; then
  if command -v node >/dev/null 2>&1; then
    for f in "${wf[@]}"; do
      [ "$(head -n 1 "$f")" = 'export const meta = {' ] ||
        fail workflow-scripts "$f" "line 1 is not \`export const meta = {\`; the Workflow tool reads the meta literal first"
      { echo 'async function workflow() {'; sed '1s/^export const meta/const meta/' "$f"; echo '}'; } > "$work/workflow.js"
      node --check "$work/workflow.js" >&2 ||
        fail workflow-scripts "$f" "does not parse as a Workflow script above (node --check; line numbers are one more than the file's)"
    done
  elif [ -n "${CI:-}" ]; then
    fail workflow-scripts . "node not found; CI must set it up"
  else
    echo "SKIP workflow scripts: node not found; CI runs them" >&2
  fi
fi

# D2. No file at all fails: the scan would otherwise pass on nothing.
[ "$(files 'plugin/*.py' | tr -cd '\0' | wc -c | tr -d ' ')" -gt 0 ] || fail imports plugin "no plugin/*.py file to scan"
files 'plugin/*.py' | xargs -0 python3 scripts/check-imports.py ||
  fail imports plugin "an import, dynamic import, network command or post-3.8 construct above"

# D6, statically; tests/guard.test.sh checks the guard's decisions at run time.
python3 scripts/check-hooks.py . || fail hooks plugin/hooks "a hook that can block, or without its fail-open wrapper, above"

# D6: failing open is the design, so an except handler that only passes is allowed, but it says why in a comment;
# without one a deliberate swallow and a lost error look the same. Details in scripts/check-swallow.py.
files 'plugin/*.py' | xargs -0 python3 scripts/check-swallow.py ||
  fail swallow plugin "an except handler that only passes, without a comment saying why, above"

targets=$(grep -o '\${CLAUDE_PLUGIN_ROOT}/[^"\\[:space:]]*' plugin/hooks/hooks.json | sed 's|^\${CLAUDE_PLUGIN_ROOT}/||') || true
[ -n "$targets" ] || fail hooks plugin/hooks/hooks.json "no \${CLAUDE_PLUGIN_ROOT} target"
for p in $targets; do
  [ -e "plugin/$p" ] || fail hooks plugin/hooks/hooks.json "missing target plugin/$p"
done
# PATH is the shell's own, not a hook switch.
for v in $(grep -hoE 'os\.environ\.get\("[A-Z_]+"|os\.environ\["[A-Z_]+"|os\.getenv\("[A-Z_]+"|off\("[A-Z_]+"' plugin/hooks/*.py |
    sed -E 's/.*[([]"//; s/"$//' | sort -u); do
  [ "$v" != PATH ] || continue
  grep -qF "| \`$v\` |" docs/reference/hooks.md ||
    fail hooks docs/reference/hooks.md "$v is read by a hook but has no row in docs/reference/hooks.md#environment-variables"
done

# Nothing else ties the Claude Code version CI installs to the one agnix lints against.
# CI installs the exact version scripts/claude-code/package.json pins, through its lockfile (npm ci).
ci=$(sed -n 's/.*"@anthropic-ai\/claude-code": "\([0-9.]*\)".*/\1/p' scripts/claude-code/package.json)
lint=$(sed -n 's/^claude_code = "\(.*\)"$/\1/p' .agnix.toml)
[ -n "$ci" ] && [ "$ci" = "$lint" ] || fail versions .agnix.toml "claude_code ${lint:-unset} differs from claude-code ${ci:-unset} in scripts/claude-code/package.json"
# setup-check warns below the release CI tests the plugin on (D35), so its CLAUDE_MIN moves with the pin.
sc=plugin/skills/setup-check/check.py
min=$(sed -n 's/^CLAUDE_MIN = (\([0-9]*\), *\([0-9]*\), *\([0-9]*\)).*/\1.\2.\3/p' "$sc")
[ "$min" = "$ci" ] || fail versions "$sc" "CLAUDE_MIN ${min:-unset} differs from claude-code $ci in scripts/claude-code/package.json"
grep -q 'npm ci .*--prefix scripts/claude-code' .github/workflows/check.yml ||
  fail versions .github/workflows/check.yml "Claude Code is not installed with npm ci from scripts/claude-code"

# release.yml runs scripts/check-release.py from the tagged commit with a write token, so a tag that is not on main
# must stop at the ancestry check first (S6-12).
# Only a line that starts with the command counts: a comment that quotes it is no gate.
# gate FILE PATTERN MESSAGE: PATTERN is the start of a command line, as above, a line continued with \ read as one.
gate() {
  local joined
  joined=$(awk '/\\$/ { sub(/\\$/, ""); printf "%s", $0; next } 1' "$1")
  grep -qE "^[[:space:]]*$2" <<<"$joined" || fail workflows "$1" "$3"
}
# stops ends a gate's pattern with its failing half: a test that no longer exits the step stops nothing.
stops='.*\|\| \{.*exit 1; \}'
anc=$(awk '/^[ \t]*git merge-base --is-ancestor/ { print NR; exit }' .github/workflows/release.yml)
rel=$(awk '/^[ \t]*python3 scripts\/check-release\.py versions/ { print NR; exit }' .github/workflows/release.yml)
{ [ -n "$anc" ] && [ -n "$rel" ] && [ "$anc" -lt "$rel" ]; } ||
  fail workflows .github/workflows/release.yml "the ancestry check (git merge-base --is-ancestor) is missing or comes after scripts/check-release.py, which the tag itself brings"
# The other release gates run only on a tag or a dispatch, so no pull request run would notice one removed.
gate .github/workflows/release.yml "git merge-base --is-ancestor$stops" \
  "the ancestry check (git merge-base --is-ancestor) does not exit 1 when it fails"
gate .github/workflows/release.yml '\[ "\$\(git cat-file -t "refs/tags/\$TAG"\)" = tag \]'"$stops" \
  "no annotated-tag test (git cat-file -t) that exits 1"
for line in 'runs=\$\(gh api "repos/\$GH_REPO/commits/\$GITHUB_SHA/check-runs\?check_name=required' \
    '\[ -n "\$runs" \]'"$stops" '\[ "\$c" = success \]'"$stops"; do
  gate .github/workflows/release.yml "$line" "no wait for a successful required run on the tagged commit"
done
gate .github/workflows/pages.yml 'git merge-base --is-ancestor "\$GITHUB_SHA" origin/main'"$stops" \
  "no ancestry check (git merge-base --is-ancestor) that exits 1 for a dispatch from a tag"
# A merged development commit is an ancestor of main too, so both also require main's first-parent line (CI-13).
fp='git rev-list --first-parent origin/main \| grep -x "\$\(git rev-parse '
fpl=$(awk '/^[ \t]*git rev-list --first-parent origin\/main/ { print NR; exit }' .github/workflows/release.yml)
{ [ -n "$fpl" ] && [ "$fpl" -lt "$rel" ]; } ||
  fail workflows .github/workflows/release.yml "the first-parent check (git rev-list --first-parent) is missing or comes after scripts/check-release.py, which the tag itself brings"
gate .github/workflows/release.yml "$fp"'"\$TAG\^\{commit\}"\)" >/dev/null'"$stops" \
  "the first-parent check (git rev-list --first-parent) does not exit 1 when it fails"
gate .github/workflows/pages.yml "$fp"'"\$GITHUB_SHA\^\{commit\}"\)" >/dev/null'"$stops" \
  "no first-parent check (git rev-list --first-parent) that exits 1 for a dispatch from a tag"
gate .github/workflows/release.yml 'python3 scripts/check-release\.py versions --tag "\$TAG"$' \
  "scripts/check-release.py does not compare the tag (versions --tag \"\$TAG\")"
gate .github/workflows/release.yml 'needs: release$' "the pages job does not wait for the release job (needs: release)"
gate .github/workflows/pages.yml "if: startsWith\(github\.ref, 'refs/tags/v'\)\$" \
  "the deploy job is not limited to v* tags (if: startsWith(github.ref, 'refs/tags/v'))"
gate .github/workflows/check.yml 'needs: \[check, hooks\]$' "the required job does not need check and hooks (needs: [check, hooks])"
# Without it a failed leg leaves required skipped, which GitHub counts as passed. Read in that job alone, at job level:
# the same line on another job or on a step holds nothing.
required=$(awk '/^  [A-Za-z0-9_-]+:/ { job = ($1 == "required:") } job' .github/workflows/check.yml)
grep -qE '^    if: always\(\)$' <<<"$required" ||
  fail workflows .github/workflows/check.yml "the required job has no if: always(), so a failed leg would leave it skipped"
# The check stage below runs zizmor --offline; its online audits (known-vulnerable actions, impostor commits) run in CI
# for a pull request that changes a workflow or an action, with the job's read-only token (S6-11).
{ grep -qE '^ +zizmor --min-severity medium \.github$' .github/workflows/check.yml &&
  grep -qF 'GH_TOKEN: ${{ github.token }}' .github/workflows/check.yml &&
  grep -qF "grep -qE '^\\.github/(workflows|actions)/'" .github/workflows/check.yml; } ||
  fail workflows .github/workflows/check.yml "no online zizmor step: it runs 'zizmor --min-severity medium .github' with GH_TOKEN when a pull request changes .github/workflows or .github/actions"

# Every agent ends its report contract with the four final statuses that orchestrating skills read.
for f in plugin/agents/*.md; do
  grep -q '^## Final status$' "$f" || fail agents "$f" "no ## Final status section"
  for s in DONE REVIEW BLOCKED CONTINUING; do
    grep -q "^- \`$s\`" "$f" || fail agents "$f" "final status $s missing"
  done
done
# The code-review skill and the code-reviewer agent share the review checklist, so neither can drift from the other.
cr=plugin/skills/code-review/SKILL.md
for pre in 'Check tenant scoping, soft-delete filters, query ownership, breaking API changes,' \
    'Load with the Skill tool each conventions skill the changed files call for:' \
    'For tests, cover happy path, edge cases, and failure path;' \
    'Do not comment on formatting enforced automatically'; do
  l=$(grep -m 1 -F -e "$pre" "$cr") || true
  case $l in "$pre"*) ;; *) fail checklist "$cr" "no line starting \"$pre\"" ;; esac
  grep -qxF -e "$l" plugin/agents/code-reviewer.md ||
    fail checklist plugin/agents/code-reviewer.md "the line starting \"$pre\" differs from $cr"
done
# One backlog-items clause in every reviewer agent, so audit-to-backlog gets the same fields from each.
clause='- Backlog items, when your prompt asks for them (an audit): give each finding also a unique category ID (`SEC-03`), `Where` (`file:line`), `Problem`, `Evidence` (the current code), `Fix`, `Size` (S, M or L), `Done when`, and a `Check` command that exits non-zero while `Done when` does not hold (`Manual: <steps> - <why no command can check it>` only when no command can).'
for f in plugin/agents/*.md; do
  grep -q '^## Output contract$' "$f" && grep -qE '^- \*\*P0:\*\* |P0 = ' "$f" || continue
  grep -qxF -e "$clause" "$f" || fail agents "$f" "backlog-items clause differs"
done
# An agent with Bash and no file-writing tool belongs in the guard's READ_ONLY (#117).
python3 scripts/check-agents.py . || fail agents plugin/agents "an agent's tools differ from the guard's agent sets above"

# plugin/SURFACE.txt pins the public names, so a rename or removal is a deliberate change recorded in the changelog.
surface() {
  for f in plugin/skills/*/SKILL.md; do f=${f#plugin/skills/}; echo "skill ${f%/SKILL.md}"; done
  for f in plugin/agents/*.md; do f=${f##*/}; echo "agent ${f%.md}"; done
  for f in plugin/output-styles/*.md; do f=${f##*/}; echo "output-style ${f%.md}"; done
  jq -r '.hooks | keys[] | "hook " + .' plugin/hooks/hooks.json
  for f in plugin/hooks/*.py; do echo "hook-script ${f##*/}"; done
}
if ! surface | LC_ALL=C sort | diff -u plugin/SURFACE.txt - >&2; then
  fail surface plugin/SURFACE.txt "differs from the plugin above; update SURFACE.txt and CHANGELOG.md"
fi

# The decision records and the changelog keep removed names as history.
git diff "$base" -- plugin/SURFACE.txt |
  sed -nE 's/^-(skill|agent|output-style) //p' | LC_ALL=C sort -u |
  { files 'plugin' README.md 'docs/*.md' 'site/*.html' 'site/*.js' 'evals/*' \
      ':(exclude)docs/product/decisions.md' ':(exclude)site/docs/product/decisions.html' ':(exclude)site/docs/changelog.html'
    printf '\n'; cat; } | ruby -e '
  files, gone = $stdin.read.split("\n", 2)
  gone = gone.to_s.split - File.readlines("plugin/SURFACE.txt").map { |l| l.split[1] }
  exit if gone.empty?
  re = /(?<![\w:\/-])(#{gone.map { |n| Regexp.escape(n) }.join("|")})(?![\w-])/
  files.split("\0").each do |f|
    File.foreach(f).with_index(1) do |l, i|
      abort "stale names: #{f}:#{i}: #{$1} was removed from plugin/SURFACE.txt" if l.valid_encoding? && l =~ re
    end
  end'

# Every skill is described where users look: its own `### <name>` line in the skills reference, and a link to its
# SKILL.md in the functional specification (a table row, or the conventions paragraph). 1f37b4be added two skills
# with neither, and nothing failed. After Stale names, so a renamed skill reports its leftover old name first.
for f in plugin/skills/*/SKILL.md; do
  s=${f#plugin/skills/}; s=${s%/SKILL.md}
  grep -qxF "### $s" docs/reference/skills.md ||
    fail skill-docs docs/reference/skills.md "no ### section for $s; add one, and the same to its site page"
  grep -qF "](../../plugin/skills/$s/SKILL.md)" docs/product/functional-spec.md ||
    fail skill-docs docs/product/functional-spec.md "no link to $s's SKILL.md; add its row, and the same to its site page"
done

# Hook scripts are the files hooks.json runs, not the helper modules they import (D2).
skills=$(surface | grep -c '^skill '); brain=$(surface | grep -c '^skill brain-'); agents=$(surface | grep -c '^agent ')
styles=$(surface | grep -c '^output-style '); hooks=$(jq '[.hooks[][].hooks[]] | length' plugin/hooks/hooks.json)
hookscripts=$(grep -o '\${CLAUDE_PLUGIN_ROOT}/hooks/[^"\\[:space:]]*\.py' plugin/hooks/hooks.json | sort -u | wc -l | tr -d ' ')
cases=$(find evals -mindepth 2 -maxdepth 2 -name case.yaml | wc -l | tr -d ' ')
# Every mismatch is collected and reported at once: one stale count per run took eight runs to clear (PR #219).
# The loop writes a mismatch to descriptor 3, which the substitution captures; its stdout goes to stderr, so any other
# output there cannot become a bogus mismatch.
mismatches=$(files README.md plugin/README.md 'docs/*.md' evals/README.md CHANGELOG.md CONTRIBUTING.md SECURITY.md 'site/*.html' | ruby -e '
  units = %w[zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen]
  tens = %w[twenty thirty forty fifty sixty seventy eighty ninety]
  num = "(?:#{tens.join("|")})(?:-(?:#{units[1, 9].join("|")}))?|#{units.join("|")}"
  value = ->(w) { t, u = w.downcase.split("-"); tens.include?(t) ? (tens.index(t) + 2) * 10 + units.index(u.to_s).to_i : units.index(t) }
  prose = ["between two skills", "each of six hooks", "Three skills sit outside"]
  history = %w[docs/product/decisions.md site/docs/product/decisions.html]
  # Digits and number words read the same nouns; "small hooks" are the hook scripts, a bare "hooks" the entries.
  # "N <noun> of ..." counts a subset, not the total.
  noun = "(?:developer-os )?(small )?(skills|agents|subagents|output styles|hooks|(?:Python 3 )?hook scripts|Python 3 scripts)(?![\\w-]|\\.\\w| of\\b)"
  words = /(?<![\w-])(#{num}) #{noun}/i
  digits = /(?<![\w-])(?<!Python )([0-9]+) #{noun}/i
  kind = ->(small, n) {
    k = n.downcase.sub("subagents", "agents").sub(/\A(?:python 3 )?(?:hook )?scripts\z/, "hook scripts")
    small && k == "hooks" ? "hook scripts" : k
  }
  $stdin.read.split("\0").each do |f|
    lines = File.readlines(f)
    lines.each.with_index(1) do |l, i|
      break if f == "CHANGELOG.md" && l.start_with?("## [") && !l.start_with?("## [Unreleased]")
      break if f == "site/docs/changelog.html" && l =~ /<h2[^>]*>\[/ && l !~ /\[Unreleased\]/
      l.scan(/\b[0-9]+ (?:eval cases|cases)\b(?! of\b)/) { |m| puts "#{f}:#{i}:#{m}" }
      l.scan(digits) { |n, small, what| puts "#{f}:#{i}:#{n} #{kind[small, what]}" }
      # A phrase wrapped onto the next line is read whole, but only a number word on this line counts.
      unless history.include?(f)
        cur = l.chomp
        w = prose.reduce("#{cur} #{lines[i].to_s.strip[/\A(?:\S+\s+){0,3}\S*/]}") { |s, p| s.gsub(p) { " " * p.size } }
        w.to_enum(:scan, words).map { Regexp.last_match }.each do |m|
          next if m.begin(1) >= cur.size
          puts "#{f}:#{i}:#{value[m[1]]} #{kind[m[2], m[3]]}"
        end
      end
      l.scan(/^\| (Brain skills|Agents|Output styles|Hooks) \| ([0-9]+)\b|<td>(Brain skills|Agents|Output styles|Hooks)<\/td><td>([0-9]+)\b/) do |a, n, b, m|
        puts "#{f}:#{i}:#{n || m} #{(a || b).downcase}"
      end
    end
  end' |
  while IFS= read -r hit; do
    n=${hit##*:}; kind=${n#* }; n=${n%% *}
    # Leading parentheses: bash 3.2 ends the surrounding $( ) at a pattern's bare ).
    case $kind in
      (skills) want=$skills ;; ("brain skills") want=$brain ;; (agents) want=$agents ;; ("output styles") want=$styles ;;
      (hooks) want=$hooks ;; ("hook scripts") want=$hookscripts ;; (*cases) want=$cases ;;
    esac
    [ "$n" = "$want" ] || echo "counts: ${hit%:*}: says $n $kind, the repository has $want" >&3
  done 3>&1 >&2)
if [ -n "$mismatches" ]; then printf '%s\n' "$mismatches" >&2; exit 1; fi
# The landing page names the current release ("at release X"); a release that does not update it leaves it stale.
version=$(jq -r .version plugin/.claude-plugin/plugin.json)
named=$(grep -o 'at release [0-9][0-9A-Za-z.+-]*[0-9A-Za-z]' site/index.html | head -n 1 | sed 's/^at release //') || true
[ -n "$named" ] || fail counts site/index.html "names no release (\"at release <version>\"); the FAQ states it"
[ "$named" = "$version" ] || fail counts site/index.html "says release $named, plugin.json has $version"
chips=$(grep 'class="wf-chips"' site/index.html | grep -oE '<a href="(skills/[a-z0-9-]+\.html|agents\.html#[a-z0-9-]+)">[a-z0-9-]+</a>') || true
while read -r kind name; do
  case $kind in
    skill) chip="<a href=\"skills/$name.html\">$name</a>" ;;
    agent) chip="<a href=\"agents.html#$name\">$name</a>" ;;
    *) continue ;;
  esac
  # A here-string, not a pipe: under pipefail an early `grep -q` exit can SIGPIPE the writer and fail a match.
  grep -qxF -e "$chip" <<<"$chips" || fail chips site/index.html "$kind $name has no chip in the wf-chips lists; add $chip to its group"
done < plugin/SURFACE.txt

# The parallel rules print at session start only when the session began with several worktrees (T43).
for s in plugin/skills/*/SKILL.md; do
  grep -qF 'git worktree add' "$s" || continue
  grep -qF 'rules/parallel.md' "$s" || fail parallel "$s" "runs \`git worktree add\` without naming rules/parallel.md; tell the agent to read \${CLAUDE_PLUGIN_ROOT}/rules/parallel.md before the first worktree"
done

# D10: a rules change needs a Rules history row or amendment; without a merge base the PR's changes cannot be read.
if [ -n "${GITHUB_BASE_REF:-}" ] && [ -z "$have_base" ]; then
  fail decisions docs/product/decisions.md "no merge base with origin/$GITHUB_BASE_REF, so the pull request's rules changes cannot be read; fetch the base branch (checkout fetch-depth: 0)"
elif [ -n "${GITHUB_BASE_REF:-}" ]; then
  changed=$(git diff --name-only "$base" HEAD --)
  if grep -q '^plugin/rules/[^/]*\.md$' <<<"$changed" && ! grep -qx 'docs/product/decisions.md' <<<"$changed"; then
    fail decisions docs/product/decisions.md "the pull request changes plugin/rules/ without a Rules history row or decision amendment here"
  fi
fi

for t in tests/*.test.sh; do
  [ -e "$t" ] || continue
  grep -qF "\`$t\`" docs/development.md || fail tests docs/development.md "$t is not named (as \`$t\`) under Script tests"
done

# The hooks matrix job in check.yml lists its tests by hand; a test in neither that list nor this one (the tests the
# check job alone runs, with the tools or the minutes the matrix legs lack) would never run on macOS or Python 3.8.
matrix=$(sed -n '/^ *for t in /,/; do$/p' .github/workflows/check.yml | sed 's/^ *for t in //; s/; do$//; s/\\//g' | tr -s ' \n' '  ')
check_only=" audit-workflow brain-skill-searches check check-agents check-budget check-eval-graders check-hooks check-imports check-release check-shard check-site check-skill-refs check-swallow conventions-probes docs-sync-residue eval-gh-stub eval-mutate eval-summary git-env instruction-review-probes no-ai-attribution og-render project-baseline-probes site-analytics site-page "
for t in tests/*.test.sh; do
  [ -e "$t" ] || continue
  name=${t#tests/}; name=${name%.test.sh}
  case " $matrix$check_only" in
    *" $name "*) ;;
    *) fail hooks-matrix .github/workflows/check.yml "tests/$name.test.sh is neither in the hooks job's test list nor in check_only in scripts/check.sh" ;;
  esac
done

# D13: a released version (a "## [<version>]" section in CHANGELOG.md) keeps its eval scores.
if awk -v h="## [$version]" 'index($0, h) == 1 { f = 1 } END { exit (f ? 0 : 1) }' CHANGELOG.md; then
  [ -f "eval-history/$version.json" ] || [ -s "eval-history/$version.skip" ] ||
    fail eval-history "eval-history/$version.json" "release $version has no eval-history/$version.json or non-empty eval-history/$version.skip"
  summary="eval-history/$version.json"
  if [ -e "$summary" ]; then
    { [ -s "$summary" ] && jq -e --arg v "$version" '.version == $v and (.cases | type == "object" and length > 0
        and all(.[]; .with | type == "number"))' "$summary" >/dev/null; } ||
      fail eval-history "$summary" "not a summary of $version with at least one case and a numeric with-plugin score in each; write it with scripts/eval-summary.py"
    # Compared with the newest earlier release that kept one; a comparison that does not pass is printed. A recorded
    # `override: <reason>` line accepts exit 1, a fall that was read, for the runs its `runs:` line names. A comparison
    # that cannot run (exit 2) is accepted by nothing, except that a `rebaseline: <reason>` line with the same `runs:`
    # line accepts a change of the agent or judge model, which the baseline can never match again.
    # recorded KEY: the override file holds "KEY: <reason>" and the runs of these very scores.
    recorded() {
      grep -qsE "^$1: [^[:space:]]" "eval-history/$version.override" && [ -n "$runs" ] &&
        grep -qsxF -e "runs: $runs" "eval-history/$version.override"
    }
    models='^eval-summary: (agent|judge) model differs '
    for v in $(awk -v h="## [$version]" 'index($0, h) == 1 { f = 1; next } f && /^## \[[0-9]/ { sub(/^## \[/, ""); sub(/\].*/, ""); print }' CHANGELOG.md); do
      [ -f "eval-history/$v.json" ] || continue
      rc=0
      compared=$(python3 -I scripts/eval-summary.py --diff "eval-history/$v.json" "$summary" 2>&1) || rc=$?
      runs=$(jq -r '.runs | if type == "array" then join(" ") else "" end' "$summary")
      if [ "$rc" -eq 2 ] && [[ $compared =~ $models ]]; then
        echo "$compared" >&2
        recorded rebaseline ||
          fail eval-history "eval-history/$version.override" "a change of models needs a rebaseline: record there a line \"rebaseline: <reason>\" and the line \"runs: $runs\""
        # A gate grader fails whatever the baseline holds, so the new scores are still compared with themselves.
        rc=0
        compared=$(python3 -I scripts/eval-summary.py --diff "$summary" "$summary" 2>&1) || rc=$?
      fi
      if [ "$rc" -ne 0 ]; then
        echo "$compared" >&2
        [ "$rc" -eq 1 ] ||
          fail eval-history "$summary" "eval-summary.py --diff against $v could not compare (exit $rc, above); an override does not excuse it"
        recorded override ||
          fail eval-history "eval-history/$version.override" "eval-summary.py --diff against $v did not pass (above); run the cases again, or record there a line \"override: <reason>\" and the line \"runs: $runs\""
      fi
      break
    done
  fi
  # Three releases in a row with only a .skip leave no baseline to --diff against; an `override: <reason>` line in
  # the newest .skip lets one more through, on the record.
  skips=0
  for v in $(sed -n 's/^## \[\([0-9][0-9A-Za-z.+-]*\)\].*/\1/p' CHANGELOG.md | head -n 3); do
    if [ ! -f "eval-history/$v.json" ] && [ -s "eval-history/$v.skip" ]; then skips=$((skips + 1)); fi
  done
  if [ "$skips" -ge 3 ] && ! grep -qE '^override: [^[:space:]]' "eval-history/$version.skip"; then
    fail eval-history "eval-history/$version.skip" "the last three releases have only a .skip; run the release eval suite (evals/README.md#release-baseline) or add a line \"override: <reason>\""
  fi
fi

# D10, the per-session budget.
budget=$(python3 scripts/check-budget.py . 2>&1) || { echo "$budget" >&2; fail size plugin "a SessionStart output or an agent description is over its cap above"; }
echo "$budget" >&2
# README.md, its site page and the landing page publish the figure by hand (with thousands commas); the Counts stage
# skips such numbers.
published=$(printf '%s\n' "$budget" | sed -n 's/^budget: a session loads at most \([0-9]*\) characters, about \([0-9]*\) tokens.*/\1 \2/p' |
  sed -E -e :a -e 's/([0-9])([0-9]{3})( |,|$)/\1,\2\3/;ta' | sed 's/^\([0-9,]*\) \([0-9,]*\)$/at most \1 characters (about \2 tokens)/')
[ -n "$published" ] || fail budget-figure scripts/check-budget.py "prints no session total"
for f in README.md site/docs/readme.html site/index.html; do
  grep -qF "$published" "$f" || fail budget-figure "$f" "the always-on cost differs from scripts/check-budget.py's figure: expected \"$published\""
done

files 'plugin/*.md' 'plugin/*.py' 'plugin/*.js' 'docs/*.md' README.md 'evals/*' CHANGELOG.md CONTRIBUTING.md SECURITY.md 'site/*.html' 'site/*.js' | ruby -e '
  $stdin.read.split("\0").each do |f|
    File.read(f).scan(/developer-os:([A-Za-z0-9_-]+)/).flatten.uniq.each do |n|
      next if ["plugin/skills/#{n}/SKILL.md", "plugin/agents/#{n}.md", "plugin/output-styles/#{n}.md"].any? { |p| File.exist?(p) }
      abort "references: #{f}: developer-os:#{n} is no skill, agent or output style"
    end
  end'

# The pins in scripts/skill-step-refs.txt keep an inserted step from silently re-pointing a "<skill>'s step N".
python3 scripts/check-skill-refs.py . || fail refs plugin "a step reference, bare skill name or plugin path above"

# A #fragment must match a GitHub heading slug: link text only, any script, -1/-2 for repeats.
files '*.md' | ruby -e '
  slugs = Hash.new do |h, f|
    fence = false; seen = Hash.new(0)
    h[f] = File.foreach(f).map do |l|
      fence = !fence if l =~ /\A\s*(```|~~~)/
      next if fence || l !~ /\A#+\s+(.*?)\s*\z/
      s = $1.gsub(/\[(.*?)\]\(.*?\)/, "\\1").downcase.gsub(/[^\p{L}\p{N}\p{M}_\s-]/u, "").tr(" ", "-")
      n = (seen[s] += 1) - 1
      n.zero? ? s : "#{s}-#{n}"
    end.compact
  end
  $stdin.read.split("\0").each do |f|
    fence = false
    text = File.foreach(f).map do |line|
      mark = line =~ /\A\s*(```|~~~)/
      fence = !fence if mark
      # Both fence lines are blanked: the backticks of a kept one would pair with later ones in its block.
      mark || fence ? "\n" : line
    end.join
    # Read block by block, so a link wrapped onto the next line is seen and an unpaired backtick stays in its block.
    text.split(/\n[ \t]*\n|\n(?=[ \t]*(?:[-*+]|\d+\.)[ \t]|\||#+[ \t])/).each do |block|
      block.gsub(/`[^`]*`/, "").scan(/\[[^\]]*\]\(([^)\s]+)[^)]*\)/).flatten.each do |t|
        next if t =~ /\A[a-z][a-z0-9+.-]*:/i
        path, frag = t.split("#", 2)
        dest = path.empty? ? f : path.start_with?("/") ? path[1..] : File.join(File.dirname(f), path)
        abort "links: #{f}: #{t} does not resolve" unless File.exist?(dest)
        next unless frag && dest.end_with?(".md") && File.file?(dest)
        abort "links: #{f}: #{t} names no heading in #{dest}" unless slugs[dest].include?(frag)
      end
    end
  end'

# The dos-source hash drops any "last-verified:" line, so a re-verification alone changes nothing; scripts/_common.py
# computes it, as check-site.py, site-hashes.py and site-page.py do (one python3 run for every source).
files 'site/*.html' 'site/*.js' | ruby -e '
  pages = $stdin.read.split("\0")
  srcs = pages.reject { |p| p.end_with?(".js") }.flat_map { |p| File.read(p).scan(/<meta name="dos-source" content="([^"@]+)@/).flatten }.uniq.select { |f| File.file?(f) }
  digests = srcs.empty? ? {} : IO.popen(["python3", "scripts/_common.py", "digest", *srcs], &:read).lines.to_h { |l| h, f = l.chomp.split(" ", 2); [f, h] }
  abort "site: scripts/_common.py digest failed" unless digests.size == srcs.size
  sha = ->(f) { digests.fetch(f) }
  want = {}
  # git ls-files, not Dir.glob: a git-ignored doc (docs/superpowers/) is not published.
  `git ls-files -z --cached --others --exclude-standard -- "docs/*.md"`.split("\0").select { |f| File.file?(f) }
    .reject { |f| f.start_with?("docs/plans/") }.each { |f| want[f] = "site/#{f.sub(/\.md\z/, ".html")}" }
  %w[README CHANGELOG CONTRIBUTING SECURITY].each { |n| want["#{n}.md"] = "site/docs/#{n.downcase}.html" }
  Dir.glob("plugin/skills/*/SKILL.md").each { |f| want[f] = "site/skills/#{File.basename(File.dirname(f))}.html" }
  Dir.glob("plugin/agents/*.md").each { |f| want[f] = "site/agents.html" }
  Dir.glob("plugin/output-styles/*.md").each { |f| want[f] = "site/output-styles.html" }
  ids = Hash.new { |h, f| h[f] = File.read(f).scan(/\sid="([^"]+)"/).flatten }
  named = {}
  errs = []
  site_url = "https://msolecki.github.io/developer-os/"
  locs = []
  nav = []
  pages.each do |p|
    s = File.read(p)
    if p.end_with?(".js")
      found_nav = s.scan(/\[\x27([^\x27]+\.html)\x27,/).flatten
      nav.concat(found_nav) if p == "site/assets/site.js"
      targets = found_nav.map { |t| "../#{t}" }
      base = "site/assets"
    else
      s.scan(/<meta name="dos-source" content="([^"@]+)@([^"]*)">/) do |src, h|
        (errs << "site: #{p}: dos-source #{src} does not exist"; next) unless File.file?(src)
        (named[src] ||= []) << p
        unless h == sha[src]
          c = IO.popen(["python3", "scripts/check-site.py", ".", "since", src, h], &:read).strip
          diff = c.empty? ? "" : " (git diff #{c[0, 12]} -- #{src} shows what changed)"
          errs << "site: #{p}: #{src} changed since the page was written#{diff}; update the page, then run python3 scripts/site-hashes.py #{p}"
          next
        end
      end
      canon = "#{site_url}#{p.delete_prefix("site/").sub(/(\A|\/)index\.html\z/, "\\1")}"
      locs << canon unless s =~ /<meta name="robots" content="[^"]*\bnoindex\b/
      errs << "site: #{p}: needs <link rel=\"canonical\" href=\"#{canon}\">" unless s.include?(%(<link rel="canonical" href="#{canon}">))
      img = s[/<meta property="og:image" content="#{Regexp.escape(site_url)}([^"]+)">/, 1]
      errs << "site: #{p}: needs an og:image under #{site_url} that exists in site/" unless img && !img.include?("..") && File.file?("site/#{img}")
      targets = s.gsub(/<pre[\s>].*?<\/pre>/m, "").scan(/\s(?:href|src)="([^"]+)"/).flatten
      base = File.dirname(p)
    end
    s.scan(%r{https://github\.com/msolecki/developer-os/(?:blob|tree)/([^/"]+)/([^"#?]*)}) do |br, rel|
      rel = rel.chomp("/")
      errs << "site: #{p}: links to #{rel} on the #{br} branch; link to main, the branch the site is published from" unless br == "main"
      errs << "site: #{p}: links to #{rel} on GitHub, which does not exist in the repository" unless !rel.include?("..") && File.exist?(rel)
    end
    targets.each do |t|
      next if t =~ /\A(?:[a-z][a-z0-9+.-]*:|\/\/)/i
      path, frag = t.split("#", 2)
      dest = path.empty? ? p : File.expand_path(path, base).delete_prefix("#{Dir.pwd}/")
      dest = File.join(dest, "index.html") if File.directory?(dest)
      # Exact case too: macOS resolves a wrong-case name that the Linux host serving the site does not.
      found = dest.start_with?("site/") && File.file?(dest) && Dir.children(File.dirname(dest)).include?(File.basename(dest))
      (errs << "site: #{p}: #{t} does not resolve inside site/"; next) unless found
      next unless frag && !frag.empty? && dest.end_with?(".html")
      (errs << "site: #{p}: #{t} names no id in #{dest}"; next) unless ids[dest].include?(frag)
    end
  end
  # A named entity missing from ent becomes a space, so a page using one fails: add it to ent or write the character.
  ent = { "amp" => "&", "lt" => "<", "gt" => ">", "quot" => "\"", "apos" => "\x27", "nbsp" => " " }
  md_words = ->(f) {
    t = File.read(f).sub(/\A---\n.*?\n---\n/m, "").gsub(/^```mermaid\n.*?^```\n/m, "")
    t.gsub(/^\s*(?:```|~~~)\S*\s*$/, "").gsub(/^<\/?(?:a|img|p|div|picture|source|br)\b[^\n]*$/i, "").gsub(/!?\[([^\]]*)\]\([^)]*\)/, "\\1")
      .gsub(/^\s*(?:\d+\.|[-*+])\s/, " ").gsub(/^(#+\s+)\d+\.\s/, "\\1").scan(/[[:alnum:]]+/)
  }
  html_words = ->(f) {
    t = File.read(f)
    t = (t[%r{<main.*?</main>}m] || t).gsub(%r{<(svg|script|style|nav)\b.*?</\1>}m, " ").gsub(%r{<p class="doc-meta">.*?</p>}m, " ")
    t.gsub(/<[^>]+>/, " ").gsub(/&(#?\w+);/) {
      e = $1
      ent[e] || (e.start_with?("#") ? (([e[1] =~ /x/i ? e[2..].hex : e[1..].to_i].pack("U").scrub(" ")) rescue " ") : " ")
    }
      .gsub(/^\s*(?:\d+\.|[-*+])\s/, " ").scan(/[[:alnum:]]+/)
  }
  want.each do |src, p|
    next unless p.start_with?("site/docs/") && File.file?(src) && File.file?(p)
    a = md_words[src]; b = html_words[p]
    next if a == b
    i = (0...[a.size, b.size].min).find { |k| a[k] != b[k] } || [a.size, b.size].min
    errs << "site: #{p}: text differs from #{src} at word #{i + 1}: source \"#{a[i, 8].join(" ")}\", page \"#{b[i, 8].join(" ")}\"; carry the source change into the page"
  end
  want.each do |src, p|
    pages = named[src] || []
    errs << "site: #{p}: missing, or has no dos-source meta for #{src}" unless pages.include?(p)
    (pages - [p]).each { |o| errs << "site: #{o}: names #{src}, which belongs to #{p}" }
  end
  Dir.glob("site/docs/**/*.html").each { |f| errs << "site: site/assets/site.js: #{f} is missing from NAV" unless nav.include?(f.delete_prefix("site/")) }
  menu = File.file?("site/assets/site.js") ? File.read("site/assets/site.js").scan(/\[\x27([^\x27]+\.html)\x27, \x27([^\x27]+)\x27\]/) : []
  menu.each_with_index do |(page, _), k|
    next unless File.file?("site/#{page}")
    foot = File.read("site/#{page}")[%r{<nav class="doc-foot" aria-label="Pagination">.*?</nav>}m]
    # Only the docs pages carry pagination; the home, skills and agents pages of the menu have none.
    unless foot
      errs << "site: site/#{page}: listed in the menu in site/assets/site.js, but has no <nav class=\"doc-foot\" aria-label=\"Pagination\"> block" if page.start_with?("docs/")
      next
    end
    links = foot.scan(/<a href="([^"]+)">([^<]*)<\/a>/).map { |h, t| [File.expand_path(h, File.dirname("site/#{page}")).delete_prefix("#{Dir.pwd}/"), t] }
    near = [k - 1, k + 1].select { |j| j >= 0 && j < menu.size }.map { |j| ["site/#{menu[j][0]}", menu[j][1]] }
    next if links == near
    errs << "site: site/#{page}: pagination differs from the menu in site/assets/site.js; it should link #{near.map { |h, t| "#{t} (#{h})" }.join(" and ")}"
  end
  sitemap = File.file?("site/sitemap.xml") ? File.read("site/sitemap.xml").scan(%r{<loc>([^<]+)</loc>}).flatten : []
  (locs - sitemap).each { |u| errs << "site: site/sitemap.xml: missing #{u}" }
  (sitemap - locs).each { |u| errs << "site: site/sitemap.xml: #{u} is not a page" }
  sitemap.tally.each { |u, n| errs << "site: site/sitemap.xml: #{u} is listed #{n} times" if n > 1 }
  abort errs.uniq.join("\n") unless errs.empty?'
# Skill and agent pages are summaries, so the hash alone would pass a page that lacks its source's change.
python3 scripts/check-site.py . "$base" || fail site site "a skill or agent page differs from its source above"

# The stages that follow the tests need nothing from them, so they run beside the side-by-side tests, one after another,
# into a log. The log is printed and their status read after the tests, so a failed test is still reported first.
tail_stages() {
  local d out agnix gitleaks scanner actionlint zizmor tree="$work/tree"
  # --strict also fails on warnings, such as an unknown manifest key. It passes a marketplace version that differs from
  # plugin.json's (the entry is a git-subdir source); check-release.py below compares the two.
  for d in . plugin; do
    out=$(claude plugin validate "$d" --strict 2>&1) || { echo "$out" >&2; fail validate "$d" "claude plugin validate --strict failed above"; }
  done
  # A release that bumps the manifests but not CHANGELOG.md, or the reverse, fails here before its tag.
  python3 scripts/check-release.py . versions || fail release CHANGELOG.md "the versions above differ"

  # AGNIX overrides the command; tests/check.test.sh points it at a missing binary.
  agnix=${AGNIX:-agnix}
  if command -v "$agnix" >/dev/null 2>&1; then
    "$agnix" --target claude-code --strict --config .agnix.toml . >&2 || fail agnix . "agnix --strict failed above"
  elif [ -n "${CI:-}" ]; then
    fail agnix . "agnix not found; CI must set it up"
  else
    echo "SKIP agnix: not found; CI runs it" >&2
  fi

  # The copy holds only what git tracks or stages, so gitleaks skips ignored local files.
  gitleaks=${GITLEAKS:-gitleaks}
  command -v "$gitleaks" >/dev/null 2>&1 || fail gitleaks . "gitleaks not found; install it (docs/development.md lists the prerequisites)"
  mkdir "$tree"
  files | rsync -a --from0 --files-from=- . "$tree"
  "$gitleaks" dir --no-banner --redact "$tree" || fail gitleaks . "gitleaks found a secret above, or could not run"

  # D32. Scans the tracked copy, not a local __pycache__; check.test.sh copies skip it (5 s each) unless a case sets SKILL_SCANNER.
  scanner=${SKILL_SCANNER:-skill-scanner}
  if [ -n "${CHECK_TEST_COPY:-}" ] && [ -z "${SKILL_SCANNER:-}" ]; then
    :
  elif command -v "$scanner" >/dev/null 2>&1; then
    "$scanner" scan-all "$tree/plugin/skills" --recursive --policy .skill-scanner.yaml --fail-on-severity high \
      --format summary >&2 || fail skill-scanner plugin/skills "skill-scanner found a high or critical finding above, or could not run"
  elif [ -n "${CI:-}" ]; then
    fail skill-scanner . "skill-scanner not found; CI must set it up"
  else
    echo "SKIP skill-scanner: not found; CI runs it" >&2
  fi

  actionlint=${ACTIONLINT:-actionlint} zizmor=${ZIZMOR:-zizmor}
  if [ -n "${CHECK_TEST_COPY:-}" ] && [ -z "${ACTIONLINT:-}${ZIZMOR:-}" ]; then
    :
  else
    if command -v "$actionlint" >/dev/null 2>&1; then
      "$actionlint" >&2 || fail workflows .github/workflows "actionlint failed above"
    elif [ -n "${CI:-}" ]; then
      fail workflows . "actionlint not found; CI must set it up"
    else
      echo "SKIP actionlint: not found; CI runs it" >&2
    fi
    if command -v "$zizmor" >/dev/null 2>&1; then
      "$zizmor" --offline --min-severity medium .github/workflows/*.yml .github/dependabot.yml >&2 \
        || fail workflows .github/workflows "zizmor found a medium or higher finding above, or could not run"
    elif [ -n "${CI:-}" ]; then
      fail workflows . "zizmor not found; CI must set it up"
    else
      echo "SKIP zizmor: not found; CI runs it" >&2
    fi
  fi
}
# Called as a plain command only: in an `||` or `&&` list bash would ignore `set -e` inside the job.
start_tail() { tail_stages > "$work/tail.log" 2>&1 & tailpid=$!; }

# tests/guard-cpu.test.sh runs first and alone: it limits the guard's CPU time, which other processes on the same CPUs inflate.
cpus=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)
if [ -z "${CHECK_TEST_COPY:-}" ] || [ -n "${CHECK_TEST_RUN_TESTS:-}" ]; then
  tests=() rest=()
  for t in tests/*.test.sh; do
    if [ -e "$t" ] && [ "$t" != tests/check.test.sh ]; then tests+=("$t"); fi
  done
  [ ${#tests[@]} -gt 0 ] || fail tests tests "no tests/*.test.sh"
  tlogs="$work/tests"
  mkdir "$tlogs"
  # The tests build their own fixture repositories: a caller's repository-location git variables (a sandboxed worker
  # sets GIT_OBJECT_DIRECTORY and GIT_ALTERNATE_OBJECT_DIRECTORIES) would send every fixture's objects to the caller's
  # repository and break `git push` and `git rev-parse` there. A test run directly drops them through tests/lib.sh.
  # No test runs longer than CHECK_TEST_TIMEOUT (default 400 s): a hung test fails with a message and the worker's
  # Stop hook, which gives the whole check 850 s, never waits for it (scripts/run-scrubbed.sh, tests/git-env.test.sh).
  # tests/guard.test.sh, the slowest, runs as shards side by side: `<test>@K` is its Kth of $shards (GUARD_TEST_SHARD).
  shards=$cpus
  [ "$shards" -le 6 ] || shards=6
  runs=()
  for t in "${tests[@]}"; do
    if [ "$t" != tests/guard.test.sh ]; then runs+=("$t"); continue; fi
    for ((i = 1; i <= shards; i++)); do runs+=("$t@$i"); done
  done
  one='t=${2%@*}; k=${2##*@}; log=$1/${2##*/}; [ "$k" = "$2" ] || export GUARD_TEST_SHARD="$k/$3"
    sh scripts/run-scrubbed.sh "${CHECK_TEST_TIMEOUT:-400}" sh "$t" > "$log.log" 2>&1 || : > "$log.failed"'
  for t in "${runs[@]}"; do
    if [ "$t" = tests/guard-cpu.test.sh ]; then sh -c "$one" sh "$tlogs" "$t" "$shards"; else rest+=("$t"); fi
  done
  start_tail
  if [ ${#rest[@]} -gt 0 ]; then
    # Longest first (measured 2026-12-22): a long test started late keeps the whole stage waiting for it.
    order=()
    for t in tests/lanes.test.sh tests/guard.test.sh@{1..6} \
      tests/{patterns,git-env,setup-check,brain-index,check-site,state-card}.test.sh "${rest[@]}"; do
      if [[ " ${rest[*]} " = *" $t "* && " ${order[*]-} " != *" $t "* ]]; then order+=("$t"); fi
    done
    printf '%s\0' "${order[@]}" | xargs -0 -P "$cpus" -I '{}' sh -c "$one" sh "$tlogs" '{}' "$shards"
  fi
  bad=
  for t in "${runs[@]}"; do
    cat "$tlogs/${t##*/}.log"
    [ -n "$bad" ] || [ ! -e "$tlogs/${t##*/}.failed" ] || bad=$t
  done
  [ -z "$bad" ] || fail tests "${bad%@*}" "exited non-zero"
fi
# tests/check.test.sh runs the whole check once per case (minutes), so only in CI or with CI=1.
if [ -e tests/check.test.sh ] && [ -n "${CI:-}" ]; then
  n=${CHECK_TEST_SHARDS:-$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)}
  [[ $n =~ ^[1-9][0-9]*$ ]] || fail tests tests/check.test.sh "CHECK_TEST_SHARDS=$n is not a positive number"
  # No more shards than case lines (a loop line runs several cases), so no shard is left empty.
  cases=$(grep -cE '^[[:space:]]*(run |if mine;)' tests/check.test.sh) || true
  [ "${cases:-0}" -ge 1 ] && [ "$n" -gt "$cases" ] && n=$cases
  for ((i = 1; i <= n; i++)); do
    CHECK_TEST_SHARD="$i/$n" sh scripts/run-scrubbed.sh "${CHECK_SHARD_TIMEOUT:-1800}" sh tests/check.test.sh > "$work/shard-$i" 2>&1 &
    pids+=($!)
  done
  bad=0
  for ((i = 1; i <= n; i++)); do
    wait "${pids[i - 1]}" || bad=1
    cat "$work/shard-$i"
    rm "$work/shard-$i"
  done
  pids=()
  [ "$bad" -eq 0 ] || fail tests tests/check.test.sh "exited non-zero"
fi

# The copies of tests/check.test.sh skip the tests, so there the tail has not started yet.
if [ -z "$tailpid" ]; then start_tail; fi
rc=0
wait "$tailpid" || rc=$?
tailpid=
cat "$work/tail.log" >&2
[ "$rc" -eq 0 ] || exit "$rc"
finished=1
