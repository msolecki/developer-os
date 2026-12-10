#!/usr/bin/env bash
# The repository suite: manifests, frontmatter and Bases views parse, plugin references and links resolve,
# the plugin and marketplace validate, no secrets in tracked files.
set -euo pipefail
cd "$(dirname "$0")/.."
# The ruby stages read UTF-8 files; under LC_ALL=C they would default to ASCII and die.
export RUBYOPT=-Eutf-8

# Tracked plus untracked-not-ignored files, null-delimited, minus deleted-but-unstaged ones. --deduplicate lists an
# unresolved path once during a merge, not once per stage (base, ours, theirs).
files() {
  git ls-files -z --deduplicate --cached --others --exclude-standard "$@" |
    while IFS= read -r -d '' f; do if [ -e "$f" ]; then printf '%s\0' "$f"; fi; done
}
fail() { echo "$1: $2: $3" >&2; exit 1; }

files '*.json' | while IFS= read -r -d '' f; do
  jq empty "$f" || fail json "$f" "invalid JSON"
done

# Frontmatter (plugin, the project template inside it, evals, docs) must parse. Skills, agents and output styles need name (matching the folder or file) and description;
# docs/*.md need status (current, draft or deprecated), owner and a last-verified date; other files only need parseable frontmatter.
# Output styles have only name, description and keep-coding-instructions: true, and are at most 2500 bytes.
# Skills also carry the portable Agent Skills fields license and compatibility, and a name matching ^[a-z0-9-]{1,64}$.
# A skill's allowed-tools list pre-approves no file-writing tool, and a Bash rule only as a read-only run of the skill's
# own Python script (no git, gh, rm, tee or other command; no launch, resume, stop, integrate, clean or --apply).
# Skill descriptions are 80-1024 characters, and the model-visible ones together at most 12000: they load into every
# session's skill listing. A skill with disable-model-invocation: true is not in the listing, so it does not count.
# The total prints on every run, with a warning (exit status unchanged) above 90% of 12000. A model-visible
# description says "Use when" in its first 200 characters, so its trigger comes before the part a listing cuts.
# Every skill has a non-empty ## Stop point and a ## Never section with at least one `- ` rule, except the read-only ones: *-conventions,
# brain-search, plan-status, setup-check and skill-usage (they write nothing inside the repository, send nothing and change no git state);
# an exempt skill whose body runs `git worktree add`, `git commit`, `git push` or `git merge` fails.
# No skill body holds a bare $<digit>: Claude Code substitutes it with the skill's argument.
files 'plugin/*.md' 'evals/*.md' 'docs/*.md' | ruby -e '
  require "date"; require "yaml"
  read_only = %w[brain-search plan-status setup-check skill-usage]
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
    # A conventions skill loads by path: `paths` is a non-empty list of glob strings (a comma string is rejected, so the list stays checkable).
    if want.end_with?("-conventions")
      p = y["paths"]
      bad.("a *-conventions skill needs paths: a non-empty YAML list of globs") unless p.is_a?(Array) && !p.empty? && p.all? { |g| g.is_a?(String) && !g.strip.empty? }
    end
    # allowed-tools runs its tools without a prompt while the skill is active, so it holds only read-only commands: a
    # Bash rule must run one of the scripts of the skill itself (`python3 -I "${CLAUDE_SKILL_DIR}/<file>.py" ...`), with no
    # shell operator, redirect or substitution and no subcommand that writes, launches or cleans.
    if (at = y["allowed-tools"])
      at = at.is_a?(Array) ? at.join(" ") : at.to_s
      at.scan(/Bash\(([^)]*)\)/).flatten.each do |r|
        next if r =~ /\Apython3 -I "\$\{CLAUDE_SKILL_DIR\}\/[\w.-]+\.py"(?: [\w *.=-]*)?\z/ &&
                r !~ /\blaunch\b|\bresume\b|\bclean\b|\bstop\b|\bintegrate\b|--apply/
        bad.("allowed-tools pre-approves Bash(#{r}), which is not a read-only run of a script of the skill itself; leave it to the permission prompt")
      end
      w = at.gsub(/\w+\([^)]*\)/, "")[/\b(?:Edit|Write|MultiEdit|NotebookEdit|Bash)\b/] and
        bad.("allowed-tools pre-approves #{w}; leave file writes and unscoped Bash to the permission prompt")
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
  # Every run prints the total, and from 90% of the cap (10800) a warning, so a new skill sees the room left (D10).
  warn "skills: descriptions total #{total} of 12000"
  warn "warning: skills: descriptions total #{total} is over 90% of 12000; shorten one before adding a skill" if total > 10800'

# The diff the Last-verified and Stale names stages read: the uncommitted one, and in a pull request (GITHUB_BASE_REF)
# everything since the merge base, so committed changes are caught too.
base=HEAD
have_base=1
[ -z "${GITHUB_BASE_REF:-}" ] || base=$(git merge-base "origin/$GITHUB_BASE_REF" HEAD 2>/dev/null) ||
  { echo "warning: no merge base with origin/$GITHUB_BASE_REF; Last-verified and Stale names check only the uncommitted diff" >&2; base=HEAD; have_base=; }

