require("gitsigns").setup({
  signs = {
    add = { text = "▎" },
    change = { text = "▎" },
    delete = { text = "" },
    topdelete = { text = "" },
    changedelete = { text = "▎" },
    untracked = { text = "▎" },
  },
  signs_staged = {
    add = { text = "▎" },
    change = { text = "▎" },
    delete = { text = "" },
    topdelete = { text = "" },
    changedelete = { text = "▎" },
  },
})

-- Inline diff, as a global mode; see util/inline_diff.lua.
local inline_diff = require("util.inline_diff")
Snacks.toggle({
  name = "Inline Diff",
  get = inline_diff.enabled,
  set = inline_diff.set,
}):map("<leader>gv")

-- Only the changed lines and a few of context, the rest folded into dividers,
-- as a global mode; see util/changes_only.lua.
local changes_only = require("util.changes_only")
Snacks.toggle({
  name = "Changes Only",
  get = changes_only.enabled,
  set = changes_only.set,
}):map("<leader>gc")

-- The same comparison side by side: the index version opens read-only in a
-- vertical split on the left, in vim's diff mode, with ]c / [c between changes.
-- Closing the gitsigns:// window is enough to switch it off; gitsigns turns
-- diff mode off in the remaining window when its buffer is hidden.
local function side_by_side_wins()
  local wins = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.wo[win].diff and vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)):match("^gitsigns://") then
      wins[#wins + 1] = win
    end
  end
  return wins
end
Snacks.toggle({
  name = "Side-by-side Diff",
  get = function()
    return #side_by_side_wins() > 0
  end,
  set = function(state)
    if state then
      require("gitsigns").diffthis(nil, { vertical = true })
    else
      for _, win in ipairs(side_by_side_wins()) do
        vim.api.nvim_win_close(win, false)
      end
    end
  end,
}):map("<leader>gV")
