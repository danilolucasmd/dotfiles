-- The whole diff inline in the window being edited, hunk-style but without
-- opening anything: gitsigns' unified diffthis draws the removed lines in place
-- and tints what was added, against the index like the signs are. It is the
-- real buffer underneath, so editing carries on as normal, with <leader>gn / gp moving
-- between hunks. gitsigns ties a view to one window and buffer, so the toggle is
-- a global mode that reopens the view in whichever file window is entered.
-- Toggled with <leader>gv, and switched off by turning on the explorer's M
-- filter (lua/plugins/snacks.lua).
local M = {}

function M.show()
  local buf = vim.api.nvim_get_current_buf()
  local bcache = require("gitsigns.cache").cache[buf]
  -- Option changes like toggle_numhl drop compare_text; on_update reopens the view once it is rebuilt.
  if
    vim.g.inline_diff
    and not vim.wo.diff
    and vim.bo[buf].buftype == ""
    and bcache
    and bcache.compare_text
    and not require("gitsigns.unified").get_view()
  then
    require("gitsigns").diffthis(nil, { unified = true })
  end
end

function M.enabled()
  return vim.g.inline_diff == true
end

function M.set(state)
  vim.g.inline_diff = state
  require("gitsigns").toggle_numhl(state)
  if state then
    M.show()
    return
  end
  local unified = require("gitsigns.unified")
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    unified.close(win)
  end
end

vim.api.nvim_create_autocmd("BufEnter", {
  group = vim.api.nvim_create_augroup("user_inline_diff", { clear = true }),
  callback = function()
    vim.schedule(M.show)
  end,
})

-- A file opened for the first time attaches after BufEnter, so its first update
-- opens the view. A commit that leaves the buffer clean closes it until new
-- hunks appear. The User GitSignsUpdate event only tracks unstaged hunks, so it
-- stays silent when staged ones are committed.
require("gitsigns.manager").on_update(function(ctx)
  local clean = #(ctx.bcache.hunks or {}) == 0 and #(ctx.bcache.hunks_staged or {}) == 0
  vim.schedule(function()
    if not clean then
      if vim.api.nvim_get_current_buf() == ctx.bufnr then
        M.show()
      end
      return
    end
    local unified = require("gitsigns.unified")
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      local view = unified.get_view(win)
      if view and view.buf == ctx.bufnr then
        unified.close(win)
      end
    end
  end)
end)

return M
