-- Plugins come from nvim's own manager, vim.pack (0.12), which replaced
-- lazy.nvim. There is no lazy-loading: everything is added here at startup and
-- set up by the files in lua/plugins/, in the order init.lua requires them.
-- Revisions are pinned in nvim-pack-lock.json beside init.lua, which vim.pack
-- writes itself; `<leader>l` (vim.pack.update()) reviews and applies updates.

-- nvim-treesitter's parsers have to be rebuilt against the new plugin code
-- after an update, which is what lazy's `build = ":TSUpdate"` used to do.
-- Registered before vim.pack.add() so it also fires on the first install.
vim.api.nvim_create_autocmd("PackChanged", {
  group = vim.api.nvim_create_augroup("user_pack_hooks", { clear = true }),
  callback = function(ev)
    local name, kind = ev.data.spec.name, ev.data.kind
    if name == "nvim-treesitter" and kind == "update" then
      if not ev.data.active then
        vim.cmd.packadd("nvim-treesitter")
      end
      vim.cmd("TSUpdate")
    end
  end,
})

local function gh(repo)
  return "https://github.com/" .. repo
end

-- confirm = false: a fresh machine installs everything on the first start
-- instead of stopping on a prompt for it.
vim.pack.add({
  gh("danilolucasmd/monokai-pro.nvim"),
  gh("folke/snacks.nvim"),
  gh("nvim-mini/mini.icons"),
  gh("nvim-mini/mini.pairs"),
  gh("nvim-mini/mini.surround"),
  gh("akinsho/bufferline.nvim"),
  gh("folke/which-key.nvim"),
  gh("folke/flash.nvim"),
  gh("lewis6991/gitsigns.nvim"),
  gh("mason-org/mason.nvim"),
  gh("neovim/nvim-lspconfig"),
  gh("stevearc/conform.nvim"),
  { src = gh("nvim-treesitter/nvim-treesitter"), version = "main" },
  gh("windwp/nvim-ts-autotag"),
  gh("folke/trouble.nvim"),
  gh("coder/claudecode.nvim"),
}, { confirm = false })
