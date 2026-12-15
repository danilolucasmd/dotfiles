-- The general keymaps. Plugin-specific ones sit with their plugin: LSP in
-- plugins/lsp.lua, the git diff toggles in plugins/git.lua, Claude in
-- plugins/claudecode.lua, surround in plugins/editor.lua. The full list is in
-- the README beside this config.
local map = vim.keymap.set

-- Movement ------------------------------------------------------------------

-- Arrow keys do nothing outside Insert mode. Insert keeps them, since leaving
-- it just to move a few characters costs more than it saves.
for _, key in ipairs({ "<Up>", "<Down>", "<Left>", "<Right>" }) do
  map("", key, "<Nop>", { silent = true })
end

-- Ctrl+hjkl does nothing, to break the old habit of moving between splits with
-- it. Unmapping would not be enough: nvim's own <C-h>/<C-j> still move the
-- cursor and <C-l> redraws, so a reflexive press would silently do those.
for _, key in ipairs({ "<C-h>", "<C-j>", "<C-k>", "<C-l>" }) do
  map("n", key, "<Nop>", { silent = true })
end

-- Alt+hjkl moves between splits and, past the outermost one, on into the next
-- herdr pane. herdr owns the chord and only forwards it here when nvim is the
-- pane's foreground process (herdr/.config/herdr/navigate.sh), so this side
-- just has to notice there is no split that way and hand the move back.
--
-- Insert, Visual and Terminal mode leave to Normal first: arriving in another
-- pane still typing is never what was meant. That is a remap through
-- <C-\><C-n> rather than leaving the mode inside the Lua callback, because a
-- callback fired from Insert returns to Insert afterwards.
--
-- The neighbour is looked up from the split under a window-relative float. The
-- Snacks explorer is such a float over a layout split, and winnr("h") from the
-- float ignores where it sits, so Alt+h from the explorer jumped to the buffer
-- instead of on to the herdr pane.
--
-- --pane rather than --current: from inside a pane, --current can resolve to
-- whichever pane the herdr UI has focused, which is not always this one.
for key, dir in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  map({ "i", "x", "t" }, "<M-" .. key .. ">", "<C-\\><C-n><M-" .. key .. ">", { remap = true })
  map("n", "<M-" .. key .. ">", function()
    local win = vim.api.nvim_get_current_win()
    local cfg = vim.api.nvim_win_get_config(win)
    if cfg.relative == "win" and cfg.win then
      win = cfg.win
    end
    local target = vim.api.nvim_win_call(win, function()
      return vim.fn.win_getid(vim.fn.winnr(key))
    end)
    if target ~= win then
      vim.api.nvim_set_current_win(target)
    elseif vim.env.HERDR_PANE_ID then
      vim.system({ "herdr", "pane", "focus", "--direction", dir, "--pane", vim.env.HERDR_PANE_ID })
    end
  end, { desc = "Go to " .. dir .. " Split or herdr Pane" })
end

-- j/k move by screen line on wrapped text, unless given a count.
map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { desc = "Down", expr = true, silent = true })
map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { desc = "Up", expr = true, silent = true })

-- Editing -------------------------------------------------------------------

-- The <leader>cd float, which Esc closes; it only closes by itself when the
-- cursor moves.
local diagnostic_float = nil ---@type integer?

map({ "i", "n", "s" }, "<Esc>", function()
  vim.cmd("nohlsearch")
  -- Scheduled: an expr mapping runs under textlock, where closing a window fails.
  local float = diagnostic_float
  diagnostic_float = nil
  if float then
    vim.schedule(function()
      if vim.api.nvim_win_is_valid(float) then
        vim.api.nvim_win_close(float, true)
      end
    end)
  end
  return "<Esc>"
end, { expr = true, desc = "Escape and Clear hlsearch" })

map({ "i", "x", "n", "s" }, "<C-s>", "<cmd>w<cr><esc>", { desc = "Save File" })

map("x", "<", "<gv", { desc = "Indent Left" })
map("x", ">", ">gv", { desc = "Indent Right" })

-- Ghostty sends Ctrl+Backspace as ESC DEL so it deletes a word in every
-- terminal app, and nvim reads that as <M-BS>. An unmapped Meta key in Insert
-- acts as <Esc> followed by the key, so without this it drops to Normal mode.
-- remap so a buffer's own <C-w> wins: Snacks' input box is a prompt buffer,
-- where the built-in one deletes the wrong word, and it maps a fixed one.
map({ "i", "c" }, "<M-BS>", "<C-w>", { remap = true, desc = "Delete Word Backward" })
map({ "i", "c" }, "<C-BS>", "<C-w>", { remap = true, desc = "Delete Word Backward" })

-- Search --------------------------------------------------------------------