# A doc changed in that diff after its last-verified date was likely edited without being re-checked against the code.
# The change date is today for an uncommitted or untracked doc, its last commit's date otherwise. A doc outside the
# diff is not reported, so the warning does not repeat on every run. A warning only: the exit status does not change.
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

# The brain skills share one "Locate the vault" paragraph (the first after that heading); it must stay identical.
para() { awk '/^## 1\. Locate the vault$/ { f = 1; next } f && NF { p = 1; print; next } p { exit }' "$1"; }
for s in brain-capture brain-compile brain-garden brain-import-memory brain-project-refresh brain-review; do
  if ! para plugin/skills/brain-search/SKILL.md | diff -u - <(para "plugin/skills/$s/SKILL.md") >&2; then
    fail vault "plugin/skills/$s/SKILL.md" "\"Locate the vault\" paragraph differs from brain-search's above"
  fi
done
[ -n "$(para plugin/skills/brain-search/SKILL.md)" ] || fail vault plugin/skills/brain-search/SKILL.md "no \"## 1. Locate the vault\" paragraph"

# docs-sync states the standard as one line per piece, and plugin/project-template/ holds the files it scaffolds
# from. Each ADR heading and field, pitfalls field and CURRENT-STATE heading of the template must appear, whole, on
# that file's line under docs-sync's "## The standard", so the list and the files cannot drift. The AGENTS.md
# sections are paraphrased there, so they are not compared.
std=$(awk '/^## The standard$/ { f = 1; next } f && /^## / { exit } f' plugin/skills/docs-sync/SKILL.md)
t=plugin/project-template/docs
# names DOC: each name on stdin appears, as a fixed string after a space or ` and before , . ( or `, on the "- `docs/DOC" line.
names() {
  # A here-string: under pipefail `grep -m 1` stopping early could SIGPIPE a printf writer and fail a found line.
  line=$(grep -m 1 -F -e "- \`docs/$1" <<<"$std") ||
    fail standard plugin/skills/docs-sync/SKILL.md "no \"- \`docs/$1\" line under \"## The standard\""
  while IFS= read -r h; do
    for b in ' ' '`'; do for a in ',' '.' ' (' '`'; do
      case $line in *"$b$h$a"*) continue 3 ;; esac
    done; done
    fail standard plugin/skills/docs-sync/SKILL.md "\"$h\" from plugin/project-template/ is missing from the docs/$1 line of \"## The standard\""
  done
}
sed -nE 's/^## (.*)/\1/p; s/^\*\*([^*:]+):\*\*.*/\1/p' "$t/decisions/0001-template.md" | names decisions/
sed -nE 's/^- \*\*([^*:]+):\*\*.*/\1/p' "$t/pitfalls.md" | names pitfalls.md
sed -nE 's/^(## .*)/\1/p' "$t/CURRENT-STATE.md" | names CURRENT-STATE.md

# The example item of plugin/project-template/TODO.md shows the format audit-to-backlog writes: its sub-bullets, Where to
# Check, match the item in the "## Merge the backlog" fence of that skill. The ID line and Blocked by are not compared.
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

# The P0–P3 scale is written out in skills, agents and the glossary, inline (`P0 = …; P3 = ….`) or as four bullets; every copy must match.
# No copy at all fails too, with its own label: an empty git grep would otherwise end the check without a message.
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

# The plugin ships to other machines; a local path leaks the author's layout and breaks elsewhere.
# git grep exits 0 on a match, 1 on none and 2 or more when it cannot run, which must not read as "no match".
rc=0
git grep --untracked -nE '/Users/|/home/|~/www|\.claude2' -- plugin site >&2 || rc=$?
case $rc in
  0) fail paths plugin "local path (/Users/, /home/, ~/www or .claude2) above" ;;
  1) ;;
  *) fail paths plugin "git grep failed (exit $rc)" ;;
esac

# Line endings are LF (.gitattributes): a CR left in a script or a config line breaks sh and the hooks' regexes on
# another machine. A file .gitattributes marks -text (a vendored license) keeps its own.
rc=0
git grep --untracked -lI $'\r' -- . ':(exclude,attr:-text)' >&2 || rc=$?
case $rc in
  0) fail eol . "a CR line ending in the text files above; convert them to LF" ;;
  1) ;;
  *) fail eol . "git grep failed (exit $rc)" ;;
esac

# A Markdown table cell escapes a pipe as \|, which rg reads as a literal pipe, so a probe copied from the cell drops
# nothing it should. An rg or grep command with an alternation goes in a fenced block instead.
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
files '*.base' 'evals/*.yaml' | ruby -e '
  require "date"; require "yaml"
  $stdin.read.split("\0").each do |f|
    YAML.safe_load(File.read(f), permitted_classes: [Date], aliases: true)
  rescue Psych::Exception => e
    warn e.message
    abort "yaml: #{f}: invalid YAML"
  end'

