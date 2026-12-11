#!/bin/sh
# Compiles every eval grader pattern as the eval runner does, with JavaScript's RegExp, and tests its samples.
# Usage: sh scripts/eval-graders.sh [EVALS_DIR] (default evals). Prints one line per problem; exits 1 on any.
# Needs ruby (to read the YAML frontmatter) and node.
dir=${1:-evals}
ruby -rjson -ryaml -e '
  dir = ARGV[0]
  errs = []
  graders = {}
  Dir.glob("#{dir}/*/graders/*.md").sort.each do |g|
    t = File.read(g)
    fm = t[/\A---\n(.*?)^---$/m, 1]
    y = (YAML.safe_load(fm) rescue nil) if fm
    next unless y.is_a?(Hash)
    pattern, flags = case y["type"]
                     when "regex" then [t.sub(/\A---\n.*?^---\n/m, "").strip, y["flags"].to_s]
                     when "tool_used" then [y["input_match"].to_s, ""] if y.key?("input_match")
                     end
    next unless pattern
    (errs << "#{g}: empty pattern"; next) if pattern.empty?
    graders[g] = { "file" => g, "pattern" => pattern, "flags" => flags, "regex" => y["type"] == "regex", "match" => [], "no_match" => [] }
  end
  Dir.glob("#{dir}/*/grader-samples/*.json").sort.each do |s|
    g = s.sub(%r{/grader-samples/([^/]+)\.json\z}, "/graders/\\1.md")
    (errs << "#{s}: names no regex or input_match grader (#{g})"; next) unless graders[g]
    y = (JSON.parse(File.read(s)) rescue nil)
    ok = y.is_a?(Hash) && !y.empty? && (y.keys - %w[match no_match]).empty? &&
         y.values.all? { |v| v.is_a?(Array) && v.all? { |x| x.is_a?(String) } }
    (errs << "#{s}: must be an object of \"match\" and \"no_match\" lists of strings"; next) unless ok
    graders[g]["match"] = y.fetch("match", []); graders[g]["no_match"] = y.fetch("no_match", [])
  end
  # A release-tagged case needs one match and one no_match sample for each regex grader (not tool_used, not llm).
  graders.each do |g, v|
    next unless v["regex"]
    cy = (YAML.safe_load(File.read(File.join(File.dirname(File.dirname(g)), "case.yaml"))) rescue nil)
    next unless cy.is_a?(Hash) && Array(cy["tags"]).include?("release")
    next unless v["match"].empty? || v["no_match"].empty?
    errs << "#{g}: a release case needs grader samples with a match and a no_match (#{g.sub(%r{/graders/([^/]+)\.md\z}, "/grader-samples/\\1.json")})"
  end
  puts JSON.generate({ "errors" => errs, "graders" => graders.values })
' "$dir" | node -e '
  const d = JSON.parse(require("fs").readFileSync(0, "utf8"));
  const bad = d.errors.slice();
  for (const g of d.graders) {
    let re;
    try { re = new RegExp(g.pattern, g.flags); } catch (e) { bad.push(g.file + ": " + e.message); continue; }
    const test = (s) => { re.lastIndex = 0; return re.test(s); };
    for (const s of g.match) if (!test(s)) bad.push(g.file + ": does not match its sample " + JSON.stringify(s));
    for (const s of g.no_match) if (test(s)) bad.push(g.file + ": matches its no_match sample " + JSON.stringify(s));
  }
  for (const b of bad) console.log("evals: " + b);
  process.exit(bad.length ? 1 : 0);
'
