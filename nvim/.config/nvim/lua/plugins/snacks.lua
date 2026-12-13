-- snacks.nvim is a bundle; only the modules enabled here are active.

-- Snacks caches the explorer's git status for 15 minutes and only refreshes it
-- early when it sees .git/index change, and it only watches while an explorer
-- is open. A commit made with the explorer closed (from a shell, lazygit,
-- Claude) left it marking files that were no longer changed, so the status is
-- refetched whenever an explorer opens and whenever nvim regains focus. The
-- focus case also picks up edits made elsewhere to files in collapsed folders,
-- which nothing watches.
local function refresh_explorer_git(picker)
  local root = Snacks.git.get_root(picker:cwd())
  if root then
    require("snacks.explorer.git").refresh(root)
  end
  require("snacks.explorer.actions").update(picker, { refresh = true })
end

-- The explorer tree is read from disk, so files git reports as deleted have no
-- node. They are linked into it here, and expand is wrapped because rescanning
-- a folder drops any child that is not on disk.
local injected = {} ---@type table<string, boolean>

local function inject_deleted(open)
  local Tree = require("snacks.explorer.tree")
  local deleted = require("util.diffstat").deleted
  for path in pairs(injected) do
    if not deleted[path] and not vim.uv.fs_lstat(path) then
      local node = Tree:node(path)
      while node and node.parent and not vim.uv.fs_lstat(node.path) and vim.tbl_isempty(node.children) do
        node.parent.children[node.name] = nil
        Tree.nodes[node.path] = nil
        node = node.parent
      end
      injected[path] = nil
    end
  end
  for path in pairs(deleted) do
    injected[path] = true
    local node = Tree:find(path)
    while node.parent do
      node.parent.children[node.name] = node
      if open and node.parent.dir then
        node.parent.open = true
      end
      node = node.parent
    end
  end
end

local function patch_tree_expand()
  local Tree = require("snacks.explorer.tree")
  if rawget(Tree, "expand") then
    return
  end
  local expand = getmetatable(Tree).expand
  Tree.expand = function(self, node)
    local was = node.expanded
    expand(self, node)
    if not was then
      inject_deleted(false)
    end
  end
end

