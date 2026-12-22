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
  on_attach = function(buffer)
    local gs = package.loaded.gitsigns
    -- In vim's diff mode (<leader>gV) the hunks are vim's own, so ]c / [c.
    local function nav(dir, key)
      return function()
        if vim.wo.diff then
          vim.cmd.normal({ key, bang = true })
        else
          gs.nav_hunk(dir)
        end
      end
    end
    vim.keymap.set("n", "<leader>gn", nav("next", "]c"), { buffer = buffer, desc = "Next Hunk" })
    vim.keymap.set("n", "<leader>gp", nav("prev", "[c"), { buffer = buffer, desc = "Prev Hunk" })
  end,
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

-- The explorer narrowed to the files git reports as changed; see
-- util/changed_files.lua. Opens the explorer if none is open.
local changed_files = require("util.changed_files")
Snacks.toggle({
  name = "Changed Files Only",
  get = changed_files.enabled,
  set = changed_files.set,
}):map("<leader>gm")

-- The whole branch against the merge-base with main, as if all of it were
-- unstaged; see util/branch_diff.lua. It turns the changed-files filter on
-- with it, and leaves it on when switched off. branch_diff notifies with the
-- branch it compares against, so the toggle's own notice is off.
local branch_diff = require("util.branch_diff")
Snacks.toggle({
  name = "Branch Diff",
  notify = false,
  get = branch_diff.enabled,
  set = function(state)
    branch_diff.set(state)
    if state and branch_diff.enabled() and not changed_files.enabled() then
      changed_files.set(true)
    end
  end,
}):map("<leader>gM")
