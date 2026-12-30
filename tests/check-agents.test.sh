#!/bin/sh
# Tests scripts/check-agents.py, which the Agents stage of scripts/check.sh runs: each agent's tools: line
# against the guard's READ_ONLY (and, once defined, WRITERS) set and the guard docstring's list.
# Run from the repository root: sh tests/check-agents.test.sh
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
. "$(dirname "$0")/lib.sh" || exit 1
script=$(cd "$(dirname "$0")/.." && pwd)/scripts/check-agents.py

# agent NAME TOOLS: writes plugin/agents/NAME.md with that tools: line (none when TOOLS is "-").
agent() {
  { echo ---; echo "name: $1"; [ "$2" = - ] || echo "tools: $2"; echo ---; } > "$T/plugin/agents/$1.md"
}
# guard SET DOCLIST [EXTRA]: writes plugin/hooks/guard.py with READ_ONLY = SET, the docstring list DOCLIST, and EXTRA.
guard() {
  printf '"""Guard.\n\nInside the read-only agents (%s; `agent_type` is ...) a Bash call asks.\n"""\nREAD_ONLY = %s\n%s\n' \
    "$2" "$1" "${3:-}" > "$T/plugin/hooks/guard.py"
}
# expect NAME WANT(pass|fail) TEXT: runs the script on the fixture, then resets it.
expect() {
  out=$(python3 "$script" "$T" 2>&1) && got=pass || got=fail
  case $out in *"$3"*) ;; *) got="$got without '$3'" ;; esac
  if [ "$got" = "$2" ]; then echo "ok   check-agents: $1"; else echo "FAIL check-agents: $1: expected $2, got $got" >&2; printf '%s\n' "$out" >&2; failed=1; fi
  base
}
base() {
  rm -rf "$T/plugin" && mkdir -p "$T/plugin/agents" "$T/plugin/hooks"
  agent scout 'Read, Grep, Glob, Bash'
  agent verifier 'Read, Grep, Glob'
  agent qa-expert 'Read, Bash, Write, Edit'
  guard '{"scout"}' scout
}

base
expect "the base fixture passes" pass ""
agent auditor 'Read, Bash'
expect "a Bash-only agent outside READ_ONLY fails" fail "agents: plugin/agents/auditor.md: has Bash and no file-writing tool, so it belongs in READ_ONLY"
agent auditor -
expect "an agent without tools: inherits Bash and the writers" pass ""
agent auditor '[Read, "Bash"]'
expect "a flow-list Bash agent outside READ_ONLY fails" fail "plugin/agents/auditor.md: has Bash and no file-writing tool"
agent auditor 'Read, Bash(git log:*)'
expect "a Bash(pattern) agent outside READ_ONLY fails" fail "plugin/agents/auditor.md: has Bash and no file-writing tool"
printf -- '---\nname: auditor\ntools:\n  - Read\n  - Bash\n---\n' > "$T/plugin/agents/auditor.md"
expect "a block-list Bash agent outside READ_ONLY fails" fail "plugin/agents/auditor.md: has Bash and no file-writing tool"
printf -- '---\nname: auditor\ntools: Read, Grep,\n  Bash, Edit\n---\n' > "$T/plugin/agents/auditor.md"
expect "a tools: value folded onto a continuation line fails" fail "plugin/agents/auditor.md: the tools: field names no tool this check can read, or continues on a line that is not a '- ' item"
agent auditor '[]'
expect "a tools: field with no readable name fails" fail "plugin/agents/auditor.md: the tools: field names no tool"
guard '{"scout", "ghost"}' 'scout, ghost'
expect "a READ_ONLY name with no agent file fails" fail "READ_ONLY names ghost, which has no plugin/agents/ghost.md"
guard '{"scout", "qa-expert"}' 'scout, qa-expert'
expect "a READ_ONLY agent with Edit fails" fail "plugin/agents/qa-expert.md: is in READ_ONLY but has Edit, Write"
guard '{"scout"}' 'scout,
verifier'
expect "a docstring list that differs from READ_ONLY fails" fail "the docstring's read-only agents (scout, verifier) differ from READ_ONLY (scout)"
guard '{"scout"}' ''
rm "$T/plugin/hooks/guard.py"
printf 'READ_ONLY = {"scout"}\n' > "$T/plugin/hooks/guard_core.py"
expect "READ_ONLY in a moved module without the docstring list fails" fail "guard_core.py: the docstring has no \"read-only agents (...)\" list"
printf 'READ_ONLY = {"x"}\n' > "$T/plugin/hooks/other.py"
expect "a second READ_ONLY fails" fail "want one READ_ONLY"
guard '{"scout"}' scout 'WRITERS = {"qa-expert"}'
expect "WRITERS that names every Bash writer passes" pass ""
guard '{"scout"}' scout 'WRITERS = {"verifier"}'
expect "a Bash writer outside a defined WRITERS fails" fail "plugin/agents/qa-expert.md: has Bash and a file-writing tool, so it belongs in WRITERS"

[ "$failed" -eq 0 ] && echo "check-agents: all passed"
exit "$failed"