return {
  {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,
    opts = {
      bigfile = { enabled = true },
      explorer = { enabled = true },
      indent = { enabled = true },
      input = { enabled = true },
      notifier = { enabled = true },
      quickfile = { enabled = true },
      scope = { enabled = true },
      statuscolumn = { enabled = true },
      words = { enabled = true },
      picker = {
        enabled = true,
        -- Snacks toggles hidden files on Alt+h, buffer-locally, which shadows
        -- the global <M-h> that moves to the split or herdr pane on the left
        -- (lua/config/keymaps.lua), so Alt+h in the explorer never left it.
        -- false unbinds it; the toggle stays on Alt+Shift+H, and on H in the
        -- explorer. Alt+i (gitignored files) does not clash and stays as it is.
        win = {
          input = { keys = { ["<a-h>"] = false, ["<a-H>"] = { "toggle_hidden", mode = { "i", "n" } } } },
          list = { keys = { ["<a-h>"] = false, ["<a-H>"] = "toggle_hidden" } },
        },
        sources = {
          explorer = {
            -- +added -removed line counts beside each changed file's git mark,
            -- and the repo-wide total in the title (lua/util/diffstat.lua).
            -- The counts refresh every time the explorer does (a save, a
            -- stage or commit, a file appearing), in the background; when they
            -- change, only the rows and title are redrawn, not the tree.
            finder = function(opts, ctx)
              patch_tree_expand()
              inject_deleted(ctx.picker.opts.changed_only)
              -- Changed files usually sit in collapsed folders, so with the M
              -- filter on, every folder on the way to one is opened before the
              -- tree is listed. Done on each find rather than once on M, so a
              -- change that appears later (the git status refresh after an
              -- edit or a commit triggers a find) is revealed too.
              if ctx.picker.opts.changed_only then
                local Tree = require("snacks.explorer.tree")
                Tree:walk(Tree:find(ctx.filter.cwd), function(node)
                  if not node.dir or node.ignored or not node.status then
                    return false
                  end
                  node.open = true
                end, { all = true })
              end
              local root = Snacks.git.get_root(ctx.filter.cwd)
              if root then
                local picker = ctx.picker
                require("util.diffstat").refresh(root, function(tree_changed)
                  if picker.closed then
                    return
                  end
                  if tree_changed then
                    picker:find()
                  end
                  local total = require("util.diffstat").total
                  picker.title = (total.add + total.del > 0) and ("Explorer  +%d -%d"):format(total.add, total.del)
                    or "Explorer"
                  picker:update_titles()
                  picker.list:update({ force = true })
                end)
              end
              return require("snacks.picker.source.explorer").explorer(opts, ctx)
            end,
            format = function(item, picker)
              local ret = require("snacks.picker.format").file(item, picker)
              -- Both columns of the porcelain XY code set: part of the file is
              -- staged and part is not, so the mark turns yellow.
              local partial = not item.dir and item.status and item.status:match("^[MADRC][MD]$")
              local stat = not item.dir and require("util.diffstat").files[item.file]
              if not stat and not partial then
                return ret
              end
              -- Slot the counts into the right-aligned git status mark rather
              -- than adding a second right-aligned chunk, which would overlap it.
              for _, chunk in ipairs(ret) do
                local first = chunk.virt_text and chunk.virt_text[1]
                if chunk.virt_text_pos == "right_align" and first and first[2]:find("^SnacksPickerGitStatus") then
                  if partial then
                    first[2] = "SnacksPickerGitStatusPartial"
                  end
                  stat = stat or { add = 0, del = 0 }
                  local counts = {}
                  if stat.add > 0 then
                    counts[#counts + 1] = { "+" .. stat.add .. " ", "GitSignsAdd" }
                  end
                  if stat.del > 0 then
                    counts[#counts + 1] = { "-" .. stat.del .. " ", "GitSignsDelete" }
                  end
                  chunk.virt_text = vim.list_extend(counts, chunk.virt_text)
                  break
                end
              end
              return ret
            end,
            on_show = refresh_explorer_git,
            -- M narrows the tree to files git reports as changed (and the
            -- folders leading to them). Snacks has no such filter, but it
            -- already tags every tree node with its git status, and propagates
            -- it up to the parent folders, so dropping unmarked nodes is enough.
            -- Untracked folders are reported whole, so the files inside one
            -- have no status of their own and are kept through the folder's
            -- dir_status. Snacks never clears dir_status once the folder is
            -- committed, though, so it only counts while git still reports
            -- the folder itself (status set); otherwise the filter would keep
            -- showing an orphaned, long-committed folder.
            -- Statuses come from diffstat where it has one: it runs git with
            -- --no-renames, so a rename shows as its new file added and its old
            -- one deleted, and it covers the deleted files snacks skips.
            transform = function(item, ctx)
              local diffstat = require("util.diffstat")
              if not item.dir and diffstat.status[item.file] then
                item.status = diffstat.status[item.file]
              end
              if not ctx.picker.opts.changed_only or item.file == ctx.filter.cwd then
                return
              end
              if diffstat.deleted[item.file] then
                return true
              end
              if item.dir then
                for path in pairs(diffstat.deleted) do
                  if path:find(item.file .. "/", 1, true) == 1 then
                    return true
                  end
                end
              end
              local node = require("snacks.explorer.tree"):node(item.file)
              if not node then
                return false
              end
              if node.status and not node.ignored then
                return true
              end
              local parent = node.parent
              while parent do
                if parent.dir_status and parent.status and not parent.ignored then
                  return true
                end
                parent = parent.parent
              end
              return false
            end,
            -- Shows as an M flag in the title while the filter is on.
            toggles = { changed_only = "M" },
            actions = {
              explorer_changed_only = function(picker)
                picker.opts.changed_only = not picker.opts.changed_only
                -- Hidden entries have to be let through while filtering: every
                -- stow package keeps its files under a .config folder, and a
                -- hidden folder would cut the tree off above the changes.
                if picker.opts.changed_only then
                  picker.opts.hidden_before_changed_only = picker.opts.hidden
                  picker.opts.hidden = true
                  -- M means reviewing, so only the changed lines are shown
                  -- (<leader>gc), with the inline diff (<leader>gv) off to
                  -- start from the plain file; either is a keypress away.
                  -- Both are global and keep their state after M is off.
                  local changes_only = require("util.changes_only")
                  local inline_diff = require("util.inline_diff")
                  if not changes_only.enabled() then
                    changes_only.set(true)
                  end
                  if inline_diff.enabled() then
                    inline_diff.set(false)
                  end
                else
                  picker.opts.hidden = picker.opts.hidden_before_changed_only
                end
                Snacks.notify((picker.opts.changed_only and "Showing changed files only" or "Showing all files"), {
                  title = "Explorer",
                })
                vim.api.nvim_set_hl(0, "SnacksPickerToggleChangedOnly", { link = "SnacksPickerToggle", default = true })
                picker:update_titles()
                require("snacks.explorer.actions").update(picker, { refresh = true })
              end,
            },
            win = {
              list = {
                keys = {
                  -- Esc in the explorer would otherwise close it; it is toggled
                  -- with <leader>e instead.
                  ["<Esc>"] = function() end,
                  ["M"] = { "explorer_changed_only", desc = "Toggle Changed Files Only" },
                },
              },
            },
          },
        },
      },
    },
    init = function()
      vim.api.nvim_create_autocmd("FocusGained", {
        group = vim.api.nvim_create_augroup("user_explorer_git", { clear = true }),
        callback = function()
          for _, picker in ipairs(Snacks.picker.get({ source = "explorer" })) do
            refresh_explorer_git(picker)
          end
        end,
      })
    end,
    -- stylua: ignore
    keys = {
      { "<leader>e", function() Snacks.explorer() end, desc = "Explorer" },
      { "<leader><space>", function() Snacks.picker.files() end, desc = "Find Files" },
      { "<leader>,", function() Snacks.picker.buffers() end, desc = "Buffers" },
      { "<leader>/", function() Snacks.picker.grep() end, desc = "Grep" },
      { "<leader>:", function() Snacks.picker.command_history() end, desc = "Command History" },
      { "<leader>n", function() Snacks.picker.notifications() end, desc = "Notification History" },
      { "<leader>un", function() Snacks.notifier.hide() end, desc = "Dismiss All Notifications" },
      -- find
      { "<leader>ff", function() Snacks.picker.files() end, desc = "Find Files" },
      { "<leader>fb", function() Snacks.picker.buffers() end, desc = "Buffers" },
      { "<leader>fc", function() Snacks.picker.files({ cwd = vim.fn.stdpath("config") }) end, desc = "Find Config File" },
      { "<leader>fr", function() Snacks.picker.recent() end, desc = "Recent" },
      { "<leader>fR", function() Snacks.picker.recent({ filter = { cwd = true } }) end, desc = "Recent (cwd)" },
      { "<leader>fp", function() Snacks.picker.projects() end, desc = "Projects" },
      -- Live grep seeded with the visual selection, or the word under the cursor.
      -- LazyVim has this on <leader>sw; <leader>fg is where the old Telescope
      -- version of this lived.
      { "<leader>fg", function() Snacks.picker.grep_word() end, desc = "Grep Selection or Word", mode = { "n", "x" } },
      -- git
      { "<leader>gs", function() Snacks.picker.git_status() end, desc = "Git Status" },
      { "<leader>gd", function() Snacks.picker.git_diff() end, desc = "Git Diff (hunks)" },
      { "<leader>gS", function() Snacks.picker.git_stash() end, desc = "Git Stash" },
      -- search
      { "<leader>sb", function() Snacks.picker.lines() end, desc = "Buffer Lines" },
      { "<leader>sB", function() Snacks.picker.grep_buffers() end, desc = "Grep Open Buffers" },
      { "<leader>sg", function() Snacks.picker.grep() end, desc = "Grep" },
      { "<leader>sw", function() Snacks.picker.grep_word() end, desc = "Grep Selection or Word", mode = { "n", "x" } },
      { '<leader>s"', function() Snacks.picker.registers() end, desc = "Registers" },
      { "<leader>sa", function() Snacks.picker.autocmds() end, desc = "Autocmds" },
      { "<leader>sc", function() Snacks.picker.command_history() end, desc = "Command History" },
      { "<leader>sC", function() Snacks.picker.commands() end, desc = "Commands" },
      { "<leader>sd", function() Snacks.picker.diagnostics() end, desc = "Diagnostics" },
      { "<leader>sD", function() Snacks.picker.diagnostics_buffer() end, desc = "Buffer Diagnostics" },
      { "<leader>sh", function() Snacks.picker.help() end, desc = "Help Pages" },
      { "<leader>sH", function() Snacks.picker.highlights() end, desc = "Highlights" },
      { "<leader>si", function() Snacks.picker.icons() end, desc = "Icons" },
      { "<leader>sj", function() Snacks.picker.jumps() end, desc = "Jumps" },
      { "<leader>sk", function() Snacks.picker.keymaps() end, desc = "Keymaps" },
      { "<leader>sl", function() Snacks.picker.loclist() end, desc = "Location List" },
      { "<leader>sm", function() Snacks.picker.marks() end, desc = "Marks" },
      { "<leader>sM", function() Snacks.picker.man() end, desc = "Man Pages" },
      { "<leader>sp", function() Snacks.picker.lazy() end, desc = "Search for Plugin Spec" },
      { "<leader>sq", function() Snacks.picker.qflist() end, desc = "Quickfix List" },
      { "<leader>sR", function() Snacks.picker.resume() end, desc = "Resume" },
      { "<leader>su", function() Snacks.picker.undo() end, desc = "Undotree" },
      { "<leader>uC", function() Snacks.picker.colorschemes() end, desc = "Colorschemes" },
      -- LSP reference highlights (words)
      { "]]", function() Snacks.words.jump(vim.v.count1) end, desc = "Next Reference" },
      { "[[", function() Snacks.words.jump(-vim.v.count1) end, desc = "Prev Reference" },
    },
  },
}
