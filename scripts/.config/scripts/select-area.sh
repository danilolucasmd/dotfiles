#!/bin/env bash

# The selection the screenshot and screen-record binds share: drag an area,
# hover a window and click it, or drive it from the keyboard: hjkl walks
# the windows, F flips to the whole monitor, Enter takes whatever
# is selected and Escape cancels. Prints the choice on stdout and exits 1 on a
# cancel, so callers read it like they read slurp.
#
# This used to be slurp fed the window list on stdin, and stopped being it
# because slurp has no keyboard selection at all: Escape and a held Space are
# the only keys it reads. The overlay is now quickshell's (SelectionState.qml
# and modules/SelectionOverlay.qml), and this script is the bridge from a bind
# that wants an answer to a shell that only takes fire-and-forget IPC calls.
#
# The answer is either a grim/wf-recorder geometry, "<x>,<y> <w>x<h>" in global
# logical pixels, or "@<output>" for a whole monitor. The monitor goes by name
# so a scaled or rotated one needs no arithmetic here, same as the --full binds.

# Windows sitting on a workspace no monitor is displaying still come back from
# `hyprctl clients` with real coordinates, and a box there would select
# whatever happens to be drawn on top of it instead. Keep only the workspaces
# the monitors are actually showing.
#
# Sorted by focus history so that, where two windows overlap, the overlay finds
# the one most recently in front first; focusHistoryID 0 is the focused window,
# which is where the keyboard selection starts. Wrapped in an object because
# `qs ipc call` strips the brackets off an argument that starts with one.
visible=$(hyprctl -j monitors | jq -c '[.[].activeWorkspace.id]')
windows=$(hyprctl -j clients | jq -c --argjson visible "$visible" '
	[.[]
	| select(.mapped and (.hidden | not) and (.workspace.id | IN($visible[])))]
	| sort_by(.focusHistoryID)
	| {windows: map({x: .at[0], y: .at[1], w: .size[0], h: .size[1], focused: (.focusHistoryID == 0)})}
')

# An IPC call returns as soon as the overlay is up, long before anything is
# chosen, so the overlay writes its answer into a fifo instead. Opened
# read-write so neither end blocks on the open, which is what lets the read
# below time out and check the shell is still alive rather than hang forever
# behind a quickshell that died mid-selection.
tmp=$(mktemp -d)
fifo="$tmp/result"
mkfifo "$fifo"
exec 3<>"$fifo"

trap 'rm -rf "$tmp"' EXIT

qs ipc call selection start "$windows" "$fifo" >/dev/null || exit 1

until read -r -t 1 -u 3 result; do
	pgrep -x qs >/dev/null || exit 1
done

[ -n "$result" ] || exit 1
printf '%s\n' "$result"
