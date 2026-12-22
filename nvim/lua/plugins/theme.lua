-- The diff colours for the inline (<leader>gv), side-by-side (<leader>gV) and
-- changes-only (<leader>gc) views. monokai-pro gives the diff groups a dim
-- red/green foreground, which repaints whole lines in one colour over the
-- syntax highlighting. Background only, so the code keeps its colours: a tint
-- per line, a stronger one on the words that changed.
--
-- Set on ColorScheme rather than through monokai-pro's `override`, because that
-- merges into the theme's own definition, and the theme links several of these
-- to Diff*, a link that would win over any colour.
local diff_hl = {
  -- Split diff (vim's diff mode). DiffDelete also draws the filler lines
  -- opposite an addition, so it keeps a dim foreground for the ╱ fill.
  DiffAdd = { bg = "#33402b" },
  DiffDelete = { fg = "#5b3a41", bg = "#4a2a31" },
  DiffChange = { bg = "#3b3530" },
  DiffText = { bg = "#5c4a35" },
  -- Inline diff (gitsigns' unified view).
  GitSignsDeleteVirtLn = { bg = "#4a2a31" },
  GitSignsDeleteVirtLnInLine = { bg = "#6e2f3c" },
  GitSignsAddPreview = { bg = "#33402b" },
  GitSignsAddInline = { bg = "#4b6136" },
  GitSignsChangeInline = { bg = "#4b6136" },
  GitSignsDeleteInline = { bg = "#6e2f3c" },
  -- Number column while the inline diff is on (numhl is toggled with it).
  -- gitsigns calls a modified line "change", which reads as an addition here.
  GitSignsVirtLnum = { fg = "#ff6188", bg = "#4a2a31" },
  GitSignsAddNr = { fg = "#a9dc76", bg = "#33402b" },
  GitSignsChangeNr = { fg = "#a9dc76", bg = "#33402b" },
  -- The dividers that stand in for the unchanged lines.
  ChangesOnlyDivider = { bg = "#1f3a52" },
  ChangesOnlyCount = { fg = "#78dce8", bg = "#1f3a52" },
  ChangesOnlyHead = { fg = "#948a8b", bg = "#1f3a52" },
  -- Explorer mark for a file with both staged and unstaged changes.
  SnacksPickerGitStatusPartial = { fg = "#ffd866" },
}

-- The file icons in the explorer, pickers, bufferline and statusline come from
-- mini.icons, whose colours otherwise fall back to generic ones that do not
-- match the Monokai Pro palette. NonText also colours the explorer's tree lines
-- and the picker's dimmed text.
require("monokai-pro").setup({
  filter = "pro",
  override = function()
    return {
      NonText = { fg = "#948a8b" },
      MiniIconsGrey = { fg = "#948a8b" },
      MiniIconsRed = { fg = "#fd6883" },
      MiniIconsBlue = { fg = "#85dacc" },
      MiniIconsGreen = { fg = "#adda78" },
      MiniIconsYellow = { fg = "#f9cc6c" },
      MiniIconsOrange = { fg = "#f38d70" },
      MiniIconsPurple = { fg = "#a8a9eb" },
      MiniIconsAzure = { fg = "#a8a9eb" },
      MiniIconsCyan = { fg = "#85dacc" },
    }
  end,
})

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("user_diff_hl", { clear = true }),
  pattern = "monokai-pro",
  callback = function()
    for group, hl in pairs(diff_hl) do
      vim.api.nvim_set_hl(0, group, hl)
    end
  end,
})
vim.cmd.colorscheme("monokai-pro")
