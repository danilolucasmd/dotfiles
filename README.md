# dotfiles (windows)

The keymaps, tiling, herdr and nvim config from the `arch` branch, on Windows 11 with
AutoHotkey v2.

## Install

```powershell
git clone -b windows https://github.com/danilolucasmd/dotfiles.git $HOME\dotfiles
powershell -ExecutionPolicy Bypass -File $HOME\dotfiles\install.ps1
```

That installs AutoHotkey if it is missing, starts the keymaps and adds them to
the Startup folder. They run straight from this folder: after an edit, right
click the green H tray icon and choose Reload Script.

Then, for `super+L`:

```powershell
powershell -ExecutionPolicy Bypass -File $HOME\dotfiles\enable-super-l.ps1
```

Windows takes `Win+L` before any program can see it, and only a policy that
turns off locking gives it back. The script asks for admin, sets that policy and
registers a small task so `super+Escape` can still lock. While it is on, the
Lock entries in the Start menu and on Ctrl+Alt+Del are gone too. Add `-Undo` to
reverse it. Until it is run, `super+L` locks the screen as usual.

## Keymaps

`super` is the Windows key. `super+?` shows this list on screen.

| Key | Action |
| --- | --- |
| `super+T` | Terminal (Windows Terminal) |
| `super+W` | Close window |
| `super+Space` | Start menu, as the launcher |
| `super+V` | Clipboard history (built in) |
| `super+E` | Emoji picker |
| `super+N` | Notifications (built in) |
| `super+O` / `super+I` | Audio output picker / sound settings |
| `super+B` / `super+D` | Bluetooth / display settings |
| `super+shift+W` | Networks |
| `super+P` | Task Manager |
| `super+\` | 1Password quick access, once installed |
| `alt+Space` | Cycle keyboard layout |
| `super+Escape` | Lock |
| `super+HJKL` | Focus window in that direction |
| `super+shift+HJKL` | Swap with the window in that direction |
| `super+1..0` | Switch to workspace 1 to 10 |
| `super+shift+1..0` | Move window to that workspace and follow it |
| `super+<` / `super+>` | Shrink / grow width, height with shift |
| `super+drag` | Move with the left button, resize with the right |
| `super+/` | Toggle split direction |
| `super+shift+ctrl+F` | Toggle floating |
| `super+F` / `super+shift+F` | Maximize, keeping the gaps / fullscreen |
| `alt+Tab` | Cycle windows (built in) |
| `super+S` | Screenshot a region or window |
| `super+ctrl+S` | The same: the Snipping Tool always copies, and saves if its auto-save is on |
| `super+shift+S` | Screenshot the whole screen to a file |
| `super+ctrl+shift+S` | Screenshot the monitor to the clipboard only |
| `super+shift+T` | Copy text from a region (built in) |
| `super+R` | Record a region |
| `super+shift+R` | Record the focused app (Game Bar) |
| `super+shift+P` | Color picker, copies lowercase hex |
| Volume keys | 5% steps, 1% with ctrl, with a sound on shift |
| Mute key | Toggle every microphone |

Workspaces are Windows virtual desktops, created the first time they are used.

## Tiling

Windows tile by themselves, like Hyprland's dwindle layout. A new window splits
the focused one: side by side if it is wider than tall, stacked otherwise.
Closing, minimizing or floating a window gives its space back. Each workspace
and monitor has its own layout.

Dropping a window on another splits that one, on the side of the pointer.
Dragging an edge moves the split.

Dialogs, fixed-size windows, always-on-top windows and programs running as admin
float. To always float a program, add it to `FloatingApps` at the top of
`autohotkey/lib/tiling.ahk`, where the gap size is too.

## herdr

`herdr/config.toml` is the `arch` config for [herdr](https://herdr.dev).
`install.ps1` installs herdr if it is missing (the desktop app is separate) and
points `HERDR_CONFIG_PATH` at the config, so herdr reads it straight from
this folder; its sessions and logs stay in `%APPDATA%\herdr`. After an edit, run
`herdr config check`, then `herdr server reload-config`.

| Key | Action |
| --- | --- |
| `alt+HJKL` | Focus the nvim split or pane in that direction |
| `alt+shift+HJKL` | Swap with the pane in that direction |
| `alt+1..9` | Switch to tab |
| `alt+F` | Zoom the pane |
| `alt+,` / `alt+.` | Resize the split left / right, up / down with shift |
| `ctrl+B` then `S` | Workspace picker |
| `ctrl+B` then `.` | Settings |
| `ctrl+B` then `shift+O` | Open worktree |

The herdr desktop app does not read this file. Its keys are in
`~/.config/herdr-app/keys.json`.

## nvim

`nvim/` is the `arch` config, with its own `README.md`. `install.ps1` links it to
`%LOCALAPPDATA%\nvim` and installs Neovim, the language servers and formatters, and
a C compiler for the tree-sitter parsers, all without admin. Neovim comes from its
release zip, since the winget package needs admin: to update it, change the version
and hash in `install.ps1` and delete `%LOCALAPPDATA%\Programs\nvim-win64`.

Smart App Control blocks `stylua.exe`, so Lua files are not formatted on save while
it is on.

## Taskbar

`install.ps1` makes the taskbar small, puts it on the top edge, aligns it left,
hides the task view button and shows the open windows of every workspace, then
restarts Explorer if any of that changed.
Moving it needs a Windows 11 build that has the setting. Hide the widgets button
by hand in Settings: Windows blocks scripts from changing it.

## Windows Terminal

`install.ps1` installs JetBrainsMono Nerd Font for the current user and sets it at
size 9, with the `#2C292F` background from the `arch` ghostty config. A font or
background already in the defaults of `settings.json` is kept.

It also sets `launchMode` to `focus`, so windows open with no tabs and no
title bar. "Toggle focus mode" in the command palette (`ctrl+shift+P`) brings
them back for one window.

## Not ported
- Panels with no Windows counterpart: agent usage, reminders, calendar, weather,
  battery, now playing, bar extras.
- MangoHud, the lid switch and the brightness keys.
- The kanata layer. It is only for the ThinkPad's own keyboard; the Lily58 does
  the same in its firmware.
- The `herdr-clone-layout` and `herdr-terminal` herdr plugins (so no ``ctrl+` ``),
  which are `sh` scripts that only declare Linux and macOS.

## Limits

- Some programs refuse to get smaller than a certain size and overlap their
  neighbour when their tile is smaller than that.
- The layout is not saved: reloading the keymaps tiles the open windows afresh.
- The keymaps do nothing while a program running as admin has focus, Task
  Manager included. Windows blocks that for programs that are not admin.
  Switching workspace never focuses such a window: click it to use it, and click
  another window or the taskbar to get the keys back. `install.ps1` turns off the
  built-in `super+number`, which would otherwise open taskbar apps meanwhile.
- Workspaces use interfaces Microsoft does not document, so a Windows update can
  break them. `autohotkey/lib/desktops.ahk` says where to get the new ids.
