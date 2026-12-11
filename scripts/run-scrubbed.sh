#!/bin/sh
# Run a command without the caller's repository-location git variables and kill it after a time limit.
# Usage: sh scripts/run-scrubbed.sh SECONDS COMMAND [ARG...]
# A sandboxed worker sets GIT_OBJECT_DIRECTORY and GIT_ALTERNATE_OBJECT_DIRECTORIES: a test's fixture repositories
# would send their objects to the worker's repository. macOS has no `timeout`, so the limit is perl's alarm. The
# command runs in a process group of its own; at the limit perl sends the group SIGTERM, and SIGKILL 2 s later, so a
# descendant of a hung test dies with it. A command killed by the limit exits 142 and the message below names it.
limit=$1
shift
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR \
  GIT_NAMESPACE GIT_PREFIX GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
perl -e '
  my $limit = shift;
  my $pid = fork;
  die "fork: $!\n" unless defined $pid;
  if (!$pid) { setpgrp(0, 0); exec @ARGV or die "exec $ARGV[0]: $!\n"; }
  setpgrp($pid, $pid);
  my $late = 0;
  $SIG{ALRM} = sub {
    if ($late) { kill "KILL", -$pid; return; }
    $late = 1;
    kill "TERM", -$pid;
    alarm 2;
  };
  alarm $limit;
  my $got;
  while (($got = waitpid($pid, 0)) < 0 && $!{EINTR}) { }
  my $st = $?;
  exit 142 if $late;
  exit($st & 127 ? 128 + ($st & 127) : $st >> 8);
' "$limit" "$@"
rc=$?
[ "$rc" -ne 142 ] || echo "$*: killed after $limit s (SIGALRM)" >&2
exit "$rc"
