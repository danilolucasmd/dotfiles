-- q closes the throwaway windows: help, quickfix, :checkhealth and gitsigns'
-- blame. Scheduled so the map lands after the filetype plugin's own maps.
vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("user_close_with_q", { clear = true }),
  pattern = { "checkhealth", "gitsigns-blame", "help", "qf" },
  callback = function(event)
    vim.bo[event.buf].buflisted = false
    vim.schedule(function()
      vim.keymap.set("n", "q", function()
        vim.cmd("close")
        pcall(vim.api.nvim_buf_delete, event.buf, { force = true })
      end, { buffer = event.buf, silent = true, desc = "Quit Buffer" })
    end)
  end,
})

-- Opens the completion menu while typing a : command, rather than only on Tab.
-- Searches with / and ? are left alone.
vim.api.nvim_create_autocmd("CmdlineChanged", {
  group = vim.api.nvim_create_augroup("user_cmdline_complete", { clear = true }),
  pattern = ":",
  callback = function()
    vim.fn.wildtrigger()
  end,
})

-- 'autocomplete' opens the menu as soon as Insert starts, so after o, O or cc
-- it popped up on the empty, auto-indented line, and closing it took the
-- indent with it. It is held off until the first character is typed.
local ac = vim.api.nvim_create_augroup("user_autocomplete_delay", { clear = true })
vim.api.nvim_create_autocmd("InsertEnter", {
  group = ac,
  callback = function()
    vim.o.autocomplete = false
  end,
})
vim.api.nvim_create_autocmd("InsertCharPre", {
  group = ac,
  callback = function()
    -- File buffers only: a picker's input or a prompt would otherwise get
    -- buffer words offered under it.
    if not vim.o.autocomplete and vim.bo.buftype == "" then
      vim.o.autocomplete = true
    end
  end,
})

vim.api.nvim_create_autocmd("TextYankPost", {
  group = vim.api.nvim_create_augroup("user_highlight_yank", { clear = true }),
  callback = function()
    vim.hl.on_yank()
  end,
})
