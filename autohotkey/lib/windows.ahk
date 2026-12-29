; Focus, swap, resize, drag, maximize and fullscreen.

; The focused window, or 0 on the desktop and taskbar. Closing or moving those
; is never meant, and closing the desktop opens the shutdown dialog.
ActiveWindow() {
    hwnd := WinExist("A")
    if !hwnd
        return 0
    return WinGetClass(hwnd) ~= "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd)$" ? 0 : hwnd
}

; The windows alt+tab would show on this desktop, topmost first.
AppWindows() {
    found := []
    for hwnd in WinGetList() {
        try {
            ex := WinGetExStyle(hwnd)
            ; Tool windows and no-activate overlays, unless they ask for a
            ; taskbar button.
            if (ex & 0x08000080) && !(ex & 0x40000)
                continue
            if WinGetTitle(hwnd) = "" || WinGetMinMax(hwnd) = -1
                continue
            if WinGetClass(hwnd) = "Progman"
                continue
            ; Cloaked: on another virtual desktop, or a suspended store app.
            DllCall("dwmapi\DwmGetWindowAttribute", "ptr", hwnd, "uint", 14, "uint*", &cloaked := 0, "uint", 4)
            if !cloaked
                found.Push(hwnd)
        }
    }
    return found
}

; Whether a window's program runs as admin, which hides the keyboard from the
; keymaps while it has focus. Being refused an answer means it does.
IsElevated(hwnd) {
    process := DllCall("OpenProcess", "uint", 0x1000, "int", false, "uint", WinGetPID(hwnd), "ptr")
    if !process
        return true
    opened := DllCall("advapi32\OpenProcessToken", "ptr", process, "uint", 0x8, "ptr*", &token := 0)
    DllCall("CloseHandle", "ptr", process)
    if !opened
        return true
    DllCall("advapi32\GetTokenInformation", "ptr", token, "int", 20, "uint*", &elevated := 0, "uint", 4, "uint*", 0)
    DllCall("CloseHandle", "ptr", token)
    return elevated != 0
}

; The visible frame. WinGetPos includes invisible resize borders, which would
; leave gaps when two windows trade places.
Frame(hwnd) {
    rect := Buffer(16, 0)
    DllCall("dwmapi\DwmGetWindowAttribute", "ptr", hwnd, "uint", 9, "ptr", rect, "uint", 16)
    l := NumGet(rect, 0, "int"), t := NumGet(rect, 4, "int")
    r := NumGet(rect, 8, "int"), b := NumGet(rect, 12, "int")
    return {x: l, y: t, w: r - l, h: b - t, cx: (l + r) / 2, cy: (t + b) / 2}
}

SetFrame(hwnd, x, y, w, h) {
    f := Frame(hwnd)
    WinGetPos(&wx, &wy, &ww, &wh, hwnd)
    WinMove(x + wx - f.x, y + wy - f.y, w + ww - f.w, h + wh - f.h, hwnd)
}

; The nearest window in a direction, by centre. Being off to the side counts
; double, so the window straight ahead wins over a closer diagonal one, and a
; window mostly off to the side is not in that direction at all.
Neighbour(hwnd, dir) {
    ; A maximized tile looks around from its own place, not from the middle.
    if Tiler.leaves.Has(hwnd) {
        leaf := Tiler.leaves[hwnd]
        from := {cx: leaf.x + leaf.w / 2, cy: leaf.y + leaf.h / 2}
    } else
        from := Frame(hwnd)
    best := 0, bestScore := 0
    for other in AppWindows() {
        if other = hwnd
            continue
        f := Frame(other)
        dx := f.cx - from.cx, dy := f.cy - from.cy
        switch dir {
            case "left": ahead := -dx, side := Abs(dy)
            case "right": ahead := dx, side := Abs(dy)
            case "up": ahead := -dy, side := Abs(dx)
            case "down": ahead := dy, side := Abs(dx)
        }
        if ahead <= 0 || side > 2 * ahead
            continue
        score := ahead + 2 * side
        if !best || score < bestScore
            best := other, bestScore := score
    }
    return best
}

FocusDirection(dir) {
    if hwnd := ActiveWindow() {
        if other := Neighbour(hwnd, dir)
            WinActivate(other)
    } else if (all := AppWindows()).Length
        WinActivate(all[1])
}

SwapDirection(dir) {
    if !(hwnd := ActiveWindow()) || !(other := Neighbour(hwnd, dir))
        return
    if WinGetMinMax(hwnd) = 1 || WinGetMinMax(other) = 1
        return
    if Tiler.leaves.Has(hwnd) || Tiler.leaves.Has(other) {
        ; A floating window has no tile to trade.
        if Tiler.leaves.Has(hwnd) && Tiler.leaves.Has(other)
            Tiler.Swap(hwnd, other)
        return
    }
    a := Frame(hwnd), b := Frame(other)
    SetFrame(hwnd, b.x, b.y, b.w, b.h)
    SetFrame(other, a.x, a.y, a.w, a.h)
}

CloseWindow() {
    if hwnd := ActiveWindow()
        WinClose(hwnd)
}

