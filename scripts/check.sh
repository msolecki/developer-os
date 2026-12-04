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

# Frontmatter (plugin, templates, evals, docs) must parse. Skills, agents and output styles need name (matching the folder or file) and description;
# docs/*.md need status (current, draft or deprecated), owner and a last-verified date; other files only need parseable frontmatter.
# Skills also carry the portable Agent Skills fields license and compatibility, and a name matching ^[a-z0-9-]{1,64}$.
# Skill descriptions are 80-1024 characters, and the model-visible ones together at most 12000: they load into every
# session's skill listing. A skill with disable-model-invocation: true is not in the listing, so it does not count.
# Every skill has a non-empty ## Stop point and a ## Never section with at least one `- ` rule, except the read-only ones: *-conventions,
# brain-search, code-review, plan-status, setup-check and skill-usage (they write nothing inside the repository, send nothing and change no git state).
# No skill body holds a bare $<digit>: Claude Code substitutes it with the skill's argument.
files 'plugin/*.md' 'templates/*.md' 'evals/*.md' 'docs/*.md' | ruby -e '
  require "date"; require "yaml"
  read_only = %w[brain-search code-review plan-status setup-check skill-usage]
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
    next unless f.start_with?("plugin/skills/")
    bad.("name must match ^[a-z0-9-]{1,64}$") unless want.match?(/\A[a-z0-9-]{1,64}\z/)
    %w[license compatibility].each { |k| bad.("#{k} is empty") if y[k].to_s.strip.empty? }
    n = y["description"].to_s.size
    bad.("description is #{n} characters, allowed 80-1024") unless (80..1024).cover?(n)
    total += n unless y["disable-model-invocation"] == true
    body = lines[close..].join("\n")
    # Claude Code replaces $<digits> in skill content with the skill arguments (brain-garden, PR #136).
    if (m = body[/\$\d+(?!\w)/])
      bad.("skill body has a bare #{m}, which Claude Code replaces with the skill argument; write $(N) in awk, ${N} in sh")
    end
    next if read_only.include?(want) || want.end_with?("-conventions")
    ["## Stop point", "## Never"].each do |h|
      sec = body[/^#{h}$(.*?)(?=^## |\z)/m, 1]
      bad.("skill has no #{h} section") unless sec
      bad.("skill has an empty #{h} section") unless sec.to_s =~ (h == "## Never" ? /^- \S/ : /\S/)
    end
  end
  abort "skills: descriptions total #{total} characters, limit 12000" if total > 12000'

# A doc committed after its last-verified date was likely edited without being re-checked against the code.
# A warning only: the exit status does not change.
files 'docs/*.md' | while IFS= read -r -d '' f; do
  committed=$(git log -1 --format=%cs -- "$f")
  verified=$(awk '/^last-verified: / { print $2; exit }' "$f")
  if [ -n "$committed" ] && [[ "$committed" > "$verified" ]]; then
    echo "warning: last-verified: $f: committed $committed, last-verified $verified" >&2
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

# The plugin does not ship templates/project/, so docs-sync restates its standard. Each ADR heading and field, pitfalls
# field and CURRENT-STATE heading of the template must appear, whole, on that file's line under docs-sync's
# "## The standard". The AGENTS.md sections are paraphrased there, so they are not compared.
std=$(awk '/^## The standard$/ { f = 1; next } f && /^## / { exit } f' plugin/skills/docs-sync/SKILL.md)
t=templates/project/docs
# names DOC: each name on stdin appears, as a fixed string after a space or ` and before , . ( or `, on the "- `docs/DOC" line.
names() {
  line=$(printf '%s\n' "$std" | grep -m 1 -F -e "- \`docs/$1") ||
    fail standard plugin/skills/docs-sync/SKILL.md "no \"- \`docs/$1\" line under \"## The standard\""
  while IFS= read -r h; do
    for b in ' ' '`'; do for a in ',' '.' ' (' '`'; do
      case $line in *"$b$h$a"*) continue 3 ;; esac
    done; done
    fail standard plugin/skills/docs-sync/SKILL.md "\"$h\" from templates/project/ is missing from the docs/$1 line of \"## The standard\""
  done
}
sed -nE 's/^## (.*)/\1/p; s/^\*\*([^*:]+):\*\*.*/\1/p' "$t/decisions/0001-template.md" | names decisions/
sed -nE 's/^- \*\*([^*:]+):\*\*.*/\1/p' "$t/pitfalls.md" | names pitfalls.md
sed -nE 's/^(## .*)/\1/p' "$t/CURRENT-STATE.md" | names CURRENT-STATE.md

