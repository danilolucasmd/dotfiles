#!/bin/sh
# Alt+hjkl from herdr's [[keys.command]] binds: the vim-tmux-navigator idea for
# herdr. When nvim owns the focused pane, the chord is handed to it, and nvim's
# own <M-hjkl> (nvim/.config/nvim/lua/config/keymaps.lua) moves between its
# splits and calls `herdr pane focus` itself once it runs out of them. Anywhere
# else this is a plain herdr pane move.
#
# grep rather than jq on the process-info JSON: jq alone roughly tripled the
# cost of a keypress (~20ms against 5 to 10ms for the whole script, measured on
# herdr 0.9.5). An earlier herdr took ~100ms for process-info, which is why this
# was once abandoned; see README section 7.

case "$1" in
left) key=h ;;
down) key=j ;;
up) key=k ;;
right) key=l ;;
*) exit 2 ;;
esac

info=$(herdr pane process-info --current) || exit 1
if printf '%s' "$info" | grep -q '"name":"nvim"'; then
	pane=$(printf '%s' "$info" | grep -o '"pane_id":"[^"]*"' | cut -d'"' -f4)
	exec herdr pane send-keys "$pane" "alt+$key"
fi
exec herdr pane focus --direction "$1" --current