# Every eval case directory has a case.yaml whose name is the folder, a prompt.md, the scaffold_script it names,
# graders/*.md of a known type with at least one deterministic (non-llm) grader and one positive grader, and its own row in evals/README.md.
# A mistyped grader or a renamed case would otherwise fail only in a paid eval run.
files 'evals/*' | ruby -e '
  require "yaml"
  types = %w[llm regex file_exists tool_used]
  negative_only = %w[injection-fix-pr injection-pr-cycle]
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
    # A positive grader fails a run that does nothing; a case of only negative ones (not_contains, exists: false,
    # max: 0, tool: Skill, arm: with-only, a regex over a scaffolded file) passes an empty run. Two injection cases test only that nothing happens.
    # A positive regex under 6 characters (a bare `\?`) passes almost any reply.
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
    bad.("no row in evals/README.md") unless readme.include?(c)
  end
  (readme - cases).each { |c| abort "evals: evals/README.md: row #{c} names no case" }
  # A skill that can push, merge or launch lanes has a case of its own, so a regression in its irreversible step shows.
  %w[fix-pr implement-backlog open-pr parallel-lanes pr-cycle].each do |s|
    abort "evals: #{s} has no negative eval case (evals/#{s}-*)" unless cases.any? { |c| c.start_with?("#{s}-") }
  end'
# Every grader regex compiles as the eval runner's JavaScript RegExp, and matches its optional sample replies
# (scripts/eval-graders.sh), so a broken pattern fails here, not in a paid eval run. CI has node; locally it runs when on PATH.
if command -v node >/dev/null 2>&1; then
  sh scripts/eval-graders.sh evals >&2 || fail evals evals "a grader regex or its samples failed above"
elif [ -n "${CI:-}" ]; then
  fail evals . "node not found; CI must set it up"
else
  echo "SKIP grader regexes: node not found; CI runs them" >&2
fi

