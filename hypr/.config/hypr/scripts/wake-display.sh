#!/usr/bin/env bash
# Run by hypridle's after_sleep_cmd. Relights the panel after a resume with a
# real DPMS off -> on cycle rather than a bare `dpms on`.
#
# The bare `dpms on` was not enough on the desktop: the nvidia-resume unit
# restores the mode itself at wake, so by the time hypridle runs the output is
# already "on" and Hyprland treats `dpms on` as a no-op. The HDMI link it brought
# up came up while the monitor, behind the KVM, was still in standby, and the
# monitor never locks onto it. Switching the KVM away and back fixed it because
# that drops the TMDS signal and starts it again, which is the handshake the
# monitor needs. Turning DPMS off and on does the same from the GPU side (it
# clears the CRTC's ACTIVE and sets it again), without the KVM and without
# disabling the monitor, which would shuffle its workspaces.
#
# The first sleep gives the monitor and the KVM time to come out of standby
# themselves; a cycle that lands while they are still asleep is the same
# missed handshake again. The second holds the signal off long enough for the
# monitor to notice it went away.

dpms() { hyprctl dispatch "hl.dsp.dpms({ action = \"$1\" })" >/dev/null; }

sleep 1
dpms off
sleep 1
dpms on
