-- The statusline lualine used to draw, rebuilt on nvim's own 'statusline'
-- after lualine went (nvim 0.12 cleanup). Same sections in the same places:
--   mode | branch | diagnostics, icon, path      diff | location
-- and the same colours, read from monokai-pro's lualine theme so it changes with
-- the theme rather than with this file. The mode block and the branch text take
-- the mode's colour, as lualine did.
local M = {}

local diag_icons = require("config.icons").diagnostics

local SEP = { left = "", right = "" }

-- Mode name and the theme section it draws with (lualine's names).
local modes = {
  n = { "NORMAL", "normal" },
  no = { "O-PENDING", "normal" },
  v = { "VISUAL", "visual" },
  V = { "V-LINE", "visual" },
  ["\22"] = { "V-BLOCK", "visual" },
  s = { "SELECT", "visual" },
  S = { "S-LINE", "visual" },
  ["\19"] = { "S-BLOCK", "visual" },
  i = { "INSERT", "insert" },
  R = { "REPLACE", "replace" },
  c = { "COMMAND", "command" },
  t = { "TERMINAL", "insert" },
  ["!"] = { "SHELL", "command" },
  r = { "PROMPT", "command" },
}

local function mode_info()
  local m = vim.api.nvim_get_mode().mode
  return modes[m] or modes[m:sub(1, 2)] or modes[m:sub(1, 1)] or { m:upper(), "normal" }
end

function M.highlights()
  local ok, theme = pcall(require, "lualine.themes.monokai-pro")
  if not ok then
    return
  end
  local set = vim.api.nvim_set_hl
  local c = theme.normal.c
  set(0, "StlC", { fg = c.fg, bg = c.bg })
  for name, sec in pairs(theme) do
    if name ~= "inactive" and sec.a then
      local a, b = sec.a, sec.b or theme.normal.b
      local id = name:gsub("^%l", string.upper)
      set(0, "StlA" .. id, { fg = a.fg, bg = a.bg, bold = true })
      set(0, "StlB" .. id, { fg = b.fg, bg = b.bg })
      set(0, "StlAB" .. id, { fg = a.bg, bg = b.bg })
      set(0, "StlBC" .. id, { fg = b.bg, bg = c.bg })
      set(0, "StlAC" .. id, { fg = a.bg, bg = c.bg })
    end
  end
end

local function esc(s)
  return (s:gsub("%%", "%%%%"))
end

local function diagnostics()
  local counts = vim.diagnostic.count(0)
  local out = {}
  for _, d in ipairs({ { "ERROR", "Error" }, { "WARN", "Warn" }, { "INFO", "Info" }, { "HINT", "Hint" } }) do
    local n = counts[vim.diagnostic.severity[d[1]]]
    if n and n > 0 then
      out[#out + 1] = ("%%$Diagnostic%s$%s%d"):format(d[2], diag_icons[d[2]], n)
    end
  end
  return #out > 0 and table.concat(out, " ") .. "%#StlC# " or ""
end

local function width(s)
  return vim.api.nvim_eval_statusline(s, { use_tabline = false }).width
end

-- The path is cut from its start to fit `room` cells, with "..." in place of
-- the cut, instead of nvim's own "<" truncation marker.
local function filename(room)
  local name = vim.api.nvim_buf_get_name(0)
  if name == "" then
    return "[No Name]"
  end
  local path = vim.fn.fnamemodify(name, ":~:.")
  local prefix, suffix = "", ""
  local ok, MiniIcons = pcall(require, "mini.icons")
  if ok then
    local icon, hl = MiniIcons.get("filetype", vim.bo.filetype)
    prefix = ("%%$%s$%s%%#StlC# "):format(hl, icon)
  end
  if vim.bo.modified then
    suffix = " [+]"
  elseif vim.bo.readonly or not vim.bo.modifiable then
    suffix = " [-]"
  end
  local max = room - width(prefix .. suffix)
  if vim.fn.strdisplaywidth(path) > max then
    local keep = math.max(max - 3, 0)
    while #path > 0 and vim.fn.strdisplaywidth(path) > keep do
      path = vim.fn.strcharpart(path, 1)
    end
    path = "..." .. path
  end
  return prefix .. esc(path) .. suffix
end

-- [3/10] while a search is highlighted, gone once :noh (or Esc) clears it.
-- The count is capped at 'maxsearchcount' and given a short timeout, so a huge
-- file shows [?/??] rather than stalling every redraw.
-- "recording @q" while a macro is being recorded. nvim's own message for it
-- needs a cmdline row, and cmdheight is 0.
local function recording()
  local reg = vim.fn.reg_recording()
  return reg ~= "" and ("%%#DiagnosticError#● REC @%s%%#StlC# "):format(reg) or ""
end

-- Clients with $/progress work in flight, keyed by client id.
local busy = {}
local spinner = { "⣾", "⣽", "⣻", "⢿", "⡿", "⣟", "⣯", "⣷" }
local spin = 0

local timer = assert(vim.uv.new_timer())

local function progress()
  return next(busy) and ("%%#Comment#%s%%#StlC# "):format(spinner[spin % #spinner + 1]) or ""
end

-- Servers send progress too rarely to animate the spinner, so a timer turns it
-- while any client is busy.
local function update_spinner()
  if next(busy) then
    if not timer:is_active() then
      timer:start(
        0,
        100,
        vim.schedule_wrap(function()
          spin = spin + 1
          vim.cmd.redrawstatus()
        end)
      )
    end
  else
    timer:stop()
    vim.cmd.redrawstatus()
  end
end

local function on_progress(ev)
  local value = ev.data.params.value
  if type(value) ~= "table" then
    return
  end
  busy[ev.data.client_id] = value.kind ~= "end" or nil
  update_spinner()
end

local function search()
  if vim.v.hlsearch == 0 then
    return ""
  end
  local ok, r = pcall(vim.fn.searchcount, { maxcount = 999, timeout = 50 })
  if not ok or not r.total or r.total == 0 then
    return ""
  end
  if r.incomplete == 1 then
    return "[?/??] "
  end
  local total = r.incomplete == 2 and (">" .. r.maxcount) or r.total
  local current = (r.incomplete == 2 and r.current > r.maxcount) and (">" .. r.maxcount) or r.current
  return ("[%s/%s] "):format(current, total)
end

local function diff()
  local g = vim.b.gitsigns_status_dict
  if not g then
    return ""
  end
  -- gitsigns counts a modified line once as "changed"; git, and so the
  -- explorer, counts it as one added and one removed.
  local changed = g.changed or 0
  local out = {}
  for _, d in ipairs({
    { (g.added or 0) + changed, "GitSignsAdd", "+" },
    { (g.removed or 0) + changed, "GitSignsDelete", "-" },
  }) do
    local n = d[1]
    if n and n > 0 then
      out[#out + 1] = ("%%$%s$%s%d"):format(d[2], d[3], n)
    end
  end
  return #out > 0 and table.concat(out, " ") .. "%#StlC# " or ""
end

function M.render()
  local name, sec = unpack(mode_info())
  local id = sec:gsub("^%l", string.upper)
  local A, B, AB, BC = "%#StlA" .. id .. "#", "%#StlB" .. id .. "#", "%#StlAB" .. id .. "#", "%#StlBC" .. id .. "#"
  local branch = vim.b.gitsigns_head or vim.g.gitsigns_head

  local left = A .. " " .. name .. " "
  if branch and branch ~= "" then
    left = left .. AB .. SEP.left .. B .. "  " .. esc(branch) .. " " .. BC .. SEP.left
  else
    left = left .. "%#StlAC" .. id .. "#" .. SEP.left
  end

  local right = "%#StlC#" .. progress() .. recording() .. search() .. diff() .. BC .. SEP.right .. B .. " %3l:%-2v "

  left = left .. "%#StlC# " .. diagnostics()
  local total = vim.o.laststatus == 3 and vim.o.columns or vim.api.nvim_win_get_width(vim.g.statusline_winid or 0)
  local room = total - width(left .. " " .. right)

  return left .. "%<" .. filename(room) .. " %=" .. right
end

function M.setup()
  M.highlights()
  vim.o.statusline = "%!v:lua.require'config.statusline'.render()"
  local group = vim.api.nvim_create_augroup("user_statusline", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = M.highlights })
  -- With cmdheight 0 the cmdline borrows a row when : or / opens it, which
  -- pushed the statusline up a line. Hiding the statusline for that time lets
  -- the cmdline take its row instead, so nothing above moves.
  vim.api.nvim_create_autocmd("CmdlineEnter", {
    group = group,
    callback = function()
      vim.o.laststatus = 0
    end,
  })
  vim.api.nvim_create_autocmd("CmdlineLeave", {
    group = group,
    callback = function()
      vim.o.laststatus = 3
    end,
  })
  -- Mode changes and diagnostics don't always trigger a statusline redraw on
  -- their own, so redraw on those explicitly.
  -- Scheduled: during RecordingLeave reg_recording() still names the register.
  vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, {
    group = group,
    callback = function()
      vim.schedule(vim.cmd.redrawstatus)
    end,
  })
  vim.api.nvim_create_autocmd("LspProgress", { group = group, callback = on_progress })
  vim.api.nvim_create_autocmd("LspDetach", {
    group = group,
    callback = function(ev)
      busy[ev.data.client_id] = nil
      update_spinner()
    end,
  })
  vim.api.nvim_create_autocmd({ "ModeChanged", "DiagnosticChanged" }, {
    group = group,
    callback = function()
      vim.cmd.redrawstatus()
    end,
  })
end

return M
