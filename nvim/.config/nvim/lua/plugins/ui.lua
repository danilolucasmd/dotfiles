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

require("which-key").setup()
