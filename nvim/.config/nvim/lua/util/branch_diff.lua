-- Reviews a whole branch the way <leader>gm reviews uncommitted work: everything
-- is compared against the merge-base with the default branch, so the branch's
-- commits read as if they were all still unstaged. It is a global mode, switched
-- on by <leader>gM through pick() and off by <leader>gm, which it excludes;
-- plugins/git.lua wires the two together.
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

-- The branch a stacked branch was cut from: of the local branches that do not
-- already contain HEAD (so not HEAD's own branch or the ones stacked above it),
-- the one whose merge-base leaves the fewest of HEAD's commits, then the one
-- with the fewest commits of its own past that point. The default branch is a
-- candidate too, so a branch that is not stacked lands on main. One
-- rev-list per branch is the cost; it runs only when the picker opens.
local function detect_parent(root, default)
  local refs = git(root, { "for-each-ref", "--no-contains=HEAD", "--format=%(refname:short)", "refs/heads" }) or ""
  local candidates = vim.split(refs, "\n", { trimempty = true })
  if default and not vim.tbl_contains(candidates, default) then
    candidates[#candidates + 1] = default
  end
  local best, best_mine, best_theirs
  for _, ref in ipairs(candidates) do
    local counts = git(root, { "rev-list", "--left-right", "--count", ref .. "...HEAD" })
    local theirs, mine = (counts or ""):match("^(%d+)%s+(%d+)$")
    theirs, mine = tonumber(theirs), tonumber(mine)
    if mine and mine > 0 then
      if not best or mine < best_mine or (mine == best_mine and theirs < best_theirs) then
        best, best_mine, best_theirs = ref, mine, theirs
      end
    end
  end
  return best
end

---@param target? string the branch to compare against; the default branch when nil
function M.set(on, target)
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
  target = target or default_branch(root)
  local rev = target and git(root, { "merge-base", "HEAD", target })
  if not rev then
    Snacks.notify.warn(target and ("No common history with " .. target) or "No default branch to compare against", { title = "Branch Diff" })
    return
  end
  state = { rev = rev, target = target }
  require("gitsigns").change_base(rev, true)
  refresh_explorers()
  Snacks.notify(("Diffing against %s (%s)"):format(target, rev:sub(1, 7)), { title = "Branch Diff" })
end

-- The branch picker <leader>gM opens. The detected stack parent comes first and
-- the default branch second, so Enter on an empty query is the usual choice;
-- the rest follow in for-each-ref's order, local before remote. HEAD's own
-- branch is left out, since comparing against it shows nothing.
---@param on_set? fun() called after the mode is switched on
function M.pick(on_set)
  local root = Snacks.git.get_root(vim.fn.getcwd())
  if not root then
    Snacks.notify.warn("Not in a git repository", { title = "Branch Diff" })
    return
  end
  local default = default_branch(root)
  local parent = detect_parent(root, default)
  local current = git(root, { "branch", "--show-current" })
  local lines = git(root, {
    "for-each-ref",
    "--format=%(refname:short)%09%(objectname:short)%09%(subject)",
    "refs/heads",
    "refs/remotes",
  }) or ""
  local first, rest = {}, {}
  for _, line in ipairs(vim.split(lines, "\n", { trimempty = true })) do
    local branch, commit, msg = line:match("^([^\t]+)\t([^\t]+)\t?(.*)$")
    if branch and branch ~= current and not branch:match("/HEAD$") and branch ~= "origin" then
      local item = { text = branch, branch = branch, commit = commit, msg = msg, cwd = root }
      if branch == parent then
        table.insert(first, 1, item)
      elseif branch == default then
        first[#first + 1] = item
      else
        rest[#rest + 1] = item
      end
    end
  end
  Snacks.picker.pick({
    title = "Branch Diff against",
    items = vim.list_extend(first, rest),
    format = "git_branch",
    preview = "git_log",
    sort = { fields = { "score:desc", "idx" } },
    confirm = function(picker, item)
      picker:close()
      if item then
        M.set(true, item.branch)
        if on_set and M.enabled() then
          on_set()
        end
      end
    end,
  })
end

return M
