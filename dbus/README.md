# dbus

User-level D-Bus session service overrides.

Files in `~/.local/share/dbus-1/services/` shadow the ones in
`/usr/share/dbus-1/services/`, because `XDG_DATA_HOME` is searched first. That
makes this the supported way to change how a D-Bus-activated app is launched
(usually to inject an environment variable) without touching `/usr`.

> **Do not put comments in a `.service` file.** dbus' parser rejects the whole
> file and silently falls back to the `/usr/share` one, so the override just
> stops working with no error anywhere. That is why the explanations live in
> this README instead.

Stowed with `--no-folding` (see `install.sh`) so `services/` stays a real
directory — other applications install service files there too.

---

## org.freedesktop.FileManager1.service

Starts `yazi-filemanager1` (in the `scripts` package) as the session's
`org.freedesktop.FileManager1`: the interface apps call for "Show in folder",
Brave's downloads and OrcaSlicer's exports among them. It opens yazi in a new
ghostty window with the file highlighted. Nautilus used to own this name; with
it gone this is the only provider, so it is not shadowing anything.

D-Bus does not expand `$HOME` in `Exec`, and the script lives in `~/.local/bin`,
so the line goes through `/bin/sh -c` to find it.

To check it is the one answering:

```sh
busctl --user call org.freedesktop.FileManager1 /org/freedesktop/FileManager1 \
  org.freedesktop.FileManager1 ShowItems ass 1 "file://$HOME/Downloads" ""
```
