-- Servers use nvim's own vim.lsp.config / vim.lsp.enable, with each server's
-- config in lsp/<name>.lua beside init.lua (nvim reads that folder itself, so
-- nvim-lspconfig is not needed). The binaries, and the formatters conform runs,
-- are system packages from install.sh.
-- Tells every server what blink can do with completion items (snippets,
-- resolving docs, additional edits).
vim.lsp.config("*", { capabilities = require("blink.cmp").get_lsp_capabilities() })

vim.lsp.enable({ "biome", "lua_ls", "tailwindcss", "vtsls" })

local icons = require("config.icons").diagnostics
vim.diagnostic.config({
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = icons.Error,
      [vim.diagnostic.severity.WARN] = icons.Warn,
      [vim.diagnostic.severity.HINT] = icons.Hint,
      [vim.diagnostic.severity.INFO] = icons.Info,
    },
  },
})

vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("user_lsp_keys", { clear = true }),
  callback = function(ev)
    local function map(lhs, rhs, desc)
      vim.keymap.set("n", lhs, rhs, { buffer = ev.buf, desc = desc })
    end
    -- stylua: ignore start
    map("gd", function() Snacks.picker.lsp_definitions() end, "Goto Definition")
    map("gr", function() Snacks.picker.lsp_references() end, "References")
    map("gI", function() Snacks.picker.lsp_implementations() end, "Goto Implementation")
    map("gy", function() Snacks.picker.lsp_type_definitions() end, "Goto Type Definition")
    map("<leader>co", function()
      vim.lsp.buf.code_action({ apply = true, context = { only = { "source.organizeImports" }, diagnostics = {} } })
    end, "Organize Imports")
    -- stylua: ignore end
  end,
})
