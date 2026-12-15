vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

-- Format on save; <leader>uf toggles it globally, <leader>uF per buffer.
vim.g.autoformat = true

local opt = vim.opt

opt.autowrite = true
opt.clipboard = vim.env.SSH_CONNECTION and "" or "unnamedplus"
opt.conceallevel = 2
opt.confirm = true
opt.cursorline = true
opt.expandtab = true
opt.fillchars = {
  foldopen = "",
  foldclose = "",
  fold = " ",
  foldsep = " ",
  diff = "╱",
  eob = " ",
}
opt.foldlevel = 99
opt.foldmethod = "indent"
opt.foldtext = ""
opt.formatoptions = "jcroqlnt"
opt.grepformat = "%f:%l:%c:%m"
opt.grepprg = "rg --vimgrep"
opt.ignorecase = true
opt.inccommand = "nosplit"
opt.jumpoptions = "view"
opt.laststatus = 3
opt.linebreak = true
opt.list = true
opt.mouse = "a"
opt.number = true
opt.pumblend = 10
opt.pumheight = 10
opt.relativenumber = true
opt.scrolloff = 4
opt.shiftround = true
opt.shiftwidth = 2
opt.shortmess:append({ W = true, I = true, c = true, C = true })
opt.sidescrolloff = 8
opt.signcolumn = "yes"
opt.smartcase = true
opt.smartindent = true
opt.smoothscroll = true
opt.spelllang = { "en" }
opt.splitbelow = true
opt.splitkeep = "screen"
opt.splitright = true
opt.tabstop = 2
opt.termguicolors = true
opt.timeoutlen = 300
opt.undofile = true
opt.undolevels = 10000
opt.updatetime = 200
opt.virtualedit = "block"
opt.winminwidth = 5
opt.wrap = false

-- The bundled markdown ftplugin forces 4-space indents.
vim.g.markdown_recommended_style = 0

-- ui2 (0.12) redraws the cmdline and messages: no "Press ENTER" stops, and the
-- cmdline is highlighted as it is typed. It replaced noice.nvim. Experimental
-- for now, which is why it is opted into here rather than on by default.
-- cmdheight 0 puts the statusline on the bottom row, as it was under noice: the
-- cmdline only takes a row while typing, and messages go to ui2's floating
-- message window instead of that row.
opt.cmdheight = 0
-- The mode and cursor position are in the statusline (config/statusline.lua).
opt.showmode = false
opt.ruler = false
require("vim._core.ui2").enable({ msg = { targets = "msg" } })