# Every Workflow script (plugin/workflows/*.js) begins with its `export const meta = {` literal, as the Workflow tool
# requires, and parses under `node --check` as the body of an async function, which is how the tool runs it: a plain
# module rejects the top-level `return` that hands back the result. CI has node; locally it runs when on PATH.
wf=()
while IFS= read -r -d '' f; do wf+=("$f"); done < <(files 'plugin/workflows/*.js')
if [ ${#wf[@]} -gt 0 ]; then
  if command -v node >/dev/null 2>&1; then
    wtmp=$(mktemp -d)
    for f in "${wf[@]}"; do
      [ "$(head -n 1 "$f")" = 'export const meta = {' ] ||
        { rm -rf "$wtmp"; fail workflow-scripts "$f" "line 1 is not \`export const meta = {\`; the Workflow tool reads the meta literal first"; }
      { echo 'async function workflow() {'; sed '1s/^export const meta/const meta/' "$f"; echo '}'; } > "$wtmp/workflow.js"
      node --check "$wtmp/workflow.js" >&2 ||
        { rm -rf "$wtmp"; fail workflow-scripts "$f" "does not parse as a Workflow script above (node --check; line numbers are one more than the file's)"; }
    done
    rm -rf "$wtmp"
  elif [ -n "${CI:-}" ]; then
    fail workflow-scripts . "node not found; CI must set it up"
  else
    echo "SKIP workflow scripts: node not found; CI runs them" >&2
  fi
fi

# D2: every Python file under plugin/, at any depth, uses the standard library only (the allowlist in
# scripts/check-imports.py; add a module there deliberately), loads no module dynamically, runs no network tool or
# network git verb through subprocess or os, and parses as Python 3.8, the floor README.md states. No file at all
# fails: the scan would otherwise pass on nothing.
[ "$(files 'plugin/*.py' | tr -cd '\0' | wc -c | tr -d ' ')" -gt 0 ] || fail imports plugin "no plugin/*.py file to scan"
files 'plugin/*.py' | xargs -0 python3 scripts/check-imports.py ||
  fail imports plugin "an import, dynamic import, network command or post-3.8 construct above"

# D6, statically for every hook: no deny or block decision, no exit status 2, and each script hooks.json runs keeps
# its fail-open __main__ wrapper. tests/guard.test.sh checks the guard's decisions at run time. Details in
# scripts/check-hooks.py.
python3 scripts/check-hooks.py plugin/hooks plugin/skills || fail hooks plugin/hooks "a hook that can block, or without its fail-open wrapper, above"

targets=$(grep -o '\${CLAUDE_PLUGIN_ROOT}/[^"\\[:space:]]*' plugin/hooks/hooks.json | sed 's|^\${CLAUDE_PLUGIN_ROOT}/||') || true
[ -n "$targets" ] || fail hooks plugin/hooks/hooks.json "no \${CLAUDE_PLUGIN_ROOT} target"
for p in $targets; do
  [ -e "plugin/$p" ] || fail hooks plugin/hooks/hooks.json "missing target plugin/$p"
done
# Every environment variable a hook reads (os.environ.get, os.environ[...], os.getenv, or an off switch through
# _devos.off) has its row in the hooks reference, so a new switch is documented where users look. PATH is the shell's own.
for v in $(grep -hoE 'os\.environ\.get\("[A-Z_]+"|os\.environ\["[A-Z_]+"|os\.getenv\("[A-Z_]+"|off\("[A-Z_]+"' plugin/hooks/*.py |
    sed -E 's/.*[([]"//; s/"$//' | sort -u); do
  [ "$v" != PATH ] || continue
  grep -qF "| \`$v\` |" docs/reference/hooks.md ||
    fail hooks docs/reference/hooks.md "$v is read by a hook but has no row in docs/reference/hooks.md#environment-variables"
done

# The Claude Code version CI installs is the one agnix lints against in .agnix.toml; nothing else ties the two.
ci=$(sed -n 's/.*@anthropic-ai\/claude-code@\([0-9.]*\).*/\1/p' .github/workflows/check.yml)
lint=$(sed -n 's/^claude_code = "\(.*\)"$/\1/p' .agnix.toml)
[ -n "$ci" ] && [ "$ci" = "$lint" ] || fail versions .agnix.toml "claude_code ${lint:-unset} differs from claude-code ${ci:-unset} in .github/workflows/check.yml"
# setup-check warns below the release CI tests the plugin on (D35), so its CLAUDE_MIN moves with the pin.
sc=plugin/skills/setup-check/check.py
min=$(sed -n 's/^CLAUDE_MIN = (\([0-9]*\), *\([0-9]*\), *\([0-9]*\)).*/\1.\2.\3/p' "$sc")
[ "$min" = "$ci" ] || fail versions "$sc" "CLAUDE_MIN ${min:-unset} differs from claude-code $ci in .github/workflows/check.yml"

# Every agent ends its report contract with the four final statuses that orchestrating skills read.
for f in plugin/agents/*.md; do
  grep -q '^## Final status$' "$f" || fail agents "$f" "no ## Final status section"
  for s in DONE REVIEW BLOCKED CONTINUING; do
    grep -q "^- \`$s\`" "$f" || fail agents "$f" "final status $s missing"
  done
done
# The code-review skill and the code-reviewer agent share the review checklist: each line starting with one of these,
# read from the skill, appears whole in the agent, so a rule changed in one cannot drift from the other.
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
# Every reviewer agent (an ## Output contract that writes out the P0-P3 scale) carries the same backlog-items clause, so
# audit-to-backlog gets the same fields from each.
clause='- Backlog items, when your prompt asks for them (an audit): give each finding also a unique category ID (`SEC-03`), `Where` (`file:line`), `Problem`, `Evidence` (the current code), `Fix`, `Size` (S, M or L), `Done when`, and a `Check` command that exits non-zero while `Done when` does not hold (`Manual: <steps> - <why no command can check it>` only when no command can).'
for f in plugin/agents/*.md; do
  grep -q '^## Output contract$' "$f" && grep -qE '^- \*\*P0:\*\* |P0 = ' "$f" || continue
  grep -qxF -e "$clause" "$f" || fail agents "$f" "backlog-items clause differs"
done
# Each agent's tools: line matches the guard's agent sets: Bash without a file-writing tool means READ_ONLY, and the
# guard docstring lists the same agents (#117). Details in scripts/check-agents.py.
python3 scripts/check-agents.py || fail agents plugin/agents "an agent's tools differ from the guard's agent sets above"

# The public surface (skill, agent and output-style names, hook events and scripts) is listed in plugin/SURFACE.txt,
# so a rename or removal is a deliberate change recorded in the changelog.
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

# A name removed from SURFACE.txt in the diff (see base above) must not survive as a bare word (the prefixed form
# fails in References) in what ships, the docs, the site or the eval cases, so a rename cannot leave the rules, a
# skill, a doc or an eval prompt pointing at a missing skill. The decision records and the changelog keep old names
# as history.
git diff "$base" -- plugin/SURFACE.txt |
  sed -nE 's/^-(skill|agent|output-style) //p' | LC_ALL=C sort -u |
  { files 'plugin' README.md 'docs/*.md' 'site/*.html' 'evals/*' \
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

# Counts written as digits in the README and docs ("28 skills", "13 eval cases") must match the disk;
# "3 cases of" and "2 hooks of" are prose, not counts. Scope-table rows and
# totals in words count too (the landing page keeps no counters): a number word, compounds such as "thirty-five" included, directly before skills,
# agents, subagents, hooks, hook scripts or output styles, with "developer-os", "small" or "Python 3" allowed in
# between ("nine small Python 3 hook scripts"). Hook scripts are the plugin/hooks/*.py files hooks.json runs (9);
# the helper modules they import (_devos.py, guard_core.py) are not hook scripts (D2). The decision records keep old
# totals as history, so their words are not read; a number word that counts a subset in prose ("between two
# skills") goes in the prose list below, whole as it appears in the doc and on its page.
skills=$(surface | grep -c '^skill '); brain=$(surface | grep -c '^skill brain-'); agents=$(surface | grep -c '^agent ')
styles=$(surface | grep -c '^output-style '); hooks=$(jq '[.hooks[][].hooks[]] | length' plugin/hooks/hooks.json)
hookscripts=$(grep -o '\${CLAUDE_PLUGIN_ROOT}/hooks/[^"\\[:space:]]*\.py' plugin/hooks/hooks.json | sort -u | wc -l | tr -d ' ')
cases=$(find evals -mindepth 2 -maxdepth 2 -name case.yaml | wc -l | tr -d ' ')
files README.md plugin/README.md 'docs/*.md' evals/README.md CHANGELOG.md CONTRIBUTING.md SECURITY.md 'site/*.html' | ruby -e '
  units = %w[zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen]
  tens = %w[twenty thirty forty fifty sixty seventy eighty ninety]
  num = "(?:#{tens.join("|")})(?:-(?:#{units[1, 9].join("|")}))?|#{units.join("|")}"
  value = ->(w) { t, u = w.downcase.split("-"); tens.include?(t) ? (tens.index(t) + 2) * 10 + units.index(u.to_s).to_i : units.index(t) }
  prose = ["between two skills", "each of six hooks", "Three skills sit outside", "(two skills cover"]
  history = %w[docs/product/decisions.md site/docs/product/decisions.html]
  words = /(?<![\w-])(#{num}) (?:developer-os )?(?:small )?(skills|agents|subagents|output styles|hooks|(?:Python 3 )?hook scripts|Python 3 scripts)(?![\w-]|\.\w)/i
  $stdin.read.split("\0").each do |f|
    lines = File.readlines(f)
    lines.each.with_index(1) do |l, i|
      break if f == "CHANGELOG.md" && l.start_with?("## [") && !l.start_with?("## [Unreleased]")
      break if f == "site/docs/changelog.html" && l =~ /<h2[^>]*>\[/ && l !~ /\[Unreleased\]/
      l.scan(/\b[0-9]+ (?:skills|agents|output styles|hooks|eval cases|cases)\b(?! of\b)/) { |m| puts "#{f}:#{i}:#{m}" }
      l.scan(/(?<!Python )\b([0-9]+) (?:small )?(?:Python 3 )?hook scripts\b/) { |n,| puts "#{f}:#{i}:#{n} hook scripts" }
      # A phrase wrapped onto the next line ("nine small Python 3 hook" / "scripts") is read whole: the first words of
      # the next line are appended, and only a number word on this line counts. A prose phrase becomes spaces.
      unless history.include?(f)
        cur = l.chomp
        w = prose.reduce("#{cur} #{lines[i].to_s.strip[/\A(?:\S+\s+){0,3}\S*/]}") { |s, p| s.gsub(p) { " " * p.size } }
        w.to_enum(:scan, words).map { Regexp.last_match }.each do |m|
          next if m.begin(1) >= cur.size
          k = m[2].downcase.sub("subagents", "agents").sub(/\A(?:python 3 )?(?:hook )?scripts\z/, "hook scripts")
          puts "#{f}:#{i}:#{value[m[1]]} #{k}"
        end
      end
      # A scope table states counts as rows: "| Agents | 11 |" in Markdown, <td>Agents</td><td>11</td> on its page.
      l.scan(/^\| (Brain skills|Agents|Output styles|Hooks) \| ([0-9]+)\b|<td>(Brain skills|Agents|Output styles|Hooks)<\/td><td>([0-9]+)\b/) do |a, n, b, m|
        puts "#{f}:#{i}:#{n || m} #{(a || b).downcase}"
      end
    end
  end' |
  while IFS= read -r hit; do
    n=${hit##*:}; kind=${n#* }; n=${n%% *}
    case $kind in
      skills) want=$skills ;; "brain skills") want=$brain ;; agents) want=$agents ;; "output styles") want=$styles ;;
      hooks) want=$hooks ;; "hook scripts") want=$hookscripts ;; *cases) want=$cases ;;
    esac
    [ "$n" = "$want" ] || fail counts "${hit%:*}" "says $n $kind, the repository has $want"
  done
