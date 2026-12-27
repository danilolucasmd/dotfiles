-- Servers use nvim's own vim.lsp.config / vim.lsp.enable, with each server's
-- config in lsp/<name>.lua beside init.lua (nvim reads that folder itself, so
-- nvim-lspconfig is not needed). The binaries, and the formatters conform runs,
-- are system packages from install.sh.
-- Tells every server what blink can do with completion items (snippets,
-- resolving docs, additional edits).
vim.lsp.config("*", { capabilities = require("blink.cmp").get_lsp_capabilities() })

vim.lsp.enable({ "biome", "csharp_ls", "lua_ls", "tailwindcss", "vtsls" })

local icons = require("config.icons").diagnostics
vim.diagnostic.config({
  -- The message after the code, which nvim 0.11 stopped showing by default.
  virtual_text = { spacing = 4, source = "if_many", prefix = "●" },
  severity_sort = true,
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

    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if client and client:supports_method("textDocument/inlayHint") then
      vim.lsp.inlay_hint.enable(true, { bufnr = ev.buf })
    end
  end,
})
