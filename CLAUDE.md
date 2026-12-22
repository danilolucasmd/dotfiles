# dotfiles (windows)

Windows 11 branch: the `arch` branch's Hyprland keymaps, in AutoHotkey v2.
`README.md` documents every keymap. Update it in the same change.

- `autohotkey/keymaps.ahk` holds every bind, always through `Bind()` with a
  description: that table is what `super+?` shows. The actions are in
  `autohotkey/lib/`.
- The source of truth for what a key should do is
  `git show arch:hypr/.config/hypr/hyprland.lua`.
- The running keymaps are this folder, loaded by a shortcut in Startup. An edit
  needs a reload from the tray icon.
- `herdr/config.toml` is ported from `git show arch:herdr/.config/herdr/config.toml`.
  Check it with `herdr config check`.
- `nvim/` is ported from `git show arch:nvim/.config/nvim/...`. Read `nvim/AGENTS.md`
  before changing it.
- Check a change without running it:
  `AutoHotkey64.exe /ErrorStdOut /validate autohotkey\keymaps.ahk`
- Nothing in this repo may run as admin except `enable-super-l.ps1`, by hand.

Commits are conventional and lowercase, and never made unless asked.
