require("conform").setup({
  formatters_by_ft = {
    lua = { "stylua" },
    sh = { "shfmt" },
    javascript = { "biome-check" },
    javascriptreact = { "biome-check" },
    typescript = { "biome-check" },
    typescriptreact = { "biome-check" },
    json = { "biome-check" },
    css = { "biome-check" },
  },
  formatters = {
    -- Without a biome.json, Biome formats with its own defaults (tabs, short
    -- arrays joined on one line), turning a one-line edit in a project with
    -- another style into a whole-file diff.
    ["biome-check"] = { require_cwd = true },
  },
  -- Off with <leader>uf (global) or <leader>uF (this buffer); a buffer's own
  -- setting wins over the global one.
  format_on_save = function(buf)
    local enabled = vim.b[buf].autoformat
    if enabled == nil then
      enabled = vim.g.autoformat
    end
    if enabled then
      return { timeout_ms = 3000, lsp_format = "fallback" }
    end
  end,
})
