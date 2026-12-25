#!/usr/bin/env bash
# Runs the integration test on a simulator or emulator, for CI:
#
#     tool/test_on_device.sh <device> <seconds>
#
# Now and then a new device never connects to the test, or Flutter cannot reach it. No test has run then,
# so that is a reason to try again, once. A test that fails is not.
set -uo pipefail

log=$(mktemp)
# macOS has no `timeout`. This also ends what the command started, and then the status is 142.
perl -e '
  my $seconds = shift;
  my $child = fork // die;
  if (!$child) { setpgrp; exec @ARGV or die }
  $SIG{ALRM} = sub { kill "KILL", -$child; exit 142 };
  alarm $seconds;
  waitpid $child, 0;
  exit($? & 127 ? 1 : $? >> 8);
' "$2" flutter test integration_test -d "$1" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
if [ "$status" -eq 142 ] || { [ "$status" -ne 0 ] && grep -q 'Failed to start Dart Development Service' "$log"; }; then
  echo 'The test could not reach the device. Trying again.'
  flutter test integration_test -d "$1"
  status=$?
fi
exit "$status"
