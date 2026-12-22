#!/bin/env bash

# Records what the computer plays and what the microphone hears, mixed into one
# mp3: a meeting, both sides of it, ready to hand to a transcriber. Pressing the
# bind again stops it, the same toggle screen-record.sh is.
#
# The running ffmpeg is found through a pidfile rather than pgrep: "ffmpeg" is
# far too common a process name to mean this recorder, and the bar's
# recording.sh reads the same file to tell the bar a recording is live.
pidfile="${XDG_RUNTIME_DIR:-/tmp}/audio-record.pid"
recording() { [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; }

# --ask "<app>": the shell saw an app start capturing the microphone, which is
# what joining a call looks like (AudioRecorderState.qml), and offers to record
# it. -w holds the notification's action open until it is answered, and the
# category is what NotificationsState.qml keys on to keep the popup up until
# then instead of letting it time out like an ordinary one.
# Checked again after the answer rather than toggling blind: super+U may have
# started a recording while the question sat there, and a toggle would stop it.
if [ "$1" = "--ask" ]; then
	answer=$(notify-send -w -c recording-prompt -a "Audio Recorder" -A record="Record" \
		"Call detected" "${2:-An app} is using the microphone. Record it?")
	[ "$answer" = record ] && ! recording && exec "$0"
	exit 0
fi

if recording; then
	# SIGINT, not TERM: ffmpeg treats it as "finish up", flushing the encoder
	# and writing the last frames, so the tail of the meeting is not lost.
	kill -INT "$(cat "$pidfile")"
	exit 0
fi

dir="$HOME/Music/Recordings"
# No colons in the name, unlike the screen recordings: these get uploaded to
# transcription services, and a colon is the character upload forms and
# Windows shares most often refuse.
file="$dir/$(date +%Y-%m-%d-%H%M%S).mp3"
mkdir -p "$dir"

# @DEFAULT_MONITOR@ is whatever the default output is playing and
# @DEFAULT_SOURCE@ the default input, both resolved once at start: switching
# outputs mid-recording keeps capturing the old one. normalize=0 because amix
# otherwise halves each input so their sum cannot clip, which leaves a voice
# call too quiet to transcribe well; speech from two sides rarely peaks at once.
# Mono 64k is plenty for speech and keeps an hour near 28 MB, under the 25 MB
# upload cap some transcription APIs have for meetings up to about 50 minutes.
ffmpeg -nostdin -hide_banner -loglevel error \
	-f pulse -i @DEFAULT_MONITOR@ \
	-f pulse -i @DEFAULT_SOURCE@ \
	-filter_complex "amix=inputs=2:duration=longest:normalize=0" \
	-ac 1 -c:a libmp3lame -b:a 64k \
	"$file" &
echo $! >"$pidfile"
wait $!
rm -f "$pidfile"

# Same shape as screen-record.sh's notification, so clicking it takes the same
# path pass in focus-sender.sh: yazi on the folder, with the file under the
# cursor. The app name keeps it out of the screenshot branch that opens tensaku.
[ -s "$file" ] && notify-send "Recording saved" \
	"Audio saved in <i>${file}</i>." \
	-t 5000 -a "Audio Recorder"