-- n always goes forward and N backward, whichever way the search went.
map("n", "n", "'Nn'[v:searchforward].'zv'", { expr = true, desc = "Next Search Result" })
map({ "x", "o" }, "n", "'Nn'[v:searchforward]", { expr = true, desc = "Next Search Result" })
map("n", "N", "'nN'[v:searchforward].'zv'", { expr = true, desc = "Prev Search Result" })
map({ "x", "o" }, "N", "'nN'[v:searchforward]", { expr = true, desc = "Prev Search Result" })

-- Command line --------------------------------------------------------------

-- Up/Down walk the command history even while the completion menu is open,
-- rather than moving through the matches (Tab does that).
map("c", "<Up>", function()
  return vim.fn.wildmenumode() == 1 and "<C-e><Up>" or "<Up>"
end, { expr = true })
map("c", "<Down>", function()
  return vim.fn.wildmenumode() == 1 and "<C-e><Down>" or "<Down>"
end, { expr = true })

-- Windows and buffers -------------------------------------------------------

-- stylua: ignore start
map("n", "<leader>bd", function() Snacks.bufdelete() end, { desc = "Delete Buffer" })
map("n", "<leader>bo", function() Snacks.bufdelete.other() end, { desc = "Delete Other Buffers" })
map("n", "<leader>fn", "<cmd>enew<cr>", { desc = "New File" })

-- Find (pickers) ------------------------------------------------------------

map("n", "<leader>e", function() Snacks.explorer() end, { desc = "Explorer" })
map("n", "<leader>ff", function() Snacks.picker.files() end, { desc = "Find Files" })
map("n", "<leader>fc", function() Snacks.picker.files({ cwd = vim.fn.stdpath("config") }) end, { desc = "Find Config File" })
map("n", "<leader>sg", function() Snacks.picker.grep() end, { desc = "Grep" })
map({ "n", "x" }, "<leader>sw", function() Snacks.picker.grep_word() end, { desc = "Grep Word or Selection" })
map("n", "<leader>sc", function() Snacks.picker.command_history() end, { desc = "Command History" })
map("n", "<leader>sd", function() Snacks.picker.diagnostics() end, { desc = "Diagnostics" })
map("n", "<leader>sk", function() Snacks.picker.keymaps() end, { desc = "Keymaps" })
map("n", "<leader>n", function() Snacks.picker.notifications() end, { desc = "Notification History" })

-- Git -----------------------------------------------------------------------

map("n", "<leader>gl", function() Snacks.picker.git_log() end, { desc = "Git Log" })
map("n", "<leader>gf", function() Snacks.picker.git_log_file() end, { desc = "Git File History" })
map("n", "<leader>gb", function() Snacks.picker.git_log_line() end, { desc = "Git Blame Line" })
map({ "n", "x" }, "<leader>gB", function() Snacks.gitbrowse() end, { desc = "Git Browse" })
-- stylua: ignore end

-- Lists ---------------------------------------------------------------------

map("n", "<leader>xq", function()
  local ok, err = pcall(vim.fn.getqflist({ winid = 0 }).winid ~= 0 and vim.cmd.cclose or vim.cmd.copen)
  if not ok and err then
    vim.notify(err, vim.log.levels.ERROR)
  end
end, { desc = "Quickfix List" })

map("n", "<leader>cd", function()
  diagnostic_float = select(2, vim.diagnostic.open_float())
end, { desc = "Line Diagnostics" })

-- UI toggles ----------------------------------------------------------------

Snacks.toggle({
  name = "Auto Format (Global)",
  get = function()
    return vim.g.autoformat
  end,
  set = function(state)
    vim.g.autoformat = state
    vim.b.autoformat = nil
  end,
}):map("<leader>uf")
Snacks.toggle({
  name = "Auto Format (Buffer)",
  get = function()
    if vim.b.autoformat ~= nil then
      return vim.b.autoformat
    end
    return vim.g.autoformat
  end,
  set = function(state)
    vim.b.autoformat = state
  end,
}):map("<leader>uF")
Snacks.toggle.option("spell", { name = "Spelling" }):map("<leader>us")
Snacks.toggle.option("wrap", { name = "Wrap" }):map("<leader>uw")
Snacks.toggle.option("relativenumber", { name = "Relative Number" }):map("<leader>uL")
Snacks.toggle.line_number():map("<leader>ul")
Snacks.toggle.diagnostics():map("<leader>ud")
Snacks.toggle.treesitter():map("<leader>uT")
Snacks.toggle.indent():map("<leader>ug")
Snacks.toggle.inlay_hints():map("<leader>uh")

-- Plugins -------------------------------------------------------------------

map("n", "<leader>l", function()
  vim.pack.update()
end, { desc = "Update Plugins" })
