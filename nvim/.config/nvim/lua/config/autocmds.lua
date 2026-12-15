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

vim.api.nvim_create_autocmd("TextYankPost", {
  group = vim.api.nvim_create_augroup("user_highlight_yank", { clear = true }),
  callback = function()
    vim.hl.on_yank()
  end,
})
