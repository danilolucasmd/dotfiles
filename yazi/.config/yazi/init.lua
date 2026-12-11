-- The file picker (portal/.config/xdg-desktop-portal-termfilechooser/
-- yazi-picker.sh) opens yazi one level above the folder it last saved to and
-- sets this, so that folder starts highlighted rather than entered: Enter
-- saves into it, l goes inside to pick a spot next to a file.
local reveal = os.getenv("YAZI_PICKER_REVEAL")
if reveal then
	ya.emit("reveal", { reveal })
end

-- ~/Downloads opens as the preset's , M would leave it: last modified first,
-- with that time shown beside each entry, because the thing just saved is the
-- one being looked for. Everywhere else keeps the preset's alphabetical order
-- and bare listing. yazi has no per-directory sort setting, so this re-sorts
-- on every cd (which also fires for the starting directory). Emitting only
-- when something has to change leaves a manual , sort alone until the next cd.
local downloads = os.getenv("HOME") .. "/Downloads"
ps.sub("cd", function()
	local pref = cx.active.pref
	local sort, linemode = { "alphabetical", reverse = false }, "none"
	if tostring(cx.active.current.cwd) == downloads then
		sort, linemode = { "mtime", reverse = true }, "mtime"
	end
	if pref.sort_by ~= sort[1] or pref.sort_reverse ~= sort.reverse then
		ya.emit("sort", sort)
	end
	if pref.linemode ~= linemode then
		ya.emit("linemode", { linemode })
	end
end)
