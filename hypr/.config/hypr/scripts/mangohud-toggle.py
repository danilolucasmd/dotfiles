#!/usr/bin/env python3
# super+g: show or hide MangoHud on the focused window. With `reset`
# (super+shift+g), clear its average and 1% / 0.1% lows instead.
#
# MangoHud.conf gives every process its own control socket, @mangohud-<pid>,
# and `:hud;` on it flips no_display. The window's own pid is not always the
# process with the layer loaded (a game under gamescope, or a launcher that
# spawned the real exe), so the whole process tree under it is searched.
#
# Python rather than a shell script: the socket is abstract (leading NUL), which
# neither bash nor coreutils can connect to, and socat is not installed.
#
# Fortnite (and presumably anything else under Easy Anti-Cheat's Linux v2) loads
# the layer and opens the socket but never accepts on it: connections pile up in
# the listen queue and the HUD never hears them. MangoHud greets every client it
# accepts with `:MangoHudControlVersion=1;`, so no greeting means nobody is
# listening, and the toggle falls back to MangoHud's own toggle_hud hotkey,
# sent to the window by Hyprland's send_key_state. That hotkey is read through
# XQueryKeymap, so it only reaches XWayland windows, which every Proton game is.
# Measured on Fortnite: the socket queue stayed unread while Shift_R+F12
# toggled at once.
#
# Not wtype: its virtual keyboard brings a keymap of its own, so with Super
# still held from the bind, Hyprland matched the injected keycodes as super+1
# and super+Escape and switched workspace and locked the screen.
# send_key_state delivers straight to the window, past the bind table.

import json
import os
import socket
import subprocess
import sys
import time


def listening_pids():
    pids = set()
    with open("/proc/net/unix") as f:
        next(f)
        for line in f:
            parts = line.split()
            if len(parts) >= 8 and parts[7].startswith("@mangohud-"):
                suffix = parts[7][len("@mangohud-"):]
                if suffix.isdigit():
                    pids.add(int(suffix))
    return pids


def descendants(root):
    tree = {}
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        try:
            with open(f"/proc/{entry}/stat") as f:
                ppid = int(f.read().rsplit(")", 1)[1].split()[1])
        except (OSError, IndexError, ValueError):
            continue
        tree.setdefault(ppid, []).append(int(entry))
    out, stack = [], [root]
    while stack:
        pid = stack.pop()
        out.append(pid)
        stack.extend(tree.get(pid, []))
    return out


def send_hotkey(address, key):
    # Shift_R plus `key`, matching toggle_hud and reset_fps_metrics in
    # MangoHud.conf. Held for a moment because MangoHud polls the key state
    # once per frame, and a bare press-and-release can fall between two frames.
    def keys(*events):
        cmds = [
            f"dispatch hl.dsp.send_key_state({{ mods = '{mods}', key = '{key}', state = '{state}', window = 'address:{address}' }})"
            for mods, key, state in events
        ]
        subprocess.run(["hyprctl", "--batch", " ; ".join(cmds)], capture_output=True, check=False)

    keys(("", "Shift_R", "down"), ("SHIFT", key, "down"))
    time.sleep(0.15)
    keys(("SHIFT", key, "up"), ("", "Shift_R", "up"))


def toggle_over_socket(pid):
    # Only send once MangoHud has greeted us: a `:hud;` left unread in a queue
    # that is accepted later would toggle the HUD long after the keypress.
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(0.3)
            s.connect(f"\0mangohud-{pid}")
            if b"MangoHudControlVersion" not in s.recv(256):
                return False
            s.sendall(b":hud;")
            return True
    except OSError:
        return False


def notify(msg):
    subprocess.run(["notify-send", "-a", "MangoHud", msg], check=False)


def main():
    window = json.loads(
        subprocess.run(["hyprctl", "activewindow", "-j"], capture_output=True, text=True).stdout or "{}"
    )
    pid = window.get("pid")
    if not pid or pid <= 0:
        return

    targets = [p for p in descendants(pid) if p in listening_pids()]
    if not targets:
        notify("Not loaded in this window (OpenGL apps need `mangohud %command%`)")
        return

    # The control socket has no command for resetting the metrics, so reset
    # always goes through the hotkey, which only XWayland windows hear.
    if len(sys.argv) > 1 and sys.argv[1] == "reset":
        if window.get("xwayland"):
            send_hotkey(window["address"], "F9")
        else:
            notify("Resetting the lows only reaches XWayland windows")
        return

    answered = [toggle_over_socket(t) for t in targets]
    if any(answered):
        return
    if window.get("xwayland"):
        send_hotkey(window["address"], "F12")
    else:
        notify("Loaded, but not answering its control socket")


main()
