return {
  cmd = { "vtsls.cmd", "--stdio" },
  filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
  root_markers = { "tsconfig.json", "jsconfig.json", "package.json", ".git" },
  settings = (function()
    -- Every hint is off by default. Variable types are left off, since they
    -- label nearly every line, and parameter names only show on literals,
    -- where the name is not already in the argument.
    local inlay_hints = {
      enumMemberValues = { enabled = true },
      functionLikeReturnTypes = { enabled = true },
      parameterNames = { enabled = "literals" },
      parameterTypes = { enabled = true },
      propertyDeclarationTypes = { enabled = true },
      variableTypes = { enabled = false },
    }
    return {
      vtsls = { autoUseWorkspaceTsdk = true },
      typescript = { tsserver = { maxTsServerMemory = 16384 }, inlayHints = inlay_hints },
      javascript = { inlayHints = inlay_hints },
    }
  end)(),
}
