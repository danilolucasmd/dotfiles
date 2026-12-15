-- Plugins that ask for nvim-web-devicons get mini.icons instead.
require("mini.icons").setup()
require("mini.icons").mock_nvim_web_devicons()

require("bufferline").setup({
  options = {
    -- stylua: ignore
    close_command = function(n) Snacks.bufdelete(n) end,
    -- stylua: ignore
    right_mouse_command = function(n) Snacks.bufdelete(n) end,
    always_show_bufferline = false,
    -- Keeps the tabs from sliding under the Snacks explorer sidebar.
    offsets = { { filetype = "snacks_layout_box" } },
  },
})

-- Names for the prefixes, so the popup shows "git" rather than "+7 keymaps".
require("which-key").setup({
  spec = {
    { "<leader>a", group = "ai (Claude)", mode = { "n", "x" } },
    { "<leader>b", group = "buffer" },
    { "<leader>c", group = "code" },
    { "<leader>f", group = "file/find" },
    { "<leader>g", group = "git", mode = { "n", "x" } },
    { "<leader>s", group = "search", mode = { "n", "x" } },
    { "<leader>u", group = "ui" },
    { "<leader>x", group = "lists" },
    { "gs", group = "surround" },
  },
})
