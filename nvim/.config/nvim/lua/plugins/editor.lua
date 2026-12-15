require("mini.pairs").setup({
  modes = { insert = true, command = true },
})

-- Visual gs then a character wraps the selection: gs" gives "text", and either
-- half of a bracket pair gives the pair, gs( or gs) both giving (text). This is
-- the one part of mini.surround that was used, so the plugin went. Linewise
-- selections wrap from the start of the first line to the end of the last.
local brackets = { ["("] = ")", ["["] = "]", ["{"] = "}", ["<"] = ">" }

vim.keymap.set("x", "gs", function()
  local ok, ch = pcall(vim.fn.getcharstr)
  if not ok or ch == "\27" then
    return
  end
  local open, close = ch, ch
  for o, c in pairs(brackets) do
    if ch == o or ch == c then
      open, close = o, c
    end
  end

  local linewise = vim.fn.mode() == "V"
  local s, e = vim.fn.getpos("v"), vim.fn.getpos(".")
  if s[2] > e[2] or (s[2] == e[2] and s[3] > e[3]) then
    s, e = e, s
  end
  vim.cmd("normal! \27")

  local srow, scol, erow = s[2] - 1, s[3] - 1, e[2] - 1
  local eline = vim.api.nvim_buf_get_lines(0, erow, erow + 1, true)[1]
  local ecol
  if linewise then
    scol, ecol = 0, #eline
  elseif #eline == 0 then
    ecol = 0
  else
    -- The selection ends on the first byte of its last character; step past
    -- the whole character so a multibyte one is not split.
    ecol = math.min(e[3] - 1, #eline - 1)
    ecol = ecol + vim.str_utf_end(eline, ecol + 1) + 1
  end

  vim.api.nvim_buf_set_text(0, erow, ecol, erow, ecol, { close })
  vim.api.nvim_buf_set_text(0, srow, scol, srow, scol, { open })
end, { desc = "Surround Selection" })
