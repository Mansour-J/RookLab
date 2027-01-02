#!/usr/bin/env bash
# Runs the integration test on a simulator or emulator, for CI:
#
#     tool/test_on_device.sh <device> <seconds>
#
# Now and then a new device never connects to the test, or Flutter cannot reach it. No test has run then,
# so that is a reason to try again, once. A test that fails is not.
#
# Nobody else uses these devices, so the test may also do what would disturb somebody. See integration_test/pictures.dart.
set -uo pipefail

log=$(mktemp)
run_test() {
  # macOS has no `timeout`. This also ends what the command started, and then the status is 142.
  perl -e '
    my $seconds = shift;
    my $child = fork // die;
    if (!$child) { setpgrp; exec @ARGV or die }
    $SIG{ALRM} = sub { kill "KILL", -$child; exit 142 };
    alarm $seconds;
    waitpid $child, 0;
    exit($? & 127 ? 1 : $? >> 8);
  ' "$2" flutter test integration_test -d "$1" --dart-define=ALONE=true
}
if [[ $1 == emulator-* ]]; then
  python3 tool/android_user.py "$1" &
  trap "kill $!" EXIT
fi
run_test "$1" "$2" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
# A test that has passed is a `+1` here, and a `✅` on GitHub.
if [ "$status" -eq 142 ] || { [ "$status" -ne 0 ] &&
  grep -q -e 'Failed to start Dart Development Service' -e 'VmServiceDisappearedException' \
    -e 'Connecting to the VM Service timed out' "$log" &&
  ! grep -q -E '(^|[^0-9])\+[1-9]|✅' "$log"; }; then
  if [[ $1 == emulator-* ]]; then
    echo 'What the device says about crashes:'
    timeout 60 adb -s "$1" logcat -d -b crash -t 200
    timeout 60 adb -s "$1" logcat -d -t 2000 | grep -i -E 'rooklab|lowmemorykiller' | tail -n 60
    # The connection may be gone, and comes back by itself.
    timeout 120 adb -s "$1" wait-for-device
  fi
  echo 'The test could not reach the device. Trying again.'
  run_test "$1" "$2"
  status=$?
fi
exit "$status"
