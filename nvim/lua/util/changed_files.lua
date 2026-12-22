-- Narrows the explorer to the files git reports as changed (<leader>gm). The
-- filtering itself is in the explorer source in plugins/snacks.lua, which reads
-- picker.opts.changed_only; this module holds the global flag and copies it
-- onto every explorer, including one opened while the flag is already on.
local M = {}

function M.enabled()
  return vim.g.changed_files == true
end

-- Hidden entries are let through while filtering: every stow package keeps its
-- files under a .config folder, and a hidden folder would cut the tree off
-- above the changes. The picker's own setting comes back when it is off.
function M.apply(picker)
  local on = M.enabled()
  if (picker.opts.changed_only == true) == on then
    return
  end
  picker.opts.changed_only = on
  if on then
    picker.opts.hidden_before_changed_only = picker.opts.hidden
    picker.opts.hidden = true
  else
    picker.opts.hidden = picker.opts.hidden_before_changed_only
  end
end

function M.set(on)
  vim.g.changed_files = on
  -- Turning it on means reviewing, so only the changed lines are shown
  -- (<leader>gc), with the inline diff (<leader>gv) off to start from the plain
  -- file; either is a keypress away. Both keep their state after this is off.
  if on then
    local changes_only = require("util.changes_only")
    local inline_diff = require("util.inline_diff")
    if not changes_only.enabled() then
      changes_only.set(true)
    end
    if inline_diff.enabled() then
      inline_diff.set(false)
    end
  end
  local pickers = Snacks.picker.get({ source = "explorer" })
  if on and #pickers == 0 then
    Snacks.explorer()
    return
  end
  for _, picker in ipairs(pickers) do
    M.apply(picker)
    require("snacks.explorer.actions").update(picker, { refresh = true })
  end
end

return M
