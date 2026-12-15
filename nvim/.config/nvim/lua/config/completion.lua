-- Completion is nvim's own since 0.12, which replaced blink.cmp. 'autocomplete'
-- opens the menu while typing, from the sources in 'complete': "o" asks the
-- language server through 'omnifunc' (vim.lsp sets it on attach), then words
-- from this buffer and the other open ones. <C-y> accepts, and on an LSP item
-- also applies its extras (a snippet, an added import), because plugins/lsp.lua
-- enables vim.lsp.completion in every buffer a server attaches to.
vim.o.autocomplete = true
vim.o.complete = "o,.,w,b"
vim.o.completeopt = "menuone,noselect,popup,fuzzy"

-- The : cmdline gets the same as-you-type menu, as blink gave it. Searches
-- with / and ? are left alone, as they were with blink.
vim.o.wildmode = "noselect:lastused,full"
vim.o.wildoptions = "pum,fuzzy"
vim.api.nvim_create_autocmd("CmdlineChanged", {
  group = vim.api.nvim_create_augroup("user_cmdline_complete", { clear = true }),
  pattern = ":",
  callback = function()
    vim.fn.wildtrigger()
  end,
})

-- Up/Down still walk the command history while the menu is open, rather than
-- moving through the matches (Tab does that).
vim.keymap.set("c", "<Up>", function()
  return vim.fn.wildmenumode() == 1 and "<C-e><Up>" or "<Up>"
end, { expr = true })
vim.keymap.set("c", "<Down>", function()
  return vim.fn.wildmenumode() == 1 and "<C-e><Down>" or "<Down>"
end, { expr = true })
