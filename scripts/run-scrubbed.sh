#!/bin/sh
# Run a command without the caller's repository-location git variables and kill it after a time limit.
# Usage: sh scripts/run-scrubbed.sh SECONDS COMMAND [ARG...]
# A sandboxed worker sets GIT_OBJECT_DIRECTORY and GIT_ALTERNATE_OBJECT_DIRECTORIES: a test's fixture repositories
# would send their objects to the worker's repository. macOS has no `timeout`, so the limit is perl's alarm. The
# command runs in a process group of its own; at the limit perl sends the group SIGTERM, and SIGKILL 2 s later, so a
# descendant of a hung test dies with it (the group gets SIGKILL once the child is reaped, too). A command killed by
# the limit exits 142 and the message below names it. SIGINT, SIGTERM or SIGHUP to the perl process stops the group
# the same way, with SIGKILL 1 s later, and exits 130, 143 or 129: a nested run (a test that calls this script) killed
# by an outer one reaches its own group before the outer SIGKILL, 2 s after its SIGTERM, ends it. The shell execs perl,
# so the outer run's child is the inner perl itself, not a shell that dies first and lets the outer SIGKILL it early.
# The limit message comes from the run whose limit fired, not from an outer run whose command exited 142. A command that reads
# the terminal stops (SIGTTIN) until the limit, since its group is not the terminal's: run such a command directly.
limit=$1
shift
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR \
  GIT_NAMESPACE GIT_PREFIX GIT_CONFIG GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
exec perl -e '
  my $limit = shift;
  my $pid = fork;
  die "fork: $!\n" unless defined $pid;
  if (!$pid) { setpgrp(0, 0); exec @ARGV or die "exec $ARGV[0]: $!\n"; }
  setpgrp($pid, $pid);
  my ($late, $sig) = (0, 0);
  $SIG{ALRM} = sub {
    if ($late || $sig) { kill "KILL", -$pid; return; }
    $late = 1;
    kill "TERM", -$pid;
    alarm 2;
  };
  my %num = (HUP => 1, INT => 2, TERM => 15);
  for my $name (keys %num) {
    $SIG{$name} = sub {
      return if $sig;
      $sig = $num{$name};
      kill "TERM", -$pid;
      alarm 1;
    };
  }
  alarm $limit;
  my $got;
  while (($got = waitpid($pid, 0)) < 0 && $!{EINTR}) { }
  my $st = $?;
  if ($late || $sig) { kill "KILL", -$pid; }
  exit 128 + $sig if $sig;
  if ($late) { print STDERR "@ARGV: killed after $limit s (SIGALRM)\n"; exit 142; }
  exit($st & 127 ? 128 + ($st & 127) : $st >> 8);
' "$limit" "$@"
