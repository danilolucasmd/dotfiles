#!/bin/sh
# Called by xdg-desktop-portal-termfilechooser for every open and save dialog
# (see config). Based on the yazi-wrapper.sh the package ships, which runs yazi
# with --chooser-file and hands back whatever path Enter was pressed on.
#
# Opening is left as it was. Saving is reworked, because stock it is both
# confusing and dangerous: the portal drops a placeholder file full of
# instructions into the folder, and Enter on any existing file means "save
# over it", which once replaced a game dump with a download. Here, instead:
#
# - yazi starts one level up, with the suggested folder (the last one saved to)
#   highlighted, not entered. init.lua does the highlighting.
# - Enter on a folder saves into it.
# - Enter on a file saves beside it. The file itself is never the target.
#
# Either way the name is the one the app suggested, with " (1)", " (2)"...
# added if it is taken. The placeholder is off (create_help_file=0 in config),
# so nothing appears in the folder until the download does.

multiple="$1"
directory="$2"
save="$3"
path="$4"
out="$5"
debug="$6"
shift 6 # the rest is TERMCMD

set -e
[ "$debug" = 1 ] && set -x

if [ "$directory" = 1 ]; then
	"$@" yazi --chooser-file="$out" --cwd-file="$out.1" "$path"
	if [ ! -s "$out" ] && [ -s "$out.1" ]; then
		cat "$out.1" >"$out"
	fi
	rm -f "$out.1"
	exit 0
fi

if [ "$save" != 1 ]; then
	"$@" yazi --chooser-file="$out" "$path"
	exit 0
fi

name=$(basename "$path")
folder=$(dirname "$path")
YAZI_PICKER_REVEAL=$folder "$@" yazi --chooser-file="$out" "$(dirname "$folder")"

[ -s "$out" ] || exit 0
chosen=$(head -n 1 "$out")
if [ -d "$chosen" ]; then
	dir=$chosen
else
	dir=$(dirname "$chosen")
fi

target="$dir/$name"
if [ -e "$target" ]; then
	stem=${name%.*}
	ext=${name#"$stem"}
	if [ -z "$stem" ]; then
		stem=$name
		ext=
	fi
	i=1
	while [ -e "$dir/$stem ($i)$ext" ]; do
		i=$((i + 1))
	done
	target="$dir/$stem ($i)$ext"
fi
printf '%s\n' "$target" >"$out"
