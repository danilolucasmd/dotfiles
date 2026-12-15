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

local map = vim.keymap.set
map("n", "<S-h>", "<cmd>BufferLineCyclePrev<cr>", { desc = "Prev Buffer" })
map("n", "<S-l>", "<cmd>BufferLineCycleNext<cr>", { desc = "Next Buffer" })
map("n", "<leader>bH", "<cmd>BufferLineMovePrev<cr>", { desc = "Move Buffer Left" })
map("n", "<leader>bL", "<cmd>BufferLineMoveNext<cr>", { desc = "Move Buffer Right" })
map("n", "<leader>bp", "<cmd>BufferLineTogglePin<cr>", { desc = "Toggle Pin" })
map("n", "<leader>br", "<cmd>BufferLineCloseRight<cr>", { desc = "Delete Buffers to the Right" })
map("n", "<leader>bl", "<cmd>BufferLineCloseLeft<cr>", { desc = "Delete Buffers to the Left" })

-- Names for the prefixes, so the popup shows "git" rather than "+7 keymaps".
require("which-key").setup({
  -- helix is a one-column list; col 0 moves it from the bottom right to the left.
  preset = "helix",
  win = { col = 0 },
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
