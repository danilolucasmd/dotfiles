#!/bin/sh
# c p: send the selected files (or the hovered one) to the phone over KDE
# Connect, which lands them in the phone's Downloads. Goes to the first device
# that is paired and reachable right now; there is only the one phone, and a
# picker for a single entry would be one more keypress for nothing.
#
# Feedback goes through notify-send because yazi's `shell` runs this in the
# background with nowhere visible to print.
device=$(kdeconnect-cli -a --id-only 2>/dev/null | head -n 1)
if [ -z "$device" ]; then
	notify-send -a "KDE Connect" "No phone reachable" "Pair it, or check it is on the same network."
	exit 1
fi

sent=0
for f in "$@"; do
	kdeconnect-cli -d "$device" --share "$f" && sent=$((sent + 1))
done

name=$(kdeconnect-cli -a --id-name-only 2>/dev/null | sed -n "s/^$device //p")
if [ "$sent" -eq 1 ]; then
	notify-send -a "KDE Connect" "Sent to ${name:-the phone}" "$(basename "$1")"
else
	notify-send -a "KDE Connect" "Sent to ${name:-the phone}" "$sent files"
fi
