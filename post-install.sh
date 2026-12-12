#!/usr/bin/env bash
#
# post-install.sh: the steps that come after install.sh and need a person at
# the keyboard, run once after the first reboot into Hyprland.
#
# install.sh runs unattended, so anything that asks a question lives here
# instead of stopping it halfway. Every step is safe to re-run and skips itself
# when it has already been done. What cannot be automated at all is listed in
# README.md under "After installation".

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# The ~/NAS automount is written by install.sh; only the password is missing.
if sudo test -e /etc/samba/credentials/pinas; then
	echo "==> NAS password already set (run nas-setup to change it)"
else
	echo "==> NAS"
	nas-setup || echo "!! nas-setup failed; run it again once pinas is reachable"
fi

# Needs 1Password signed in with "Integrate with 1Password CLI" on (README
# section 3), which is the one part of this that cannot be scripted.
if rclone listremotes 2>/dev/null | grep -qx 'gdrive:'; then
	echo "==> Google Drive remote already set (run rclone-gdrive-setup to log in again)"
else
	echo "==> Google Drive (rclone)"
	rclone-gdrive-setup || echo "!! rclone-gdrive-setup failed; sign in to 1Password, enable the CLI toggle and run it again"
fi

# tailscaled is enabled by install.sh; joining the tailnet is a browser login.
# --operator lets this user run tailscale up/down/set without sudo from now on.
# --ssh makes tailscaled answer SSH on the tailnet, which is how Termux on the
# phone reaches herdr here: sshd stays disabled and there is no key to manage.
if tailscale status >/dev/null 2>&1; then
	echo "==> Tailscale already logged in"
	sudo tailscale set --operator="$USER" --ssh || echo "!! tailscale set failed"
else
	echo "==> Tailscale"
	sudo systemctl start tailscaled
	sudo tailscale up --operator="$USER" --ssh || echo "!! tailscale up failed; run sudo tailscale up --operator=$USER --ssh again"
fi

# Keyboard shortcuts have no policy. Brave keeps them in the profile's
# Preferences, under brave.accelerators: command id to its keys. That pref is
# not one of the signed ones, so it can be patched, but only while Brave is
# closed (it rewrites the file as it runs) and only once Brave has run and
# written the full table (a partial one is not known to be safe). That is why
# this lives here and not in install.sh: a fresh install has never opened Brave.
# brave/shortcuts.json holds the commands changed from Brave's defaults, with
# their keys as they should be:
#   34014  New tab: Ctrl+T removed, so it reaches the page and Vimode maps it
#          (<c-t> in vimode/vimoderc); AppNew is the keyboard's media key.
# Only the shortcuts Chromium reserves (Ctrl+T, Ctrl+W, Ctrl+N, Ctrl+Tab...)
# need removing: the browser acts on those before the page sees them. Any
# other, Ctrl+L included, goes to the page first, and Vimode cancels the ones
# it maps.
# To find a command's id, change it in brave://settings/system/shortcuts and
# compare brave.accelerators with brave.default_accelerators.
# Re-running reapplies the same keys, so it is also how to apply an edit to
# shortcuts.json.
echo "==> Brave keyboard shortcuts"
brave_prefs="$HOME/.config/BraveSoftware/Brave-Browser/Default/Preferences"
if ! jq -e '.brave.accelerators' "$brave_prefs" >/dev/null 2>&1; then
	read -rp "    Open Brave, quit it, then press Enter: "
fi
while pgrep -x brave >/dev/null; do
	read -rp "    Brave is running. Quit it, then press Enter: "
done
if jq -e '.brave.accelerators' "$brave_prefs" >/dev/null 2>&1; then
	tmp=$(mktemp)
	jq --slurpfile s "$DOTFILES/brave/shortcuts.json" '.brave.accelerators += $s[0]' "$brave_prefs" >"$tmp" &&
		mv "$tmp" "$brave_prefs"
else
	echo "!! Brave has still not written its shortcut table; open and quit it, then run this again"
fi

echo "==> Done"
