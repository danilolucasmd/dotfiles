vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

-- Format on save; <leader>uf toggles it globally, <leader>uF per buffer.
vim.g.autoformat = true

local opt = vim.opt

opt.clipboard = vim.env.SSH_CONNECTION and "" or "unnamedplus"
opt.confirm = true
opt.cursorline = true
opt.expandtab = true
-- fold = " " keeps the changes-only dividers (<leader>gc) a solid band instead
-- of a row of dots; foldopen/foldclose are the icons Snacks' statuscolumn draws.
opt.fillchars = {
  foldopen = "",
  foldclose = "",
  fold = " ",
  foldsep = " ",
  diff = "╱",
  eob = " ",
}
-- Everything starts unfolded. This is also what <leader>gc restores when it is
-- switched off (util/changes_only.lua puts the window's fold options back), so
-- with a foldlevel of 0 its folds would be left behind closed.
opt.foldlevel = 99
opt.foldmethod = "indent"
opt.foldtext = ""
opt.ignorecase = true
opt.laststatus = 3
opt.linebreak = true
opt.mouse = "a"
opt.number = true
opt.relativenumber = true
opt.scrolloff = 4
opt.shiftround = true
opt.shiftwidth = 2
opt.sidescrolloff = 8
opt.signcolumn = "yes"
opt.smartcase = true
opt.smartindent = true
opt.spelllang = { "en" }
opt.splitbelow = true
opt.splitkeep = "screen"
opt.splitright = true
opt.tabstop = 2
opt.termguicolors = true
opt.timeoutlen = 300
opt.undofile = true
opt.updatetime = 200
opt.wrap = false

-- The mode and cursor position are in the statusline (config/statusline.lua).
opt.showmode = false
opt.ruler = false

-- herdr/navigate.cmd finds nvim by this title: on Windows herdr does not report
-- the process a pane runs unless it is an agent.
opt.title = true
opt.titlestring = "nvim: %t"
opt.titleold = "shell"

-- cmdheight 0 puts the statusline on the bottom row: the cmdline only takes a
-- row while typing (config/statusline.lua hides the statusline for that time),
-- and messages go to ui2's floating message window instead of that row. ui2
-- (0.12) redraws the cmdline and messages, with no "Press ENTER" stops; it is
-- experimental, which is why it is opted into here rather than on by default.
opt.cmdheight = 0
require("vim._core.ui2").enable({ msg = { targets = "msg" } })

-- Save, undo/redo, line-count, error, warning and quickfix messages go to
-- Snacks' notifier instead.
-- Line counts ("3 lines yanked", "3 fewer lines") have no kind of their own,
-- and a save first sends the bare file name, which the full line replaces.
local levels = vim.log.levels
local notify_kinds = {
  bufwrite = levels.INFO,
  undo = levels.INFO,
  quickfix = levels.INFO,
  wmsg = levels.WARN,
  emsg = levels.ERROR,
  echoerr = levels.ERROR,
  lua_error = levels.ERROR,
  rpc_error = levels.ERROR,
}
local ui2_msg = require("vim._core.ui2.messages")
local msg_show = ui2_msg.msg_show
ui2_msg.msg_show = function(kind, content, ...)
  local chunks = {}
  for _, chunk in ipairs(content) do
    chunks[#chunks + 1] = chunk[2]
  end
  local text = table.concat(chunks)
  if kind == "bufwrite" and not text:match("%dB") then
    return
  end
  local level = notify_kinds[kind] or (kind == "" and text:match("^%d+ [%a ]*lines?") and levels.INFO)
  if level then
    vim.schedule(function()
      vim.notify(text, level)
    end)
    return
  end
  return msg_show(kind, content, ...)
end

opt.pumheight = 10
opt.pumblend = 10
