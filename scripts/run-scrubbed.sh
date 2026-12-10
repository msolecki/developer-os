#!/bin/sh
# Run a command without the caller's repository-location git variables and kill it after a time limit.
# Usage: sh scripts/run-scrubbed.sh SECONDS COMMAND [ARG...]
# A sandboxed worker sets GIT_OBJECT_DIRECTORY and GIT_ALTERNATE_OBJECT_DIRECTORIES: a test's fixture repositories
# would send their objects to the worker's repository. macOS has no `timeout`, so the limit is perl's alarm; a
# command killed by it exits 142 and the message below names the limit.
limit=$1
shift
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR \
  GIT_NAMESPACE GIT_PREFIX GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
perl -e 'alarm shift; exec @ARGV or die "exec $ARGV[0]: $!\n"' "$limit" "$@"
rc=$?
[ "$rc" -ne 142 ] || echo "$*: killed after $limit s (SIGALRM)" >&2
exit "$rc"
