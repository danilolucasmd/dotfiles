; Workspaces, on Windows virtual desktops.
;
; Windows has no public call to switch to a desktop or to move another app's
; window to one, so this talks to the shell's internal COM interfaces. Their
; ids change when Microsoft changes them: if a Windows update breaks the
; workspace binds, take the new ids and method order from
; https://github.com/MScholtes/VirtualDesktop (these are VirtualDesktop11-24H2.cs,
; checked on build 26300). An unknown id fails cleanly, with a message.

class Desktops {
    static manager := 0, views := 0, public := 0
    static landing := 0     ; the desktop still waiting for focus, and tries left

    static Connect() {
        shell := ComObject("{C2F03A33-21F5-47FA-B4BB-156362A2F239}", "{6D5140C1-7436-11CE-8034-00AA006009FA}")
        this.manager := ComObjQuery(shell, "{C5E0CDCA-7B6E-41B2-9FC4-D93975CC467B}", "{53F5CA0B-158F-4124-900C-057158060B27}")
        this.views := ComObjQuery(shell, "{1841C6D7-4F9D-42C0-AF41-8747538F10E5}", "{1841C6D7-4F9D-42C0-AF41-8747538F10E5}")
        this.public := ComObject("{AA509086-5CA9-4C25-8F95-589D3C07B48A}", "{A5CD92FF-29BE-454C-8D04-D82879FB3F1B}")
    }

    ; Runs an action, reconnecting once: the connection dies whenever Explorer
    ; restarts.
    static Try(action) {
        try {
            if !this.manager
                this.Connect()
            action()
        } catch {
            try {
                this.Connect()
                action()
            } catch as e
                Osd("Workspaces unavailable: " e.Message)
        }
    }

    ; Desktop number `index`, creating the ones missing before it.
    static Get(index) {
        ComCall(3, this.manager, "uint*", &count := 0)
        loop index - count
            ComCall(11, this.manager, "ptr*", ComValue(13, 0))
        ComCall(7, this.manager, "ptr*", list := ComValue(13, 0))
        iid := Buffer(16)
        DllCall("ole32\CLSIDFromString", "str", "{3F07F4BE-B107-441A-AF0F-39D82529072C}", "ptr", iid)
        ComCall(4, list, "uint", index - 1, "ptr", iid, "ptr*", desktop := ComValue(13, 0))
        return desktop
    }

    static MoveWindow(hwnd, desktop) {
        ComCall(6, this.views, "ptr", hwnd, "ptr*", view := ComValue(13, 0))
        ComCall(4, this.manager, "ptr", view, "ptr", desktop)
    }

    static Switch(desktop) {
        ComCall(9, this.manager, "ptr", desktop)
    }

    ; Whether a window lives on a desktop. By id rather than by what is on
    ; screen, which lags behind the switch.
    static Holds(desktop, hwnd) {
        want := Buffer(16, 0), have := Buffer(16, 0)
        ComCall(4, desktop, "ptr", want)
        try ComCall(4, this.public, "ptr", hwnd, "ptr", have)
        catch
            return false
        return NumGet(want, 0, "int64") = NumGet(have, 0, "int64")
            && NumGet(want, 8, "int64") = NumGet(have, 8, "int64")
    }
}

SwitchWorkspace(index) {
    Desktops.Try(() => ShowWorkspace(index, 0))
}

; Follows the window, as Hyprland does.
MoveToWorkspace(index) {
    if hwnd := ActiveWindow()
        Desktops.Try(() => ShowWorkspace(index, hwnd))
}

ShowWorkspace(index, hwnd) {
    ; Quick presses run in order, and each drops the focus the last one was due:
    ; focusing a window on the old workspace would switch back to it.
    Critical
    Desktops.landing := 0
    desktop := Desktops.Get(index)
    if hwnd
        Desktops.MoveWindow(hwnd, desktop)
    ; Leaving focus on a window of the old desktop makes its taskbar button
    ; flash, so hand focus to the taskbar for the switch.
    try WinActivate("ahk_class Shell_TrayWnd")
    Desktops.Switch(desktop)
    if hwnd {
        WinActivate(hwnd)
        return
    }
    Desktops.landing := {desktop: desktop, tries: 10}
    SetTimer(FocusLanding, -1)
}

; Focus the topmost window over there, once it has been uncloaked. On a timer,
; since AutoHotkey ignores a key whose last press is still running.
FocusLanding() {
    Critical
    if !(landing := Desktops.landing)
        return
    try {
        for other in AppWindows() {
            ; Focus on an admin window would cut the keymaps off.
            if Desktops.Holds(landing.desktop, other) && !IsElevated(other) {
                Desktops.landing := 0
                WinActivate(other)
                return
            }
        }
    }
    ; Windows sometimes focuses the last window used there by itself.
    try {
        if (active := ActiveWindow()) && IsElevated(active)
            WinActivate("ahk_class Shell_TrayWnd")
    }
    if Desktops.landing && --landing.tries
        SetTimer(FocusLanding, -20)
    else
        Desktops.landing := 0
}
