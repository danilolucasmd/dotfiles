; Volume keys and the microphone toggle.

ChangeVolume(step, ding) {
    SoundSetVolume((step > 0 ? "+" : "") step)
    Osd("Volume " Round(SoundGetVolume()) "%")
    if ding
        SoundPlay("*-1")
}

; Mutes every input, not just the default one: apps like Discord pick their own
; device, so muting only the default could leave the mic live there. The default
; input decides the direction, so they all end up in the same state.
ToggleMic() {
    enumerator := ComObject("{BCDE0395-E52F-467C-8E3D-C4579291692E}", "{A95664D2-9614-4F35-A746-DE8DB63617E6}")
    try ComCall(4, enumerator, "uint", 1, "uint", 0, "ptr*", default := ComValue(13, 0))
    catch {
        Osd("No microphone")
        return
    }
    ComCall(15, EndpointVolume(default), "int*", &muted := 0)
    target := !muted

    ComCall(3, enumerator, "uint", 1, "uint", 1, "ptr*", inputs := ComValue(13, 0))
    ComCall(3, inputs, "uint*", &count := 0)
    loop count {
        ComCall(4, inputs, "uint", A_Index - 1, "ptr*", device := ComValue(13, 0))
        ComCall(14, EndpointVolume(device), "int", target, "ptr", 0)
    }
    Osd(target ? "Microphone off" : "Microphone on")
    try SoundPlay(A_ScriptDir "\sounds\mic-" (target ? "off" : "on") ".mp3")
}

EndpointVolume(device) {
    iid := Buffer(16)
    DllCall("ole32\CLSIDFromString", "str", "{5CDF2C82-841E-4546-9722-0CF74078229A}", "ptr", iid)
    ComCall(3, device, "ptr", iid, "uint", 23, "ptr", 0, "ptr*", volume := ComValue(13, 0))
    return volume
}
