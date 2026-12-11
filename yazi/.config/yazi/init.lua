-- The file picker (portal/.config/xdg-desktop-portal-termfilechooser/
-- yazi-picker.sh) opens yazi one level above the folder it last saved to and
-- sets this, so that folder starts highlighted rather than entered: Enter
-- saves into it, l goes inside to pick a spot next to a file.
local reveal = os.getenv("YAZI_PICKER_REVEAL")
if reveal then
	ya.emit("reveal", { reveal })
end

-- Each directory remembers the sort, linemode and hidden-files setting last
-- picked in it (pref-by-location, pinned in package.toml); keymap.toml has
-- every , m and . key save after it changes something. Anywhere with nothing
-- saved falls back to yazi.toml. The save file goes to the state dir, not the
-- plugin's default of ~/.config/yazi: that is a symlink into the dotfiles, and
-- every re-sort would turn up as a diff there.
require("pref-by-location"):setup({
	save_path = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/yazi/pref-by-location",
	no_notify = true,
})
