--- @sync entry
-- Bound to Esc in keymap.toml. Sync so it runs on yazi's own thread and leaves
-- no task behind for quit to ask about.
return {
	entry = function()
		ya.emit("escape", {})
		if os.getenv("YAZI_PICKER") then
			ya.emit("quit", {})
		end
	end,
}
