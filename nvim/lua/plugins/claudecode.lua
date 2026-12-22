-- Claude Code runs in the herdr pane to the right, not in an nvim terminal, so
-- after a send the focus moves there so the prompt can be typed straight away.
local function focus_claude_pane()
  if vim.env.HERDR_PANE_ID then
    vim.system({ "herdr", "pane", "focus", "--direction", "right", "--pane", vim.env.HERDR_PANE_ID })
  else
    vim.cmd("wincmd l")
  end
end

-- Set up at startup, never on first keypress: setup starts the WebSocket
-- server and writes the ~/.claude/ide lockfile, and Claude only connects to an
-- nvim whose lockfile already exists when Claude starts.
require("claudecode").setup({
  terminal = { provider = "none" },
  -- Tracking streams every cursor move to Claude, which shows it as an "In
  -- <file>" line under its prompt. Only explicit sends are wanted.
  track_selection = false,
})

local function send(first, last)
  require("claudecode").send_at_mention(vim.api.nvim_buf_get_name(0), first - 1, last - 1, "ClaudeCodeSend")
  focus_claude_pane()
end

vim.keymap.set("n", "<leader>ab", function()
  vim.cmd("ClaudeCodeAdd %")
  focus_claude_pane()
end, { desc = "Add Buffer to Claude" })

-- ClaudeCodeSend refuses to run without selection tracking, so the range is
-- read here and sent directly.
vim.keymap.set("x", "<leader>as", function()
  local first, last = vim.fn.line("v"), vim.fn.line(".")
  if first > last then
    first, last = last, first
  end
  vim.cmd("normal! \27")
  send(first, last)
end, { desc = "Send Selection to Claude" })

vim.keymap.set("n", "<leader>ah", function()
  local line = vim.fn.line(".")
  for _, hunk in ipairs(require("gitsigns").get_hunks() or {}) do
    -- A pure deletion has no lines of its own; it sits on the line above.
    local first = hunk.added.start
    local last = first + math.max(hunk.added.count, 1) - 1
    if line >= first and line <= last then
      send(first, last)
      return
    end
  end
  vim.notify("No hunk under the cursor", vim.log.levels.WARN)
end, { desc = "Send Hunk to Claude" })
