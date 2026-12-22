# dotfiles (windows)

The keymaps from the `arch` branch, on Windows 11 with AutoHotkey v2.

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
| `super+F` / `super+shift+F` | Maximize / fullscreen |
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

## Not ported

- Panels with no Windows counterpart: agent usage, reminders, calendar, weather,
  battery, now playing, bar extras.
- `super+/` (split direction) and `super+shift+ctrl+F` (floating): Windows does
  not tile, so there is nothing to toggle.
- MangoHud, the lid switch and the brightness keys.
- The kanata layer. It is only for the ThinkPad's own keyboard; the Lily58 does
  the same in its firmware.

## Limits

- The keymaps do nothing while a program running as admin has focus, Task
  Manager included. Windows blocks that for programs that are not admin.
- Workspaces use interfaces Microsoft does not document, so a Windows update can
  break them. `autohotkey/lib/desktops.ahk` says where to get the new ids.
