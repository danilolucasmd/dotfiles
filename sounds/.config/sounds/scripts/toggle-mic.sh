#!/bin/bash

# Mutes every input, not just the default one: apps like Discord pick their own
# input device, so toggling only @DEFAULT_SOURCE@ could leave the mic live there.
# The default source decides the direction so all inputs end up in the same state.
# Monitor sources are output loopbacks, not microphones, so they are left alone.

if pactl get-source-mute @DEFAULT_SOURCE@ | grep -q "yes"; then
  target=0
else
  target=1
fi

pactl list short sources | awk '$2 !~ /\.monitor$/ { print $2 }' | while read -r source; do
  pactl set-source-mute "$source" "$target"
done

if [ "$target" = 1 ]; then
  paplay ~/.config/sounds/mic-off.mp3
else
  paplay ~/.config/sounds/mic-on.mp3
fi
