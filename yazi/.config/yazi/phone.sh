#!/bin/sh
# g p: go to the phone. Mounts it first if it is plugged in and not mounted,
# which used to take opening Nautilus: gvfs-mtp sees the phone as a volume but
# mounts it only when something asks. Falls back to the gvfs folder itself, so
# a share mounted some other way is still one key away.
#
# The phone has to be unlocked and set to "File transfer" for the mount to
# succeed; until then gio reports the volume but refuses it.
gvfs="$XDG_RUNTIME_DIR/gvfs"
uri=$(gio mount -li | sed -n 's/^ *activation_root=\(mtp:\/\/.*\)$/\1/p' | head -n 1)
[ -n "$uri" ] && gio mount "$uri" 2>/dev/null
phone=$(ls -d "$gvfs"/mtp:* 2>/dev/null | head -n 1)
ya emit cd "${phone:-$gvfs}"