; Fills the workspace but keeps the gaps, like Hyprland, so this is not the
; maximize of Windows. A window in that state goes back to normal first.
ToggleMaximize() {
    static saved := Map()
    if !(hwnd := ActiveWindow())
        return
    if WinGetMinMax(hwnd) = 1 {
        WinRestore(hwnd)
        Tiler.Soon()
        return
    }
    if Tiler.leaves.Has(hwnd) {
        tree := Tiler.leaves[hwnd].tree
        tree.full := tree.full = hwnd ? 0 : hwnd
        Tiler.Layout()
        return
    }
    if !(WinGetStyle(hwnd) & 0x40000)   ; not resizable
        return
    MonitorGetWorkArea(MonitorOf(hwnd), &l, &t, &r, &b)
    g := Tiler.Gap, f := Frame(hwnd)
    filled := f.x = l + g && f.y = t + g && f.w = r - l - 2 * g && f.h = b - t - 2 * g
    if filled && saved.Has(hwnd) {
        old := saved.Delete(hwnd)
        SetFrame(hwnd, old.x, old.y, old.w, old.h)
    } else if !filled {
        saved[hwnd] := f
        SetFrame(hwnd, l + g, t + g, r - l - 2 * g, b - t - 2 * g)
    }
}

; Index of the monitor holding the middle of a window.
MonitorOf(hwnd) {
    f := Frame(hwnd)
    loop MonitorGetCount() {
        MonitorGet(A_Index, &l, &t, &r, &b)
        if f.cx >= l && f.cx < r && f.cy >= t && f.cy < b
            return A_Index
    }
    return MonitorGetPrimary()
}

; Browsers, Terminal and Explorer have a real fullscreen of their own that also
; hides their tabs. Everything else loses its frame and covers the monitor.
ToggleFullscreen() {
    static saved := Map()
    if !(hwnd := ActiveWindow())
        return
    if WinGetProcessName(hwnd) ~= "i)^(brave|chrome|msedge|firefox|WindowsTerminal|explorer)\.exe$" {
        Send("{F11}")
        return
    }
    if saved.Has(hwnd) {
        old := saved.Delete(hwnd)
        WinSetStyle("+" old.frame, hwnd)
        WinMove(old.x, old.y, old.w, old.h, hwnd)
        if old.maximized
            WinMaximize(hwnd)
        return
    }
    maximized := WinGetMinMax(hwnd) = 1
    if maximized
        WinRestore(hwnd)
    WinGetPos(&x, &y, &w, &h, hwnd)
    ; Caption and resize border, remembering only the ones it had.
    frameStyle := WinGetStyle(hwnd) & 0xC40000
    saved[hwnd] := {x: x, y: y, w: w, h: h, maximized: maximized, frame: frameStyle}
    MonitorGet(MonitorOf(hwnd), &l, &t, &r, &b)
    WinSetStyle("-" frameStyle, hwnd)
    WinMove(l, t, r - l, b - t, hwnd)
}

; A tiled window moves its split. A floating one has to stay on screen by
; itself: resting against the right or bottom edge, it changes size from its other
; side.
ResizeWindow(dw, dh) {
    if !(hwnd := ActiveWindow()) || WinGetMinMax(hwnd) = 1
        return
    if Tiler.leaves.Has(hwnd) {
        Tiler.Resize(hwnd, dw, dh)
        return
    }
    f := Frame(hwnd)
    MonitorGetWorkArea(MonitorOf(hwnd), &l, &t, &r, &b)
    w := Min(Max(f.w + dw, 200), r - l)
    h := Min(Max(f.h + dh, 150), b - t)
    x := f.x, y := f.y
    if dw && f.x + f.w >= r - 10 || x + w > r
        x := Max(l, r - w)
    if dh && f.y + f.h >= b - 10 || y + h > b
        y := Max(t, b - h)
    SetFrame(hwnd, x, y, w, h)
}

; The window under the pointer, focused, or 0 over the desktop or taskbar.
GrabWindow(&mx, &my) {
    MouseGetPos(&mx, &my, &hwnd)
    if !hwnd || WinGetClass(hwnd) ~= "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd)$"
        return 0
    WinActivate(hwnd)
    return hwnd
}

DragMove() {
    if !(hwnd := GrabWindow(&sx, &sy))
        return
    Tiler.held := hwnd
    if WinGetMinMax(hwnd) = 1 {
        ; A maximized window shrinks under the pointer, keeping it over the
        ; same relative spot.
        f := Frame(hwnd)
        WinRestore(hwnd)
        WinGetPos(, , &w, &h, hwnd)
        WinMove(sx - w * (sx - f.x) / f.w, sy - h * (sy - f.y) / f.h, , , hwnd)
    }
    WinGetPos(&x, &y, , , hwnd)
    while GetKeyState("LButton", "P") {
        MouseGetPos(&mx, &my)
        try WinMove(x + mx - sx, y + my - sy, , , hwnd)
        catch
            break
        Sleep(8)
    }
    Tiler.Dropped(hwnd)
}

; Resizes from the corner nearest the pointer, like Hyprland.
DragResize() {
    if !(hwnd := GrabWindow(&sx, &sy)) || WinGetMinMax(hwnd) = 1
        return
    WinGetPos(&x, &y, &w, &h, hwnd)
    Tiler.held := hwnd
    left := sx < x + w / 2, top := sy < y + h / 2
    while GetKeyState("RButton", "P") {
        MouseGetPos(&mx, &my)
        nw := Max(w + (left ? sx - mx : mx - sx), 200)
        nh := Max(h + (top ? sy - my : my - sy), 150)
        try WinMove(left ? x + w - nw : x, top ? y + h - nh : y, nw, nh, hwnd)
        catch
            break
        Sleep(8)
    }
    Tiler.Dropped(hwnd)
}
