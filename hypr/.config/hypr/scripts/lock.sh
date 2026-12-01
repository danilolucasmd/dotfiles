#!/bin/bash

# The one way this machine locks: every caller (hypridle, the lid, super+Escape,
# the power panel) runs this instead of hyprlock directly.
#
# hyprlock has died under the lock after a resume through the KVM: the monitor
# is unplugged for the whole suspend and comes back with the wake, and hyprlock
# did not survive it. Hyprland then shows its "lockscreen app died" screen and
# the session is only recoverable from a tty. Two things stop that here:
#
#   * misc.allow_session_lock_restore in hyprland.lua lets a new hyprlock take
#     over a lock whose client is gone, which Hyprland refuses by default.
#   * This loop relaunches it. hyprlock exits 0 only on a real unlock; a crash
#     is a signal or an error code, and those go round again. Bounded, so a
#     hyprlock that cannot start at all does not spin forever.
#
# Its output goes to the journal (`journalctl -t hyprlock`), so the next death
# leaves a reason behind; launched from hypridle it went nowhere.

pidof -q hyprlock && exit 0

for _ in 1 2 3 4 5; do
  hyprlock 2>&1 | systemd-cat -t hyprlock
  status=${PIPESTATUS[0]}
  ((status == 0)) && exit 0
  # No pause before the retry: until a new client holds the lock, Hyprland
  # shows its crash screen, and every moment of that is visible.
  logger -t lock.sh "hyprlock exited with status $status, relaunching"
done
exit 1
