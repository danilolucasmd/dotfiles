#!/usr/bin/env python3
# super+g: show or hide MangoHud on the focused window.
#
# MangoHud.conf gives every process its own control socket, @mangohud-<pid>,
# and `:hud;` on it flips no_display. The window's own pid is not always the
# process with the layer loaded (a game under gamescope, or a launcher that
# spawned the real exe), so the whole process tree under it is searched.
#
# Python rather than a shell script: the socket is abstract (leading NUL), which
# neither bash nor coreutils can connect to, and socat is not installed.

import json
import os
import socket
import subprocess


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

    for target in targets:
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.connect(f"\0mangohud-{target}")
                s.sendall(b":hud;")
        except OSError:
            pass


main()
