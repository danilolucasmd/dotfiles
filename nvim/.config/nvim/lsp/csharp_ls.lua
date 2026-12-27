return {
  cmd = { vim.fn.exepath("csharp-ls") ~= "" and "csharp-ls" or vim.fn.expand("~/.dotnet/tools/csharp-ls") },
  filetypes = { "cs" },
  root_dir = function(bufnr, on_dir)
    local root = vim.fs.root(bufnr, function(name)
      return name:match("%.sln$") ~= nil
    end)
    if root then
      on_dir(root)
    end
  end,
}
