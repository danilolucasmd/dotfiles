#!/usr/bin/env bash
# Run by hypridle's after_sleep_cmd. Relights the panel after a resume with a
# real DPMS off -> on cycle rather than a bare `dpms on`.
#
# The bare `dpms on` was not enough on the desktop: the nvidia-resume unit
# restores the mode itself at wake, so by the time hypridle runs the output is
# already "on" and Hyprland treats `dpms on` as a no-op. The HDMI link it brought
# up came up while the monitor, behind the KVM, was still in standby, and the
# monitor never locks onto it. Turning DPMS off and on clears the CRTC's ACTIVE
# and sets it again, which restarts the TMDS signal: the handshake the monitor
# needs, without disabling the monitor, which would shuffle its workspaces.
#
# When the cycle runs matters more than the cycle. A fixed `sleep 1` landed in
# the middle of the monitor waking up: after a KVM resume it drops and
# reasserts hotplug several times over ~20 seconds (seen at +1s, +7s and +21s),
# and a cycle inside that burst is lost with the link it was sent on. So this
# waits for the drm uevents to go quiet first, then cycles. Bounded, so a
# monitor that never stops flapping (or never appears) still gets a cycle.
#
# Each step goes to the journal (`journalctl -t wake-display`), because the next
# time this fails the timing is the only evidence there is.

QUIET=4
LIMIT=45

log() { logger -t wake-display "$*"; }
dpms() { hyprctl dispatch "hl.dsp.dpms({ action = \"$1\" })" >/dev/null; }

log "resumed, waiting for ${QUIET}s without drm hotplug (max ${LIMIT}s)"

start=$SECONDS
# udevadm prints its header immediately, so only lines naming a drm device
# count as hotplug activity.
coproc UDEV { exec udevadm monitor --kernel --subsystem-match=drm; }
while ((SECONDS - start < LIMIT)); do
  if read -r -t "$QUIET" line <&"${UDEV[0]}"; then
    [[ $line == "KERNEL["* ]] && log "hotplug at +$((SECONDS - start))s: $line"
  else
    break
  fi
done
kill "$UDEV_PID" 2>/dev/null

log "quiet at +$((SECONDS - start))s, cycling dpms"
dpms off
sleep 1
dpms on