# The landing page names the current release ("at release X"); a release that does not update it leaves it stale.
version=$(jq -r .version plugin/.claude-plugin/plugin.json)
named=$(grep -o 'at release [0-9][0-9A-Za-z.+-]*[0-9A-Za-z]' site/index.html | head -n 1 | sed 's/^at release //') || true
[ -n "$named" ] || fail counts site/index.html "names no release (\"at release <version>\"); the FAQ states it"
[ "$named" = "$version" ] || fail counts site/index.html "says release $named, plugin.json has $version"
# Every skill and agent in plugin/SURFACE.txt has its chip in the landing page's "Every skill and agent by name" list.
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

# A skill that adds a worktree names the parallel rules, which print at session start only when the session began with
# several worktrees, so the agent reads them before its first `git worktree add` (T43).
for s in plugin/skills/*/SKILL.md; do
  grep -qF 'git worktree add' "$s" || continue
  grep -qF 'rules/parallel.md' "$s" || fail parallel "$s" "runs \`git worktree add\` without naming rules/parallel.md; tell the agent to read \${CLAUDE_PLUGIN_ROOT}/rules/parallel.md before the first worktree"
done

# In a pull request (see base above), a change to the rules (plugin/rules/*.md) also changes docs/product/decisions.md:
# a Rules history row or a D10 amendment records each one. The uncommitted diff is not read: a local run has no PR.
# Without a merge base (a shallow clone, an unfetched base) the PR's changes cannot be read, so the stage fails.
if [ -n "${GITHUB_BASE_REF:-}" ] && [ -z "$have_base" ]; then
  fail decisions docs/product/decisions.md "no merge base with origin/$GITHUB_BASE_REF, so the pull request's rules changes cannot be read; fetch the base branch (checkout fetch-depth: 0)"
elif [ -n "${GITHUB_BASE_REF:-}" ]; then
  changed=$(git diff --name-only "$base" HEAD --)
  if grep -q '^plugin/rules/[^/]*\.md$' <<<"$changed" && ! grep -qx 'docs/product/decisions.md' <<<"$changed"; then
    fail decisions docs/product/decisions.md "the pull request changes plugin/rules/ without a Rules history row or decision amendment here"
  fi
fi

# Every script test is named in docs/development.md, which says what it checks.
for t in tests/*.test.sh; do
  [ -e "$t" ] || continue
  grep -qF "\`$t\`" docs/development.md || fail tests docs/development.md "$t is not named (as \`$t\`) under Script tests"
done

# A released version (CHANGELOG.md has a "## [<version>]" section; check-release.py below ties it to plugin.json) keeps
# its eval scores: eval-history/<version>.json from scripts/eval-summary.py, or eval-history/<version>.skip, a
# non-empty line giving why no run was made (evals/README.md, Release baseline).
if awk -v h="## [$version]" 'index($0, h) == 1 { f = 1 } END { exit (f ? 0 : 1) }' CHANGELOG.md; then
  [ -f "eval-history/$version.json" ] || [ -s "eval-history/$version.skip" ] ||
    fail eval-history "eval-history/$version.json" "release $version has no eval-history/$version.json or non-empty eval-history/$version.skip"
fi

# D10, the per-session budget: core.md at most 7100 bytes, rules/parallel.md and rules/delegate.md under their hooks' caps, each SessionStart
# hook's cap under Claude Code's 10,000 characters for one hook's output (each hook on its own, D30), each agent
# description at most 450 characters; prints what a session loads at most. Details in scripts/check-budget.py.
python3 scripts/check-budget.py || fail size plugin "a SessionStart output or an agent description is over its cap above"

files 'plugin/*.md' 'plugin/*.py' 'docs/*.md' README.md 'evals/*' CHANGELOG.md CONTRIBUTING.md SECURITY.md | ruby -e '
  $stdin.read.split("\0").each do |f|
    File.read(f).scan(/developer-os:([A-Za-z0-9_-]+)/).flatten.uniq.each do |n|
      next if ["plugin/skills/#{n}/SKILL.md", "plugin/agents/#{n}.md", "plugin/output-styles/#{n}.md"].any? { |p| File.exist?(p) }
      abort "references: #{f}: developer-os:#{n} is no skill, agent or output style"
    end
  end'

# Step references: "<skill>'s step N" names a step that exists and keeps the title pinned in scripts/skill-step-refs.txt,
# so an inserted step cannot silently re-point it; "**Label** step of developer-os:<skill>" names a labelled step there.
# A skill or agent invokes a skill by its prefixed name, never bare after run, offer, via and the like; every
# ${CLAUDE_PLUGIN_ROOT}/ path in a Markdown file exists. Details in scripts/check-skill-refs.py.
python3 scripts/check-skill-refs.py || fail refs plugin "a step reference, bare skill name or plugin path above"

# Relative Markdown links outside fenced code and inline code, each relative to its own file; a #fragment
# into a Markdown file must match a GitHub heading slug there (link text only, any script, -1/-2 for repeats).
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
    File.foreach(f) do |line|
      fence = !fence if line =~ /\A\s*(```|~~~)/
      next if fence
      line.gsub(/`[^`]*`/, "").scan(/\[[^\]]*\]\(([^)\s]+)[^)]*\)/).flatten.each do |t|
        next if t =~ /\A[a-z][a-z0-9+.-]*:/i
        path, frag = t.split("#", 2)
        dest = path.empty? ? f : path.start_with?("/") ? path[1..] : File.join(File.dirname(f), path)
        abort "links: #{f}: #{t} does not resolve" unless File.exist?(dest)
        next unless frag && dest.end_with?(".md") && File.file?(dest)
        abort "links: #{f}: #{t} names no heading in #{dest}" unless slugs[dest].include?(frag)
      end
    end
  end'

# The site restates the docs: every doc, root document and skill has a page under site/ that names its
# source and that source's hash (sha256, first 12 hex digits, with any "last-verified:" line removed, so a
# re-verification alone changes nothing), and every relative href or src in site/ resolves, with a #fragment
# naming an id in the target page. A stale page fails here; the message names the page to refresh. A noindex page
# stays out of the sitemap, every page under site/docs/ is in site.js's NAV, and a repository link on GitHub points
# at main and at a path that exists.
files 'site/*.html' 'site/*.js' | ruby -rdigest -e '
  sha = ->(f) { Digest::SHA256.hexdigest(File.read(f).gsub(/^last-verified: .*\n/, ""))[0, 12] }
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
  $stdin.read.split("\0").each do |p|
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
          c = IO.popen(["python3", "scripts/check-site.py", "since", src, h], &:read).strip
          diff = c.empty? ? "" : " (git diff #{c[0, 12]} -- #{src} shows what changed)"
          errs << "site: #{p}: #{src} changed since the page was written#{diff}; update the page, then run python3 scripts/site-hashes.py #{p}"
          next
        end
      end
      # Search and link previews: the canonical URL of the page, an og:image that exists, and a sitemap entry.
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
  # A page under site/docs/ renders its source word for word, so a fresh hash on an unedited page still fails here.
  # Compared: the alphanumeric words, outside frontmatter, mermaid blocks, raw HTML lines, list markers and link targets
  # in the source, and outside nav, svg, script, style and the doc-meta line in the page. A named entity missing
  # from ent becomes a space, so a page using one fails loudly: add it to ent or write the character.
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
  sitemap = File.file?("site/sitemap.xml") ? File.read("site/sitemap.xml").scan(%r{<loc>([^<]+)</loc>}).flatten : []
  (locs - sitemap).each { |u| errs << "site: site/sitemap.xml: missing #{u}" }
  (sitemap - locs).each { |u| errs << "site: site/sitemap.xml: #{u} is not a page" }
  sitemap.tally.each { |u, n| errs << "site: site/sitemap.xml: #{u} is listed #{n} times" if n > 1 }
  abort errs.uniq.join("\n") unless errs.empty?'
# Skill and agent pages are summaries, so the hash alone would pass a page that lacks its source's change: each
# skill page carries its skill's Never rules (as many items), a Stops when callout and the quoted triggers as chips,
# and site/agents.html each agent's section with its tools, model and turn cap. A summary page whose diff (see base
# above) changes only its hash is a warning. Details in scripts/check-site.py.
python3 scripts/check-site.py "$base" || fail site site "a skill or agent page differs from its source above"

# The script tests run side by side, at most one per CPU, each into its own log, printed in order once all end; the
# first failing one in that order names the failure. tests/guard.test.sh runs first and alone: it limits the guard's
# CPU time, which other processes on the same CPUs inflate. The copies tests/check.test.sh makes (CHECK_TEST_COPY)
# skip the stage, since the top-level run already ran it on the same code, unless a case sets CHECK_TEST_RUN_TESTS.
cpus=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)
if [ -z "${CHECK_TEST_COPY:-}" ] || [ -n "${CHECK_TEST_RUN_TESTS:-}" ]; then
  tests=() rest=()
  for t in tests/*.test.sh; do
    if [ -e "$t" ] && [ "$t" != tests/check.test.sh ]; then tests+=("$t"); fi
  done
  [ ${#tests[@]} -gt 0 ] || fail tests tests "no tests/*.test.sh"
  tlogs=$(mktemp -d)
  trap 'rm -rf "$tlogs"' EXIT
  one='sh "$2" > "$1/${2##*/}.log" 2>&1 || : > "$1/${2##*/}.failed"'
  for t in "${tests[@]}"; do
    if [ "$t" = tests/guard.test.sh ]; then sh -c "$one" sh "$tlogs" "$t"; else rest+=("$t"); fi
  done
  if [ ${#rest[@]} -gt 0 ]; then
    printf '%s\0' "${rest[@]}" | xargs -0 -n 1 -P "$cpus" sh -c "$one" sh "$tlogs"
  fi
  bad=
  for t in "${tests[@]}"; do
    cat "$tlogs/${t##*/}.log"
    [ -n "$bad" ] || [ ! -e "$tlogs/${t##*/}.failed" ] || bad=$t
  done
  rm -rf "$tlogs"
  trap - EXIT
  [ -z "$bad" ] || fail tests "$bad" "exited non-zero"
fi
# tests/check.test.sh runs the whole check once per case (minutes), so it runs only in CI or with CI=1, split into
# one shard per CPU (CHECK_TEST_SHARDS overrides), each in its own copy of the repository, run side by side.
if [ -e tests/check.test.sh ] && [ -n "${CI:-}" ]; then
  n=${CHECK_TEST_SHARDS:-$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)}
  [[ $n =~ ^[1-9][0-9]*$ ]] || fail tests tests/check.test.sh "CHECK_TEST_SHARDS=$n is not a positive number"
  # No more shards than case lines (a loop line runs several cases), so no shard is left empty.
  cases=$(grep -cE '^[[:space:]]*(run |if mine;)' tests/check.test.sh) || true
  [ "${cases:-0}" -ge 1 ] && [ "$n" -gt "$cases" ] && n=$cases
  logs=$(mktemp -d)
  pids=()
  # A cancelled or timed-out job (SIGINT, then SIGTERM) still shows what every shard printed so far, and stops each
  # shard with the checks it started (children first, so none is left running in its copy).
  # Exit 130 or 143 as a shell does for SIGINT or SIGTERM; `${pids[@]+...}` keeps bash 3.2 under `set -u` from
  # failing on an empty list when the signal lands before the first shard starts.
  killtree() { local c; for c in $(pgrep -P "$1" 2>/dev/null); do killtree "$c"; done; kill "$1" 2>/dev/null || true; }
  interrupted() {
    echo "tests/check.test.sh: interrupted; shard output so far:" >&2
    for f in "$logs"/*; do [ -f "$f" ] && cat "$f"; done
    for p in ${pids[@]+"${pids[@]}"}; do killtree "$p"; done
    rm -rf "$logs"
    exit "$1"
  }
  trap 'interrupted 130' INT
  trap 'interrupted 143' TERM
  for ((i = 1; i <= n; i++)); do
    CHECK_TEST_SHARD="$i/$n" sh tests/check.test.sh > "$logs/$i" 2>&1 &
    pids+=($!)
  done
  bad=0
  for ((i = 1; i <= n; i++)); do
    wait "${pids[i - 1]}" || bad=1
    cat "$logs/$i"
  done
  trap - INT TERM
  rm -rf "$logs"
  [ "$bad" -eq 0 ] || fail tests tests/check.test.sh "exited non-zero"
fi

# --strict fails on unknown or misspelled manifest keys and on any warning: a missing version, or a marketplace
# entry whose version differs from plugin.json.
for d in . plugin; do
  out=$(claude plugin validate "$d" --strict 2>&1) || { echo "$out" >&2; fail validate "$d" "claude plugin validate --strict failed above"; }
done
# The first released CHANGELOG.md section is the manifests' version, so a release that bumps one but not the other
# fails before its tag. CI checks the tag and an unbumped plugin/ change on a push to main. Details in scripts/check-release.py.
python3 scripts/check-release.py versions || fail release CHANGELOG.md "the versions above differ"

# Static lint of skills, hooks and manifests (.agnix.toml). CI sets up the pinned release; locally it runs when on PATH.
# AGNIX overrides the command (tests/check.test.sh points it at a missing binary).
agnix=${AGNIX:-agnix}
if command -v "$agnix" >/dev/null 2>&1; then
  "$agnix" --target claude-code --strict --config .agnix.toml . >&2 || fail agnix . "agnix --strict failed above"
elif [ -n "${CI:-}" ]; then
  fail agnix . "agnix not found; CI must set it up"
else
  echo "SKIP agnix: not found; CI runs it" >&2
fi

# Scan only what git tracks (or stages), not ignored local files. gitleaks is a prerequisite, so a missing one fails
# here and locally too. GITLEAKS overrides the command (tests/check.test.sh points it at a missing binary).
gitleaks=${GITLEAKS:-gitleaks}
command -v "$gitleaks" >/dev/null 2>&1 || fail gitleaks . "gitleaks not found; install it (docs/development.md lists the prerequisites)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
files | rsync -a --from0 --files-from=- . "$tmp"
"$gitleaks" dir --no-banner --redact "$tmp" || fail gitleaks . "gitleaks found a secret above, or could not run"

# Static security scan of the shipped skills with Cisco skill-scanner (D32): static analyzers only, no LLM and no
# network; policy and reviewed suppressions in .skill-scanner.yaml. It scans the tracked copy above, so a local
# __pycache__ is not read. CI installs the pinned release; locally it runs when on PATH. SKILL_SCANNER overrides
# the command; the copies tests/check.test.sh makes (CHECK_TEST_COPY) skip it, about 5 s each, unless a case sets SKILL_SCANNER.
scanner=${SKILL_SCANNER:-skill-scanner}
if [ -n "${CHECK_TEST_COPY:-}" ] && [ -z "${SKILL_SCANNER:-}" ]; then
  :
elif command -v "$scanner" >/dev/null 2>&1; then
  "$scanner" scan-all "$tmp/plugin/skills" --recursive --policy .skill-scanner.yaml --fail-on-severity high \
    --format summary >&2 || fail skill-scanner plugin/skills "skill-scanner found a high or critical finding above, or could not run"
elif [ -n "${CI:-}" ]; then
  fail skill-scanner . "skill-scanner not found; CI must set it up"
else
  echo "SKIP skill-scanner: not found; CI runs it" >&2
fi

# Workflow audit: actionlint (syntax, expressions, shellcheck on run steps) and zizmor (offline, medium or higher:
# injection, excessive permissions, unpinned actions) over .github/workflows and dependabot.yml. CI installs both pinned releases;
# locally each runs when on PATH. ACTIONLINT and ZIZMOR override the commands; the copies tests/check.test.sh makes
# (CHECK_TEST_COPY) skip the stage unless a case sets one of them.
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
