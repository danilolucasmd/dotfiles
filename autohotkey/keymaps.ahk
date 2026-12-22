; The Hyprland keymaps from the `arch` branch (hypr/.config/hypr/hyprland.lua),
; on Windows. What has no equivalent here, and why, is listed in README.md.

#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn All, OutputDebug
SetWinDelay -1
CoordMode "Mouse", "Screen"
CoordMode "ToolTip", "Screen"
CoordMode "Pixel", "Screen"
; Real pixels everywhere, so window frames and monitor bounds agree when the
; display is scaled.
DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")

#Include lib\windows.ahk
#Include lib\desktops.ahk
#Include lib\tiling.ahk
#Include lib\audio.ahk
#Include lib\capture.ahk

; Every bind goes through here and carries a description, as in hyprland.lua:
; super+? lists this table, so the sheet cannot drift from the binds.
; The $ forces the keyboard hook. Without it Windows would keep the Win combos
; it already owns, and the binds below that send another bound combo (super+S
; sends Win+Shift+S) would trigger each other.
Binds := []
Bind(keys, label, desc, action) {
    Hotkey("$" keys, (*) => action())
    if label != ""
        Binds.Push([label, desc])
}

; General
Bind("#t", "Super+T", "Open terminal", () => Run("wt.exe"))
Bind("#w", "Super+W", "Close window", CloseWindow)
Bind("#Space", "Super+Space", "App launcher (Start)", () => Send("^{Esc}"))
Bind("#e", "Super+E", "Emoji picker", () => Send("#."))
Bind("!Space", "Alt+Space", "Cycle keyboard layout", () => Send("#{Space}"))
Bind("#Esc", "Super+Escape", "Lock screen", LockScreen)
; sc035 is the / key and sc02B the \ key, by position: on the US intl layout
; some punctuation is a dead key.
Bind("#+sc035", "Super+?", "Show all keybinds", ToggleKeybindSheet)
Bind("#sc02B", "Super+\", "1Password quick access", OnePassword)

; The Hyprland panels that Windows has a counterpart for. Super+V (clipboard
; history) and Super+N (notifications) are already the same keys on Windows, so
; they are left alone.
Bind("#o", "Super+O", "Audio output picker", () => Send("#^v"))
Bind("#i", "Super+I", "Audio input settings", () => Run("ms-settings:sound"))
Bind("#b", "Super+B", "Bluetooth settings", () => Run("ms-settings:bluetooth"))
Bind("#d", "Super+D", "Display settings", () => Run("ms-settings:display"))
Bind("#+w", "Super+Shift+W", "Networks", () => Run("ms-availablenetworks:"))
Bind("#p", "Super+P", "Performance (Task Manager)", () => Run("taskmgr.exe"))

; Focus with hjkl, swap with shift.
; Super+L needs enable-super-l.ps1 first: Windows takes Win+L before any hook.
for key, dir in Map("h", "left", "j", "down", "k", "up", "l", "right") {
    Bind("#" key, "Super+" StrUpper(key), "Focus window " dir, FocusDirection.Bind(dir))
    Bind("#+" key, "Super+Shift+" StrUpper(key), "Swap window " dir, SwapDirection.Bind(dir))
}

; Workspaces are Windows virtual desktops, created on demand.
loop 10 {
    key := Mod(A_Index, 10)
    Bind("#" key, "Super+" key, "Switch to workspace " A_Index, SwitchWorkspace.Bind(A_Index))
    Bind("#+" key, "Super+Shift+" key, "Move window to workspace " A_Index, MoveToWorkspace.Bind(A_Index))
}

; sc033 and sc034 are the < and > keys.
Bind("#sc033", "Super+<", "Shrink window width", ResizeWindow.Bind(-100, 0))
Bind("#sc034", "Super+>", "Grow window width", ResizeWindow.Bind(100, 0))
Bind("#+sc033", "Super+Shift+<", "Shrink window height", ResizeWindow.Bind(0, -100))
Bind("#+sc034", "Super+Shift+>", "Grow window height", ResizeWindow.Bind(0, 100))
Bind("#LButton", "Super+Left drag", "Move window with mouse", DragMove)
Bind("#RButton", "Super+Right drag", "Resize window with mouse", DragResize)
Bind("#f", "Super+F", "Maximize window", ToggleMaximize)
Bind("#+f", "Super+Shift+F", "Fullscreen window", ToggleFullscreen)

Bind("#sc035", "Super+/", "Toggle split direction", ToggleSplit)
Bind("#^+f", "Super+Ctrl+Shift+F", "Toggle floating", ToggleFloating)

; Screenshots and recording, through the Snipping Tool. Super+Shift+T (copy
; text from a region) is already the same key on Windows 11.
Bind("#s", "Super+S", "Screenshot region or window", () => Send("#+s"))
Bind("#^s", "Super+Ctrl+S", "Screenshot region or window to clipboard", () => Send("#+s"))
Bind("#+s", "Super+Shift+S", "Screenshot fullscreen", () => Send("#{PrintScreen}"))
Bind("#^+s", "Super+Ctrl+Shift+S", "Screenshot fullscreen to clipboard", MonitorToClipboard)
Bind("#r", "Super+R", "Screen record region", () => Send("#+r"))
Bind("#+r", "Super+Shift+R", "Screen record focused app (Game Bar)", () => Send("#!r"))
Bind("#+p", "Super+Shift+P", "Color picker", PickColor)

; Volume. Ctrl is the fine step, shift the audible confirmation.
for mods, name in Map("", "", "^", "Ctrl+", "+", "Shift+", "^+", "Ctrl+Shift+") {
    step := InStr(mods, "^") ? 1 : 5
    ding := InStr(mods, "+") > 0
    suffix := (step = 1 ? " (fine)" : "") (ding ? " with sound" : "")
    Bind(mods "Volume_Up", name "Volume up", "Volume up" suffix, ChangeVolume.Bind(step, ding))
    Bind(mods "Volume_Down", name "Volume down", "Volume down" suffix, ChangeVolume.Bind(-step, ding))
}
; The knob click toggles the mic, not the output.
Bind("Volume_Mute", "Mute", "Toggle microphone mute", ToggleMic)

Tiler.Start()

OnePassword() {
    exe := EnvGet("LOCALAPPDATA") "\1Password\app\8\1Password.exe"
    if FileExist(exe)
        Run('"' exe '" --quick-access')
    else
        Osd("1Password is not installed")
}

; Once enable-super-l.ps1 has turned Win+L off, Windows refuses every lock
; request, so the lock goes through the scheduled task that script registers.
LockScreen() {
    off := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\System", "DisableLockWorkstation", 0)
    if off
        Run('schtasks.exe /run /tn "dotfiles-lock"', , "Hide")
    else
        DllCall("LockWorkStation")
}

ToggleKeybindSheet() {
    static sheet := 0
    if sheet {
        sheet.Destroy()
        sheet := 0
        return
    }
    sheet := Gui("+AlwaysOnTop -MinimizeBox", "Keybinds")
    sheet.SetFont("s10", "Segoe UI")
    list := sheet.Add("ListView", "w560 r28 NoSort", ["Key", "Action"])
    for row in Binds
        list.Add(, row*)
    list.ModifyCol(1, 200)
    list.ModifyCol(2, 330)
    close := (*) => (sheet ? ToggleKeybindSheet() : 0)
    sheet.OnEvent("Escape", close)
    sheet.OnEvent("Close", close)
    sheet.Show()
}

; A short message at the bottom of the screen.
Osd(text) {
    MonitorGetWorkArea(, &l, , &r, &b)
    ToolTip(text, (l + r) // 2 - 40, b - 80)
    SetTimer(() => ToolTip(), -1200)
}
