-- snacks.nvim is a bundle; only the modules enabled here are active. bufdelete,
-- gitbrowse and toggle need no enabling.

-- Snacks caches the explorer's git status for 15 minutes and only refreshes it
-- early when it sees .git/index change, and only watches while an explorer is
-- open. A commit made with the explorer closed (a shell, lazygit, Claude) left
-- it marking files that were no longer changed, which the M filter then kept
-- showing, so the status is refetched whenever an explorer opens and whenever
-- nvim regains focus.
local function refresh_explorer_git(picker)
  local root = Snacks.git.get_root(picker:cwd())
  if root then
    require("snacks.explorer.git").refresh(root)
  end
  require("snacks.explorer.actions").update(picker, { refresh = true })
end

-- The explorer tree is read from disk, so files git reports as deleted have no
-- node. They are linked into it here, and Tree.expand is wrapped because
-- rescanning a folder drops any child that is not on disk.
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

local explorer = {
  on_show = refresh_explorer_git,

  finder = function(opts, ctx)
    local changed_only = ctx.picker.opts.changed_only
    patch_tree_expand()
    inject_deleted(changed_only)
    -- Changed files usually sit in collapsed folders, so with the filter on,
    -- every folder on the way to one is opened before the tree is listed. Done
    -- on each find rather than once on M, so a change that appears later (the
    -- git refresh after an edit or commit triggers a find) is revealed too.
    if changed_only then
      local Tree = require("snacks.explorer.tree")
      Tree:walk(Tree:find(ctx.filter.cwd), function(node)
        if not node.dir or node.ignored or not node.status then
          return false
        end
        node.open = true
      end, { all = true })
    end
    -- The +added -removed counts are fetched in the background; when they
    -- change only the rows and title are redrawn, not the tree.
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
        picker.title = (total.add + total.del > 0) and ("Explorer  +%d -%d"):format(total.add, total.del) or "Explorer"
        picker:update_titles()
        picker.list:update({ force = true })
      end)
    end
    return require("snacks.picker.source.explorer").explorer(opts, ctx)
  end,

  -- Slots the counts into the right-aligned git status mark rather than adding
  -- a second right-aligned chunk, which would overlap it. A file with both
  -- staged and unstaged changes (both porcelain XY columns set) gets a yellow
  -- mark instead of the staged green.
  format = function(item, picker)
    local ret = require("snacks.picker.format").file(item, picker)
    local partial = not item.dir and item.status and item.status:match("^[MADRC][MD]$")
    local stat = not item.dir and require("util.diffstat").files[item.file]
    if not stat and not partial then
      return ret
    end
    stat = stat or { add = 0, del = 0 }
    for _, chunk in ipairs(ret) do
      local first = chunk.virt_text and chunk.virt_text[1]
      if chunk.virt_text_pos == "right_align" and first and first[2]:find("^SnacksPickerGitStatus") then
        if partial then
          first[2] = "SnacksPickerGitStatusPartial"
        end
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

  -- M narrows the tree to files git reports as changed and the folders leading
  -- to them. Snacks already tags every tree node with its git status and
  -- propagates it up to parent folders, so dropping unmarked nodes is enough.
  --
  -- Untracked folders are reported whole, so the files inside one have no
  -- status of their own and are kept through the folder's dir_status. Snacks
  -- never clears dir_status once the folder is committed, though, so it only
  -- counts while git still reports the folder itself (status set).
  --
  -- Statuses come from diffstat where it has one: it runs git with
  -- --no-renames, so a rename shows as its new file added and its old one
  -- deleted, and it covers the deleted files snacks skips.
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

  toggles = { changed_only = "M" },

  actions = {
    explorer_changed_only = function(picker)
      picker.opts.changed_only = not picker.opts.changed_only
      -- Hidden entries are let through while filtering: every stow package
      -- keeps its files under a .config folder, and a hidden folder would cut
      -- the tree off above the changes.
      if picker.opts.changed_only then
        picker.opts.hidden_before_changed_only = picker.opts.hidden
        picker.opts.hidden = true
        -- M means reviewing, so only the changed lines are shown (<leader>gc),
        -- with the inline diff (<leader>gv) off to start from the plain file;
        -- either is a keypress away. Both are global and keep their state
        -- after M is off.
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
      Snacks.notify(picker.opts.changed_only and "Showing changed files only" or "Showing all files", {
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
        -- Esc would otherwise close the explorer; <leader>e toggles it.
        ["<Esc>"] = function() end,
        ["M"] = { "explorer_changed_only", desc = "Toggle Changed Files Only" },
      },
    },
  },
}

require("snacks").setup({
  explorer = { enabled = true },
  indent = { enabled = true },
  notifier = { enabled = true },
  -- Git signs on the right of the numbers and fold icons on the left, which is
  -- how the inline diff's number-column highlight (<leader>gv) reads.
  statuscolumn = { enabled = true },
  picker = {
    enabled = true,
    -- Snacks toggles hidden files on Alt+h, buffer-locally, which shadows the
    -- global <M-h> that moves to the split or herdr pane on the left, so Alt+h
    -- from the explorer never left it. The toggle moves to Alt+Shift+h (and
    -- stays on H in the explorer).
    win = {
      input = { keys = { ["<a-h>"] = false, ["<a-H>"] = { "toggle_hidden", mode = { "i", "n" } } } },
      list = { keys = { ["<a-h>"] = false, ["<a-H>"] = "toggle_hidden" } },
    },
    sources = { explorer = explorer },
  },
})

vim.api.nvim_create_autocmd("FocusGained", {
  group = vim.api.nvim_create_augroup("user_explorer_git", { clear = true }),
  callback = function()
    for _, picker in ipairs(Snacks.picker.get({ source = "explorer" })) do
      refresh_explorer_git(picker)
    end
  end,
})
