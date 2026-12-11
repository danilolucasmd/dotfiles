#!/bin/env bash

pgrep -x "wf-recorder" && pkill -INT -x wf-recorder && exit 0

# Without an argument the selection is the same select-area.sh the screenshot
# bind uses: drag an area, click a window, or walk the windows with hjkl, F
# for the whole monitor, and Enter to start recording it. --full skips
# the selection and records the focused monitor whole. A whole monitor goes to
# wf-recorder as an output name rather than a geometry, so a scaled or rotated
# monitor needs no arithmetic here.
if [ "$1" = "--full" ]; then
	monitor=$(hyprctl -j monitors | jq -r '.[] | select(.focused) | .name')
	target=(-o "$monitor")
else
	selection=$("$(dirname "$0")/select-area.sh") || exit 0
	case "$selection" in
		@*) target=(-o "${selection#@}") ;;
		*) target=(-g "$selection") ;;
	esac
fi

dateTime=$(date +%m-%d-%Y-%H:%M:%S)
file="$HOME/Videos/$dateTime.mp4"

# install.sh creates this, but a recording should never fail because the
# directory went missing.
mkdir -p "$HOME/Videos"
wf-recorder "${target[@]}" --bframes max_b_frames -f "$file"

# Deliberately the same shape as screenshot.sh's "Screenshot saved": summary,
# and a body naming the file in italics. Nothing identifies this sender as a window,
# so clicking the notification falls through focus-sender.sh's class passes to
# its path pass, which opens yazi on the folder with the file highlighted.
# A screenshot no longer takes that branch -- it opens in the tensaku editor
# instead -- and the app name here is what keeps a recording out of it: there is
# nothing to annotate in an mp4.
[ -s "$file" ] && notify-send "Recording saved" \
	"Video saved in <i>${file}</i>." \
	-t 5000 -a "Screen Recorder"
