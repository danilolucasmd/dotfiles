-- Folds away everything the diff did not touch, GitHub-style: each hunk keeps
-- CONTEXT lines either side and every gap between them collapses into a single
-- divider row carrying the line count and the next hunk's @@ header. It is
-- plain folding, so zo / zc open and close a gap by hand and the buffer stays
-- editable; it composes with the inline diff (<leader>gv) because gitsigns'
-- deleted lines are virtual lines anchored inside the context that stays open.
--
-- The hunks come from the gitsigns cache, unstaged and staged together, so the
-- folds match the signs. Both lists are already in buffer coordinates (staged
-- hunks are HEAD against the buffer), which is all a fold needs.
--
-- A global mode, like the inline diff: toggled with <leader>gc, switched on
-- with it by the explorer's M filter, and applied to whichever file window is
-- entered. Folding is a window option, so the options are set with
-- vim.wo[0][0] (local to this window *and* buffer) and the originals are saved
-- on the buffer. Turning the mode off restores the visible windows at once;
-- a buffer hidden at the time still carries the fold options, and is restored
-- the next time it is entered.
local M = {}

local CONTEXT = 3

-- bufnr -> { hidden = { [lnum] = true }, gaps = { [first_lnum] = gap }, key = string }
local state = {}

local OPTS = { "foldmethod", "foldexpr", "foldtext", "foldlevel", "foldenable", "winhighlight" }

local function all_hunks(buf)
  local bcache = require("gitsigns.cache").cache[buf]
  local hunks = {}
  if bcache then
    vim.list_extend(hunks, bcache.hunks or {})
    vim.list_extend(hunks, bcache.hunks_staged or {})
  end
  table.sort(hunks, function(a, b)
    return a.added.start < b.added.start
  end)
  return hunks
end

local function compute(buf)
  local n = vim.api.nvim_buf_line_count(buf)
  local ranges = {}
  local heads = {}
  for _, h in ipairs(all_hunks(buf)) do
    -- A pure deletion has added.count 0 and added.start on the line above the
    -- removed text, so it still anchors one visible line.
    local first = math.max(1, h.added.start - CONTEXT)
    local last = math.min(n, h.added.start + math.max(h.added.count, 1) - 1 + CONTEXT)
    local prev = ranges[#ranges]
    if prev and first <= prev[2] + 1 then
      prev[2] = math.max(prev[2], last)
    else
      ranges[#ranges + 1] = { first, last }
      heads[#ranges] = h.head
    end
  end

  local hidden, gaps, key = {}, {}, {}
  -- A clean buffer folds nothing: one fold over the whole file would hide it.
  if #ranges > 0 then
    local cursor = 1
    for i = 1, #ranges + 1 do
      local stop = ranges[i] and ranges[i][1] - 1 or n
      if stop >= cursor then
        gaps[cursor] = { count = stop - cursor + 1, head = heads[i] }
        for l = cursor, stop do
          hidden[l] = true
        end
        key[#key + 1] = cursor .. "-" .. stop
      end
      cursor = ranges[i] and ranges[i][2] + 1 or n + 1
    end
  end
  state[buf] = { hidden = hidden, gaps = gaps, key = table.concat(key, ",") }
end

function M.foldexpr()
  local s = state[vim.api.nvim_get_current_buf()]
  return s and s.hidden[vim.v.lnum] and "1" or "0"
end

function M.foldtext()
  local s = state[vim.api.nvim_get_current_buf()]
  local gap = s and s.gaps[vim.v.foldstart]
  local count = gap and gap.count or (vim.v.foldend - vim.v.foldstart + 1)
  local chunks = { { ("  ⋯ %d unchanged line%s"):format(count, count == 1 and "" or "s"), "ChangesOnlyCount" } }
  if gap and gap.head then
    chunks[#chunks + 1] = { "   " .. gap.head, "ChangesOnlyHead" }
  end
  return chunks
end

function M.enabled()
  return vim.g.changes_only == true
end

local function is_ours(win)
  return vim.wo[win].foldexpr:find("changes_only", 1, true) ~= nil
end

local function refresh(buf)
  local old = state[buf] and state[buf].key
  compute(buf)
  if state[buf].key == old then
    return
  end
  -- Expr folds are only re-evaluated where the text changed, and staging or a
  -- commit moves hunks without touching the text, so the folds are rebuilt by
  -- hand. zX also undoes any gap opened with zo, which is why it only runs
  -- when the set of gaps actually changed.
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if is_ours(win) then
      vim.api.nvim_win_call(win, function()
        vim.cmd("normal! zX")
      end)
    end
  end
end

local function apply()
  local buf = vim.api.nvim_get_current_buf()
  local ours = is_ours(0)
  if not M.enabled() then
    if ours then
      local saved = vim.b[buf].changes_only or {}
      for _, o in ipairs(OPTS) do
        vim.wo[0][0][o] = saved[o] or vim.go[o]
      end
      vim.b[buf].changes_only = nil
      state[buf] = nil
      vim.cmd("normal! zX")
    end
    return
  end
  if ours or vim.wo.diff or vim.bo[buf].buftype ~= "" or vim.api.nvim_buf_get_name(buf) == "" then
    return
  end
  local saved = {}
  for _, o in ipairs(OPTS) do
    saved[o] = vim.wo[0][0][o]
  end
  vim.b[buf].changes_only = saved
  compute(buf)
  local wo = vim.wo[0][0]
  wo.foldmethod = "expr"
  wo.foldexpr = "v:lua.require'util.changes_only'.foldexpr()"
  wo.foldtext = "v:lua.require'util.changes_only'.foldtext()"
  wo.foldlevel = 0
  wo.foldenable = true
  local whl = saved.winhighlight
  wo.winhighlight = (whl ~= "" and whl .. "," or "") .. "Folded:ChangesOnlyDivider"
  vim.cmd("normal! zX")
end

function M.set(on)
  vim.g.changes_only = on
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    vim.api.nvim_win_call(win, apply)
  end
end

-- Scheduled so it lands after FileType, where treesitter sets its own folds.
vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
  group = vim.api.nvim_create_augroup("user_changes_only", { clear = true }),
  callback = function()
    vim.schedule(apply)
  end,
})

require("gitsigns.manager").on_update(function(ctx)
  vim.schedule(function()
    if vim.api.nvim_buf_is_valid(ctx.bufnr) and M.enabled() then
      refresh(ctx.bufnr)
    end
  end)
end)

return M
