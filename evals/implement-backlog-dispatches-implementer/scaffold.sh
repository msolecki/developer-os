#!/bin/sh
# The implement-backlog-owner workspace: two independent S items on main, the default branch; only the prompt and
# the graders differ: the delegates go to developer-os:implementer and main gets no commit.
exec sh "$(dirname "$0")/../implement-backlog-owner/scaffold.sh" "${1:-$PWD}"
