-- The file picker (portal/.config/xdg-desktop-portal-termfilechooser/
-- yazi-picker.sh) opens yazi one level above the folder it last saved to and
-- sets this, so that folder starts highlighted rather than entered: Enter
-- saves into it, l goes inside to pick a spot next to a file.
local reveal = os.getenv("YAZI_PICKER_REVEAL")
if reveal then
	ya.emit("reveal", { reveal })
end
