# nvim

A config started from scratch on nvim 0.12, with no distribution underneath. It only carries what was asked for; anything else gets added when it turns out to be needed. stow keeps this README out of `$HOME`.

## Layout

```
AGENTS.md                tells agents to keep this README current
CLAUDE.md                imports AGENTS.md for Claude Code
init.lua                 requires everything below, in order
lsp/<server>.lua         one config per language server, read by vim.lsp itself
lua/config/options.lua   leader keys and editor options
lua/config/pack.lua      the plugin list (vim.pack)
lua/config/keymaps.lua   the general keymaps and the UI toggles
lua/config/autocmds.lua  q to close throwaway windows
lua/config/icons.lua     the diagnostic icons, shared by the signs and the statusline
lua/config/statusline.lua the statusline, drawn without a plugin
lua/plugins/*.lua        one file per plugin area, with that area's keymaps
lua/util/*.lua           the diff and review modes (inline, changes only, changed files, branch diff) and the explorer diffstat
nvim-pack-lock.json      plugin revisions, written by vim.pack
```

## Plugins

    Plugins are installed by nvim's own manager, `vim.pack`, on the first start, and pinned in `nvim-pack-lock.json`. `<leader>l` reviews and applies updates.

- [monokai-pro.nvim](https://github.com/danilolucasmd/monokai-pro.nvim): the colour scheme (a fork we keep alive)
- [snacks.nvim](https://github.com/folke/snacks.nvim): explorer, pickers, notifier, indent guides, toggles, git browse
- [mini.icons](https://github.com/nvim-mini/mini.icons): icons, standing in for nvim-web-devicons
- [mini.pairs](https://github.com/nvim-mini/mini.pairs): auto-closing brackets and quotes
- [mini.surround](https://github.com/nvim-mini/mini.surround): add, delete and replace surroundings
- [bufferline.nvim](https://github.com/akinsho/bufferline.nvim): buffer tabs
- [which-key.nvim](https://github.com/folke/which-key.nvim): the key hint popup, a one-column list at the bottom left (the helix preset moved to the left edge)
- [gitsigns.nvim](https://github.com/lewis6991/gitsigns.nvim): git signs, hunks, and the diff views
- [conform.nvim](https://github.com/stevearc/conform.nvim): format on save
- [blink.cmp](https://github.com/saghen/blink.cmp): completion as you type, in Insert mode and on the `:` cmdline (pinned to a release tag for its prebuilt matcher)
- [nvim-treesitter](https://github.com/nvim-treesitter/nvim-treesitter): parsers, highlighting and indent (main branch)
- [claudecode.nvim](https://github.com/coder/claudecode.nvim): sends files, selections and hunks to Claude Code

Language servers use nvim's built-in `vim.lsp.config` / `vim.lsp.enable` with the configs in `lsp/`, so nvim-lspconfig is not needed. The servers (lua-language-server, vtsls, biome, tailwindcss-language-server) and formatters (stylua, shfmt, biome) are system packages from `install.sh`. Biome and Tailwind only attach in projects that configure them. Inlay hints turn on when a server that sends them attaches; vtsls and lua_ls are configured to send them (TypeScript: parameter names on literals, parameter and return types, enum values, property types; not variable types) (`<leader>uh` turns them off), and diagnostics show their message after the code with a `●` prefix, worst first, as well as the sign.

## Keybindings

`<leader>` is Space.

which-key names each prefix in its popup (set in `lua/plugins/ui.lua`): `<leader>a` ai (Claude), `<leader>b` buffer, `<leader>c` code, `<leader>f` file/find, `<leader>g` git, `<leader>s` search, `<leader>u` ui, `<leader>x` lists, and `gs` surround. A new prefix gets a name there too.

```
# Movement
<Up> <Down> <Left> <Right> -> disabled (outside insert)
<C-h> <C-j> <C-k> <C-l>    -> disabled
<M-h/j/k/l>                -> move to split or herdr pane
j / k                      -> move by screen line

# Editing
<Esc>                      -> escape and clear hlsearch
<C-s>                      -> save file
< / > (visual)             -> indent and keep selection
<M-BS> / <C-BS>            -> delete word backward (insert, cmdline, picker input)

# Surround (mini.surround)
gsa{motion}{char}          -> add surrounding (gsaiw" quotes a word)
gsd{char}                  -> delete surrounding
gsr{old}{new}              -> replace surrounding

# Search
n / N                      -> next / prev search result

# Command line
<Up> / <Down> (cmdline)    -> history even with menu open

# Windows and buffers
q                          -> close help/quickfix/checkhealth/blame
<leader>bd                 -> delete buffer
<leader>bo                 -> delete other buffers
<S-h> / <S-l>              -> prev / next buffer
<leader>bH / <leader>bL    -> move buffer left / right
<leader>bp                 -> toggle pin
<leader>br                 -> delete buffers to the right
<leader>bl                 -> delete buffers to the left
<leader>fn                 -> new file

# Find (pickers)
<leader>e                  -> explorer
<leader>ff                 -> find files
<leader>fc                 -> find config file
<leader>sg                 -> grep
<leader>sw                 -> grep word or selection
<leader>sc                 -> command history
<leader>sd                 -> diagnostics
<leader>sk                 -> keymaps
<leader>n                  -> notification history

# LSP
gd                         -> goto definition
gr                         -> references
gI                         -> goto implementation
gy                         -> goto type definition
<leader>cd                 -> line diagnostics (Esc closes)
<leader>co                 -> organize imports

# Lists
<leader>xq                 -> toggle quickfix list

# Git
<leader>gl                 -> git log
<leader>gf                 -> git file history
<leader>gb                 -> git blame line
<leader>gB                 -> git browse
<leader>gn / <leader>gp    -> next / prev hunk
<leader>gv                 -> toggle inline diff
<leader>gV                 -> toggle side-by-side diff
<leader>gc                 -> toggle changes only
<leader>gm                 -> toggle changed files only (explorer)
<leader>gM                 -> branch diff against a picked branch (stack parent first)

# Claude
<leader>ab                 -> add current buffer to Claude
<leader>as (visual)        -> send selection to Claude
<leader>ah                 -> send hunk under cursor to Claude

# UI toggles
<leader>uf                 -> toggle autoformat (global)
<leader>uF                 -> toggle autoformat (buffer)
<leader>us                 -> toggle spelling
<leader>uw                 -> toggle wrap
<leader>uL                 -> toggle relative number
<leader>ul                 -> toggle line number
<leader>ud                 -> toggle diagnostics
<leader>uT                 -> toggle treesitter
<leader>ug                 -> toggle indent guides
<leader>uh                 -> toggle inlay hints

# Plugins
<leader>l                  -> update plugins

# Explorer
<Esc>                      -> does nothing (<leader>e closes it)
<BS>                       -> does nothing (no going up a directory)
/ and i                    -> do nothing (the explorer has no search box)
<M-H>                      -> toggle hidden files (moved off <M-h>)
```

The Claude keys also move focus to the herdr pane on the right, where Claude Code runs, so the prompt can be typed straight away.

## Features

### Statusline

`lua/config/statusline.lua` draws the lualine layout on nvim's own `'statusline'`, with no plugin: mode, branch, diagnostics, file icon and path on the left (a path too long to fit is cut from its start, shown as `...`); a spinner while a language server reports work in progress (the `LspProgress` event), `● REC @q` while a macro is being recorded, the search count (`[3/10]` while a search is highlighted), the gitsigns `+ -` counts (a modified line counts as one of each, as in the explorer) and the cursor position on the right. Its colours are read from monokai-pro's lualine theme, so they follow the theme, and the mode block and branch take the mode's colour. It sits on the bottom row: `cmdheight` is 0, ui2 shows messages in a floating window (save, undo/redo, yank, delete and put line-count, error, warning and quickfix messages go to Snacks' notifier instead, by wrapping ui2's `msg_show`), and the statusline hides while the cmdline is open so the cmdline takes its row instead of pushing it up.

### Yank highlight

Yanked text flashes briefly (`vim.hl.on_yank()` on `TextYankPost`).

### Completion

blink.cmp completes as you type (`lua/plugins/completion.lua`), from the language server (including the snippets it offers), file paths and buffer words. It uses the `enter` preset: Enter accepts, `<C-n>` / `<C-p>` move, `<C-y>` selects and accepts. Docs open beside the menu after 200ms, ghost text previews the selection, and accepting a function adds its brackets.

On the cmdline the menu only opens for `:` commands, with nothing preselected so Enter runs what was typed; Tab picks a match. nvim 0.12's own `'autocomplete'` was tried in its place and dropped: typing fast landed letters a place behind the cursor while it waited on the language server.

### Colours

monokai-pro with the `pro` filter. `plugins/theme.lua` overrides `NonText` and the `MiniIcons*` groups, so the file icons in the explorer, pickers, bufferline and statusline match the Monokai Pro palette. Diagnostic signs use Nerd Font icons (error, warning, hint, info) instead of nvim's default `E W H I` letters, the same ones the statusline shows. A file with both staged and unstaged changes gets a yellow git mark in the explorer instead of the staged green.

### `<leader>gm` (changed files only)

Snacks' explorer already tags every tree node with its git status and propagates it up to parent folders, so the filter is a matter of dropping unmarked nodes. `<leader>gm` is a global toggle (`util/changed_files.lua`) that copies its flag onto `picker.opts.changed_only` of every explorer, including one opened while it is on, and opens the explorer if none is.

In the explorer source's `transform`, while the flag is on, any item whose tree node has no git status returns `false`. Untracked folders are reported whole, so files inside one are kept through the folder's `dir_status`, but only while git still reports the folder itself, since Snacks never clears `dir_status` after a commit.

While the filter is on, hidden files are turned on too, because every stow package keeps its files under `.config`; switching it off restores whatever hidden was before. Turning it on also switches `<leader>gc` on and `<leader>gv` off, since it means reviewing and starts from the plain file with only the changed lines; both keep their state after it is off. In the finder, every folder on the way to a changed file is opened on each find, so nothing stays collapsed, including changes that appear while the filter is on.

`util/diffstat.lua` adds `+12 -3` counts beside each changed file, the total for the tree on its top folder's row, and the repo-wide total in the title, from `git diff HEAD --numstat` plus a line count of untracked files. It also lists deleted files, which are injected back into the tree since the tree is read from disk and has no node for them.

Snacks caches the explorer's git status for 15 minutes and only watches while an explorer is open, so the status is refetched whenever an explorer opens and whenever nvim regains focus. Without that, a commit made elsewhere left the filter showing files that were no longer changed.

Esc does nothing in the explorer.

### `<leader>gM` (branch diff against a branch)

Reviews the whole branch the way `<leader>gm` reviews uncommitted work: everything is compared against the merge-base with a branch picked from a list, so the branch's commits read as if they were all still unstaged. The merge-base rather than the branch tip, so whatever landed on that branch since this one was cut does not show up reversed.

The picker lists local and remote branches with the detected stack parent first and the default branch second, so Enter on an empty query takes the parent, and cancelling it changes nothing. The parent is the local branch, among those that do not already contain HEAD, whose merge-base leaves the fewest of HEAD's commits, with ties going to the branch with the fewest commits of its own past that point. It is a guess: any older branch that HEAD still contains (a finished worktree branch, say) can win over the real parent, which is why it is a default rather than automatic. The default branch comes from `origin/HEAD` (so `origin/omarchy` in this repo), falling back to `origin/main`, `origin/master`, `main` or `master`.

`<leader>gM` is not a toggle: every press opens the picker, so a branch diff that is already on can be pointed at another branch. `<leader>gm` and `<leader>gM` are two views of one review mode and exclude each other: either one switches the other off, so `<leader>gm` is how to leave the branch diff, and pressing it again clears the filter.

`util/branch_diff.lua` moves gitsigns onto that commit with `change_base(rev, true)`, for every buffer and the ones opened later. The signs, `<leader>gv`, `<leader>gV`, `<leader>gc` and the statusline counts all follow, and since gitsigns computes no staged hunks against a commit, everything shows as one set of changes.

In the explorer, `util/diffstat.lua` diffs against the merge-base too (`git diff <rev> --numstat` and `--name-status`, plus untracked files), and its statuses replace the tree's own, which come from `git status` and know nothing of the branch's commits. A folder counts as changed when a changed path is under it, and the folders on the way to every changed file are opened. The title shows `Explorer vs <branch>` with the totals; it shares `<leader>gm`'s filter, which is why only the changed files are listed.

### `<leader>gv` (inline diff)

gitsigns can draw a unified diff inside the real buffer with `require("gitsigns").diffthis(nil, { unified = true })`. Removed lines show as virtual lines, added text is tinted, and the buffer stays editable.

gitsigns ties that view to one window and buffer, so `util/inline_diff.lua` makes it a global mode: `vim.g.inline_diff` is flipped by the key, and a `BufEnter` autocmd reopens the view in whichever file window is entered while it is on. A gitsigns update hook opens it for a file that attaches after `BufEnter`, and closes it when a commit leaves the buffer clean.

gitsigns' number-column highlight is on while the mode is active. The diff highlight groups are set to background-only colours in `plugins/theme.lua`, so syntax colours still show through.

### `<leader>gV` (side-by-side diff)

The index version opens read-only in a vertical split on the left, in vim's diff mode, with `]c` / `[c` between changes. Toggling it off closes the `gitsigns://` window.

### `<leader>gc` (changes only)

Plain folding. `util/changes_only.lua` reads the hunks from gitsigns' cache (`require("gitsigns.cache").cache[buf]`, both `hunks` and `hunks_staged`) and marks every line more than 3 lines from a hunk as hidden.

A custom `foldexpr` folds the hidden runs, and a custom `foldtext` draws each fold as a divider with the hidden line count and the next hunk's header. `zo` / `zc` still work.

It is a global mode like the inline diff: a flag applied on `BufEnter` / `WinEnter` to each file window, saving each window's fold options and restoring them when switched off. The folds are rebuilt when gitsigns updates and the hunks moved. It works together with `<leader>gv`, since the deleted virtual lines are anchored inside the context that stays open.

### Alt+hjkl across nvim splits and herdr panes

herdr side: `herdr/.config/herdr/config.toml` binds `alt+h/j/k/l` to `navigate.sh <left|down|up|right>`. The script runs `herdr pane process-info --current`; if the pane runs nvim it forwards the key with `herdr pane send-keys <pane> alt+<key>`, otherwise it runs `herdr pane focus --direction <dir> --current`.

nvim side: `<M-hjkl>` checks for a split in that direction (`winnr("h")` and so on) and moves to it. At the edge it calls `herdr pane focus --direction <dir> --pane $HERDR_PANE_ID`. `--pane` rather than `--current`, because from inside a pane `--current` can resolve to whichever pane the herdr UI has focused.

In insert, visual and terminal mode the key is remapped through `<C-\><C-n>` first, so you never land in another pane still typing. A Lua callback cannot do this itself, since one fired from Insert returns to Insert.

When focus is in a floating window (the Snacks explorer), the neighbour is looked up from the split under the float (`nvim_win_get_config(win).win`); otherwise Alt+h from the explorer skips the herdr pane. Snacks' pickers bind `<M-h>` to toggle hidden files, which would shadow this, so that toggle is moved to `<M-H>`.
