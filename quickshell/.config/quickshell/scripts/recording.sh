#!/bin/bash

# The screen recorder is wf-recorder, which nothing else runs. The audio
# recorder is ffmpeg, which plenty of things run, so audio-record.sh leaves a
# pidfile instead, and its mtime is when the recording started. `text` is the
# screen recorder's dot alone: the audio recorder draws a live wave in its
# place (AudioRecorderState.qml), which no glyph can stand in for.
screen=false
audio=false
start=0
pgrep -x "wf-recorder" >/dev/null && screen=true
pidfile="${XDG_RUNTIME_DIR:-/tmp}/audio-record.pid"
if [ -f "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
  audio=true
  start=$(stat -c %Y "$pidfile")
fi

text=""
$screen && text=$''
printf '{"text":"%s","class":"recording","tooltip":"Recording screen","screen":%s,"audio":%s,"audioStart":%s}\n' \
  "$text" "$screen" "$audio" "$start"
