-- Options first: mapleader has to exist before any plugin registers a <leader>
-- key. The theme is set up before the rest so nothing draws in the default
-- colours, and snacks right after it, since most of what follows (keymaps
-- included) calls the `Snacks` global it defines.
require("config.options")
require("config.pack")
for _, name in ipairs({
  "theme",
  "snacks",
  "ui",
  "editor",
  "git",
  "lsp",
  "formatting",
  "treesitter",
  "trouble",
  "claudecode",
}) do
  require("plugins." .. name)
end
require("config.completion")
require("config.statusline").setup()
require("config.keymaps")
require("config.autocmds")