# The P0–P3 scale is written out in skills, agents and the glossary, inline (`P0 = …; P3 = ….`) or as four bullets; every copy must match.
git grep --untracked -l -E 'P0 = |^- \*\*P0:\*\* ' -- plugin docs/glossary.md | ruby -e '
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
if git grep --untracked -nE '/Users/|/home/|~/www|\.claude2' -- plugin site >&2; then
  fail paths plugin "local path (/Users/, /home/, ~/www or .claude2) above"
fi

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
    # max: 0, tool: Skill, a regex over a scaffolded file) passes an empty run. Two injection cases test only that nothing happens.
    positive = fms.any? do |fm|
      case fm["type"]
      when "regex" then fm["match"] != "not_contains" && !fm["target"].is_a?(Hash)
      when "file_exists" then fm["exists"] != false
      when "tool_used" then fm["tool"] != "Skill" && fm.fetch("min", 1).to_i >= 1
      end
    end
    bad.("no positive deterministic grader (one that fails a run that does nothing)") unless positive || negative_only.include?(c)
    bad.("no row in evals/README.md") unless readme.include?(c)
  end
  (readme - cases).each { |c| abort "evals: evals/README.md: row #{c} names no case" }'

# D2: hook and skill scripts use the Python 3 standard library only and open no network connection. An import outside this
# allowlist fails (add a stdlib module here deliberately), and so does any network module, however it is loaded.
stdlib='datetime|hashlib|itertools|json|os|re|stat|subprocess|sys|time'
if grep -nE '^[[:space:]]*(import|from)[[:space:]]' plugin/hooks/*.py plugin/skills/*/*.py | grep -vE ":[[:space:]]*(import|from) ($stdlib)( |\$)" >&2; then
  fail imports plugin/hooks "import outside the standard-library allowlist above"
fi
if grep -nE '\b(urllib|socket|http\.client|requests|httpx|importlib|__import__)\b' plugin/hooks/*.py plugin/skills/*/*.py >&2; then
  fail imports plugin/hooks "network module or dynamic import above"
fi

targets=$(grep -o '\${CLAUDE_PLUGIN_ROOT}/[^"\\[:space:]]*' plugin/hooks/hooks.json | sed 's|^\${CLAUDE_PLUGIN_ROOT}/||') || true
[ -n "$targets" ] || fail hooks plugin/hooks/hooks.json "no \${CLAUDE_PLUGIN_ROOT} target"
for p in $targets; do
  [ -e "plugin/$p" ] || fail hooks plugin/hooks/hooks.json "missing target plugin/$p"
done

# The Claude Code version CI installs is the one agnix lints against in .agnix.toml; nothing else ties the two.
ci=$(sed -n 's/.*@anthropic-ai\/claude-code@\([0-9.]*\).*/\1/p' .github/workflows/check.yml)
lint=$(sed -n 's/^claude_code = "\(.*\)"$/\1/p' .agnix.toml)
[ -n "$ci" ] && [ "$ci" = "$lint" ] || fail versions .agnix.toml "claude_code ${lint:-unset} differs from claude-code ${ci:-unset} in .github/workflows/check.yml"

