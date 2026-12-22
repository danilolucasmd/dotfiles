; Fullscreen screenshot to the clipboard, and the color picker.

; Copies the focused monitor without writing a file. Done here because the
; Windows key for it, PrintScreen, opens the Snipping Tool on Windows 11.
MonitorToClipboard() {
    hwnd := ActiveWindow()
    MonitorGet(hwnd ? MonitorOf(hwnd) : MonitorGetPrimary(), &l, &t, &r, &b)
    screen := DllCall("GetDC", "ptr", 0, "ptr")
    memory := DllCall("CreateCompatibleDC", "ptr", screen, "ptr")
    bitmap := DllCall("CreateCompatibleBitmap", "ptr", screen, "int", r - l, "int", b - t, "ptr")
    old := DllCall("SelectObject", "ptr", memory, "ptr", bitmap, "ptr")
    DllCall("BitBlt", "ptr", memory, "int", 0, "int", 0, "int", r - l, "int", b - t, "ptr", screen, "int", l, "int", t, "uint", 0x00CC0020)
    DllCall("SelectObject", "ptr", memory, "ptr", old)
    DllCall("DeleteDC", "ptr", memory)
    DllCall("ReleaseDC", "ptr", 0, "ptr", screen)

    copied := false
    if DllCall("OpenClipboard", "ptr", A_ScriptHwnd) {
        DllCall("EmptyClipboard")
        ; CF_BITMAP. The clipboard owns the bitmap from here on.
        copied := DllCall("SetClipboardData", "uint", 2, "ptr", bitmap, "ptr") != 0
        DllCall("CloseClipboard")
    }
    if !copied
        DllCall("DeleteObject", "ptr", bitmap)
    Osd(copied ? "Screenshot copied" : "Screenshot failed: clipboard is busy")
}

; Shows the color under the pointer until a click copies it as lowercase hex.
; Escape or a right click cancels.
PickColor() {
    static active := false
    if active
        return
    active := true
    done := ""
    pick := (*) => done := "pick"
    cancel := (*) => done := "cancel"
    Hotkey("*LButton", pick, "On")
    Hotkey("*RButton", cancel, "On")
    Hotkey("*Esc", cancel, "On")
    try {
        while done = "" {
            MouseGetPos(&x, &y)
            hex := "#" StrLower(SubStr(PixelGetColor(x, y), 3))
            ToolTip(hex, x + 20, y + 20)
            Sleep(15)
        }
    } finally {
        Hotkey("*LButton", "Off")
        Hotkey("*RButton", "Off")
        Hotkey("*Esc", "Off")
        ToolTip()
        active := false
    }
    if done = "pick" {
        A_Clipboard := hex
        Osd(hex " copied")
    }
}
