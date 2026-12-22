-- nvim-treesitter's main branch only installs parsers and queries. Highlighting,
-- indent and folds are turned on here per buffer, and only when the language
-- has the query for it: a missing indents query would otherwise leave indentexpr
-- pointing at nothing.
-- tree-sitter builds for Visual Studio by default; this is the compiler install.ps1 brings.
vim.env.CC = "gcc"
vim.env.CFLAGS = "--target=x86_64-w64-mingw32"
require("nvim-treesitter").install({
  "bash",
  "css",
  "diff",
  "html",
  "javascript",
  "jsdoc",
  "json",
  "lua",
  "luadoc",
  "markdown",
  "markdown_inline",
  "python",
  "query",
  "regex",
  "toml",
  "tsx",
  "typescript",
  "vim",
  "vimdoc",
  "yaml",
})

local function has_query(lang, query)
  local ok, q = pcall(vim.treesitter.query.get, lang, query)
  return ok and q ~= nil
end

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("user_treesitter", { clear = true }),
  callback = function(ev)
    local lang = vim.treesitter.language.get_lang(ev.match)
    if not lang or not vim.treesitter.language.add(lang) then
      return
    end
    if has_query(lang, "highlights") then
      pcall(vim.treesitter.start, ev.buf)
    end
    if has_query(lang, "indents") then
      vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end
    if has_query(lang, "folds") then
      vim.wo[0][0].foldmethod = "expr"
      vim.wo[0][0].foldexpr = "v:lua.vim.treesitter.foldexpr()"
    end
  end,
})
