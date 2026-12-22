-- Reviews a whole branch the way <leader>gm reviews uncommitted work: everything
-- is compared against the merge-base with the default branch, so the branch's
-- commits read as if they were all still unstaged. It is a global mode, toggled
-- with <leader>gM, which also turns on <leader>gm's changed-files filter.
--
-- gitsigns does the buffer side through change_base(rev, true), which moves the
-- base of every attached buffer and of the ones attached later. Signs, the
-- inline diff (<leader>gv), the side-by-side diff (<leader>gV) and changes-only
-- (<leader>gc) all follow, since they read the hunks or the revision from
-- gitsigns. Against a commit gitsigns computes no staged hunks, so everything
-- shows as one set of changes. The explorer side is util/diffstat.lua, which
-- asks base() what to diff against.
--
-- The merge-base, not the default branch's tip: diffing against the tip would
-- also show, reversed, whatever landed on the default branch since this branch
-- was cut.
local M = {}

local state = nil ---@type {rev: string, target: string}?

local function git(root, args)
  local r = vim.system(vim.list_extend({ "git", "--no-pager" }, args), { cwd = root, text = true }):wait()
  return r.code == 0 and vim.trim(r.stdout or "") or nil
end

-- origin/HEAD names the remote's default branch (origin/omarchy in the
-- dotfiles), so a repo whose main is not called main still works. A clone
-- without it falls back to the usual names.
local function default_branch(root)
  local head = git(root, { "symbolic-ref", "--short", "refs/remotes/origin/HEAD" })
  if head and head ~= "" then
    return head
  end
  for _, ref in ipairs({ "origin/main", "origin/master", "main", "master" }) do
    if git(root, { "rev-parse", "--verify", "--quiet", ref }) then
      return ref
    end
  end
end

---@return string? rev the merge-base commit while the mode is on
function M.base()
  return state and state.rev
end

---@return string? target the branch being compared against, e.g. origin/main
function M.target()
  return state and state.target
end

function M.enabled()
  return state ~= nil
end

local function refresh_explorers()
  for _, picker in ipairs(Snacks.picker.get({ source = "explorer" })) do
    require("snacks.explorer.actions").update(picker, { refresh = true })
  end
end

function M.set(on)
  if not on then
    state = nil
    require("gitsigns").change_base(nil, true)
    refresh_explorers()
    Snacks.notify("Diffing against the index again", { title = "Branch Diff" })
    return
  end
  local root = Snacks.git.get_root(vim.fn.getcwd())
  if not root then
    Snacks.notify.warn("Not in a git repository", { title = "Branch Diff" })
    return
  end
  local target = default_branch(root)
  local rev = target and git(root, { "merge-base", "HEAD", target })
  if not rev then
    Snacks.notify.warn("No default branch to compare against", { title = "Branch Diff" })
    return
  end
  state = { rev = rev, target = target }
  require("gitsigns").change_base(rev, true)
  refresh_explorers()
  Snacks.notify(("Diffing against %s (%s)"):format(target, rev:sub(1, 7)), { title = "Branch Diff" })
end

return M
