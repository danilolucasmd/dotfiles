-- Only in projects with a biome.json: without one Biome lints and formats with
-- its own defaults, which fight whatever style the project actually uses.
return {
  cmd = { "biome", "lsp-proxy" },
  filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact", "json", "jsonc", "css" },
  root_markers = { "biome.json", "biome.jsonc" },
  workspace_required = true,
}