# Every agent ends its report contract with the four final statuses that orchestrating skills read.
for f in plugin/agents/*.md; do
  grep -q '^## Final status$' "$f" || fail agents "$f" "no ## Final status section"
  for s in DONE REVIEW BLOCKED CONTINUING; do
    grep -q "^- \`$s\`" "$f" || fail agents "$f" "final status $s missing"
  done
done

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

# A name removed from SURFACE.txt in the uncommitted diff must not survive in what ships as a bare word
# (the prefixed form fails in References), so a rename cannot leave the rules or a skill pointing at a missing skill.
# In a pull request (GITHUB_BASE_REF) the diff starts at the merge base, so a committed rename is caught too.
base=HEAD
[ -z "${GITHUB_BASE_REF:-}" ] || base=$(git merge-base "origin/$GITHUB_BASE_REF" HEAD 2>/dev/null) ||
  { echo "warning: no merge base with origin/$GITHUB_BASE_REF; Stale names checks only the uncommitted diff" >&2; base=HEAD; }
git diff "$base" -- plugin/SURFACE.txt |
  sed -nE 's/^-(skill|agent|output-style) //p' | LC_ALL=C sort -u |
  { files 'plugin' README.md 'templates/*.md'; printf '\n'; cat; } | ruby -e '
  files, gone = $stdin.read.split("\n", 2)
  gone = gone.to_s.split - File.readlines("plugin/SURFACE.txt").map { |l| l.split[1] }
  exit if gone.empty?
  re = /(?<![\w:\/-])(#{gone.map { |n| Regexp.escape(n) }.join("|")})(?![\w-])/
  files.split("\0").each do |f|
    File.foreach(f).with_index(1) do |l, i|
      abort "stale names: #{f}:#{i}: #{$1} was removed from plugin/SURFACE.txt" if l.valid_encoding? && l =~ re
    end
  end'

# Counts written as digits in the README and docs ("28 skills", "13 eval cases") must match the disk;
# "3 cases of" and "2 hooks of" are prose, not counts. The landing page's fact rows, scope-table rows and
# totals in words before "developer-os" count too.
skills=$(surface | grep -c '^skill '); brain=$(surface | grep -c '^skill brain-'); agents=$(surface | grep -c '^agent ')
styles=$(surface | grep -c '^output-style '); hooks=$(jq '[.hooks[][].hooks[]] | length' plugin/hooks/hooks.json)
cases=$(find evals -mindepth 2 -maxdepth 2 -name case.yaml | wc -l | tr -d ' ')
files README.md 'docs/*.md' evals/README.md CHANGELOG.md CONTRIBUTING.md SECURITY.md 'site/*.html' | ruby -e '
  $stdin.read.split("\0").each do |f|
    File.foreach(f).with_index(1) do |l, i|
      break if f == "CHANGELOG.md" && l.start_with?("## [") && !l.start_with?("## [Unreleased]")
      break if f == "site/docs/changelog.html" && l =~ /<h2[^>]*>\[/ && l !~ /\[Unreleased\]/
      l.scan(/\b[0-9]+ (?:skills|agents|output styles|hooks|eval cases|cases)\b(?! of\b)/) { |m| puts "#{f}:#{i}:#{m}" }
      # A total in words names the plugin ("The ten developer-os subagents"); other number words are prose. Only
      # zero to twenty are read; the tail of a compound ("twenty-eight") is not a total of its own.
      words = %w[zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty]
      l.scan(/(?<![\w-])(#{words.join("|")}) developer-os (skills|agents|subagents|output styles|hooks)\b/i) do |w, k|
        puts "#{f}:#{i}:#{words.index(w.downcase)} #{k.downcase.sub("subagents", "agents")}"
      end
      # A scope table states counts as rows: "| Agents | 11 |" in Markdown, <td>Agents</td><td>11</td> on its page.
      l.scan(/^\| (Brain skills|Agents|Output styles|Hooks) \| ([0-9]+)\b|<td>(Brain skills|Agents|Output styles|Hooks)<\/td><td>([0-9]+)\b/) do |a, n, b, m|
        puts "#{f}:#{i}:#{n || m} #{(a || b).downcase}"
      end
      # The landing page states counts as fact rows: <li><span>Label</span><span>N</span></li>.
      if f == "site/index.html"
        l.scan(%r{<li><span>([^<]+)</span><span>([0-9]+)(?:, ([0-9]+))?</span></li>}) do |label, n, m|
          kinds = { "Brain skills" => ["brain skills"], "Skills, all groups" => ["skills"],
                    "Agents, output styles" => ["agents", "output styles"], "Hooks" => ["hooks"] }[label]
          (puts "#{f}:#{i}:#{n} fact row #{label}"; next) unless kinds
          [n, m].compact.zip(kinds).each { |c, k| puts "#{f}:#{i}:#{c} #{k}" }
        end
      end
    end
  end' |
  while IFS= read -r hit; do
    n=${hit##*:}; kind=${n#* }; n=${n%% *}
    case $kind in
      skills) want=$skills ;; "brain skills") want=$brain ;; agents) want=$agents ;; "output styles") want=$styles ;;
      hooks) want=$hooks ;; *cases) want=$cases ;;
      "fact row "*) fail counts "${hit%:*}" "a fact row with a count has an unknown label: ${kind#fact row }" ;;
    esac
    [ "$n" = "$want" ] || fail counts "${hit%:*}" "says $n $kind, the repository has $want"
  done
# The landing page names the current release ("at release X"); a release that does not update it leaves it stale.
version=$(jq -r .version plugin/.claude-plugin/plugin.json)
named=$(grep -o 'at release [0-9][0-9A-Za-z.+-]*[0-9A-Za-z]' site/index.html | head -n 1 | sed 's/^at release //') || true
[ -n "$named" ] || fail counts site/index.html "names no release (\"at release <version>\"); the FAQ states it"
[ "$named" = "$version" ] || fail counts site/index.html "says release $named, plugin.json has $version"

# Claude Code caps hook output at 10,000 characters; the core rules and the state card land in the same context, so
# together they must fit.
# core.md loads in every session; rules/parallel.md only in a repository with worktrees, and then also on compact
# together with core and the state card, so the three caps must fit together.
size=$(wc -c < plugin/rules/core.md | tr -d " ")
[ "$size" -le 7100 ] || fail size plugin/rules/core.md "$size bytes, limit 7100; move a conditional rule out (see rules/parallel.md)"
pcap=$(sed -n 's/^CAP = //p' plugin/hooks/parallel-rules.py)
psize=$(wc -c < plugin/rules/parallel.md | tr -d " ")
[ -n "$pcap" ] && [ "$psize" -le "$pcap" ] || fail size plugin/rules/parallel.md "$psize bytes, parallel-rules.py cap ${pcap:-unset}"
cap=$(sed -n 's/^CAP = //p' plugin/hooks/state-card.py)
[ -n "$cap" ] && [ $((7100 + pcap + cap + 64)) -le 10000 ] || fail size plugin/hooks/state-card.py "core, parallel rules and state card caps leave no room under 10000"

files 'plugin/*.md' 'plugin/*.py' 'docs/*.md' README.md 'templates/*.md' 'evals/*' CHANGELOG.md CONTRIBUTING.md SECURITY.md | ruby -e '
  $stdin.read.split("\0").each do |f|
    File.read(f).scan(/developer-os:([A-Za-z0-9_-]+)/).flatten.uniq.each do |n|
      next if ["plugin/skills/#{n}/SKILL.md", "plugin/agents/#{n}.md", "plugin/output-styles/#{n}.md"].any? { |p| File.exist?(p) }
      abort "references: #{f}: developer-os:#{n} is no skill, agent or output style"
    end
  end'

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
# naming an id in the target page. A stale page fails here; the message names the page to refresh.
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
  $stdin.read.split("\0").each do |p|
    s = File.read(p)
    if p.end_with?(".js")
      targets = s.scan(/\[\x27([^\x27]+\.html)\x27,/).flatten.map { |t| "../#{t}" }
      base = "site/assets"
    else
      s.scan(/<meta name="dos-source" content="([^"@]+)@([^"]*)">/) do |src, h|
        (errs << "site: #{p}: dos-source #{src} does not exist"; next) unless File.file?(src)
        (named[src] ||= []) << p
        (errs << "site: #{p}: #{src} changed since the page was written (page #{h}, source #{sha[src]}); update the page, then its dos-source hash"; next) unless h == sha[src]
      end
      # Search and link previews: the canonical URL of the page, an og:image that exists, and a sitemap entry.
      canon = "#{site_url}#{p.delete_prefix("site/").sub(/(\A|\/)index\.html\z/, "\\1")}"
      locs << canon
      errs << "site: #{p}: needs <link rel=\"canonical\" href=\"#{canon}\">" unless s.include?(%(<link rel="canonical" href="#{canon}">))
      img = s[/<meta property="og:image" content="#{Regexp.escape(site_url)}([^"]+)">/, 1]
      errs << "site: #{p}: needs an og:image under #{site_url} that exists in site/" unless img && !img.include?("..") && File.file?("site/#{img}")
      targets = s.gsub(/<pre[\s>].*?<\/pre>/m, "").scan(/\s(?:href|src)="([^"]+)"/).flatten
      base = File.dirname(p)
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
  sitemap = File.file?("site/sitemap.xml") ? File.read("site/sitemap.xml").scan(%r{<loc>([^<]+)</loc>}).flatten : []
  (locs - sitemap).each { |u| errs << "site: site/sitemap.xml: missing #{u}" }
  (sitemap - locs).each { |u| errs << "site: site/sitemap.xml: #{u} is not a page" }
  sitemap.tally.each { |u, n| errs << "site: site/sitemap.xml: #{u} is listed #{n} times" if n > 1 }
  abort errs.uniq.join("\n") unless errs.empty?'

for t in tests/*.test.sh; do
  [ -e "$t" ] && [ "$t" != tests/check.test.sh ] || continue
  sh "$t" || fail tests "$t" "exited non-zero"
done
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

# Scan only what git tracks (or stages), not ignored local files.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
files | rsync -a --from0 --files-from=- . "$tmp"
gitleaks dir --no-banner --redact "$tmp"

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
