#!/usr/bin/env bash
set -euo pipefail

SECONDS=0

############################################################
#                                                          #
#              ARCH LINUX FRESH INSTALL SETUP              #
#                                                          #
############################################################

############################################################
# PRE-FLIGHT CHECKS                                        #
############################################################

if [[ $EUID -eq 0 ]]; then
  echo "Do not run this script as root."
  exit 1
fi

command -v sudo >/dev/null || {
  echo "sudo is required."
  exit 1
}

############################################################
# ONE PASSWORD, ONCE                                       #
############################################################

# This script runs for twenty minutes and calls sudo a few hundred times --
# directly, and through makepkg and yay, which call it themselves. sudo's
# credential cache expires after 5 minutes of *not being used* and is keyed to
# the terminal, so an install left alone stops and asks for the password again
# at whatever moment a long AUR build happens to end.
#
# The first attempt at this was a background loop running `sudo -n true` every
# 50 seconds to keep the timestamp warm. It is not reliable, and the way it
# fails is silent: any single refresh that does not succeed -- a sudoers with
# `timestamp_timeout=0`, a ticket invalidated by something else, a tool that
# runs its own `sudo -k` -- ends the loop for good, and every sudo call after
# that asks again with nothing on screen to say why. That is the "it still asks
# from time to time" symptom.
#
# So the timestamp is not what is held open. For the length of the run, and
# only that, this user gets a NOPASSWD rule in /etc/sudoers.d, and the trap
# takes it away again. Nothing can expire, so nothing can prompt.
#
# The honest description of that: for those twenty minutes, anything running as
# this user can become root without a password. It is a real widening, accepted
# here for one specific reason -- this script is *already* the thing with root,
# on a machine that has just been installed and has nothing on it yet, and the
# password it would otherwise ask for goes into the same terminal running the
# same script. It is not accepted as a convenience, which is why it is removed
# on the way out instead of left behind.
SUDOERS_DROPIN="/etc/sudoers.d/99-dotfiles-install"

# The other thing that asks for a password here, and it is not sudo. Several of
# the tools this script runs do not execute a binary as root at all -- they ask
# a system daemon to do something over D-Bus, and D-Bus authorisation goes
# through polkit, which keeps its own rules and knows nothing about sudo's
# timestamp or the NOPASSWD rule above. On a TTY it announces itself:
#
#   ==== AUTHENTICATING FOR org.freedesktop.systemd1.manage-units ===
#   Authentication is required to ...
#
# in the middle of an install that has already been given the password once.
# The line after ==== is the action id, and it is the only reliable way to tell
# a polkit prompt from a sudo one.
#
# Same treatment and the same lifetime as the sudoers rule: for the length of
# the run this user's polkit actions are allowed without a prompt, and the trap
# takes the rule away with everything else. Two things make this the safer half
# of the pair -- a rule that returns nothing falls through to the next file, so
# this only ever adds permission and can never lock anything out, and a broken
# rules file is logged and skipped rather than making the system unusable the
# way a broken sudoers file does.
#
# 49- so it is read before polkit's own 50-default.rules. polkitd watches the
# directory, so there is nothing to reload.
POLKIT_DROPIN="/etc/polkit-1/rules.d/49-dotfiles-install.rules"

# Called after the pac batch that installs polkit, not here: /etc/polkit-1 is
# created by that package with an ownership polkitd cares about, and
# pre-creating it by hand only produces a directory it declines to read.
install_polkit_rule() {
  [[ -d /etc/polkit-1/rules.d ]] || return 0
  sudo tee "$POLKIT_DROPIN" >/dev/null <<POLKIT
// Managed by dotfiles/install.sh -- temporary, removed when the install ends.
// See the ONE PASSWORD, ONCE section of install.sh.
polkit.addRule(function (action, subject) {
  if (subject.user == "$USER") {
    return polkit.Result.YES;
  }
});
POLKIT
}

# INT/TERM/HUP as well as EXIT: bash runs the EXIT trap on a signal only when
# it has a handler for it, and a Ctrl-C that left passwordless sudo behind is
# exactly the failure this block exists to not have. Removing the rules is
# itself a sudo call, and it works because the rules are what authorise it.
#
# The timing line lives in here rather than in a trap of its own: bash keeps
# one handler per signal, so a second `trap ... EXIT` would silently replace
# this one.
cleanup() {
  sudo rm -f "$SUDOERS_DROPIN" "$POLKIT_DROPIN" 2>/dev/null || true
  echo
  echo "Install finished in $((SECONDS / 60))m $((SECONDS % 60))s"
}

# Armed *before* either rule is written, not after. A trap installed afterwards
# leaves a window -- short, but real -- in which a Ctrl-C between writing the
# file and arming the handler leaves passwordless sudo on the machine
# permanently. `rm -f` on a file that was never created is a no-op, so arming
# early costs nothing.
trap cleanup EXIT INT TERM HUP

echo "==> This install needs sudo. It will ask once, now, and not again."
sudo -v

# The one case the trap cannot cover: a run killed with SIGKILL, or a power cut,
# or a reboot in the middle. Both rules survive that, and passwordless sudo left
# on a machine indefinitely is the failure that actually matters here -- so a
# re-run clears them before it writes its own, and says so, because a stale rule
# means the machine has been sitting with no sudo password since whenever that
# run died.
for stale in "$SUDOERS_DROPIN" "$POLKIT_DROPIN"; do
  if sudo test -e "$stale"; then
    echo "!! $stale was left behind by an install that did not finish cleanly."
    echo "   Removing it now. Until this run ends it is back in place."
  fi
done
sudo rm -f "$SUDOERS_DROPIN" "$POLKIT_DROPIN"

# Validated before it is installed, never after: a syntactically invalid file
# in /etc/sudoers.d makes sudo refuse to run *at all*, which on a fresh machine
# with no root password is a genuinely bad afternoon. visudo checks the
# candidate in a temporary file, and only one that passes is put in place.
sudoers_candidate="$(mktemp)"
printf '%s ALL=(ALL:ALL) NOPASSWD: ALL\n' "$USER" >"$sudoers_candidate"
if sudo visudo -cqf "$sudoers_candidate"; then
  sudo install -m 440 -o root -g root "$sudoers_candidate" "$SUDOERS_DROPIN"
else
  echo "!! could not write a valid sudoers rule; sudo will ask for the password as usual"
fi
rm -f "$sudoers_candidate"

# On a btrfs root this script REPLACES THE BOOTLOADER: archinstall leaves you on
# systemd-boot, and the snapshot section installs Limine over it so that btrfs
# snapshots become boot entries (see README.md section 9). The systemd-boot EFI
# binary and its NVRAM entry are left in place as a fallback, but this is the
# one step here that can cost you a reboot, so it is worth knowing up front.
echo "==> Note: on btrfs, this migrates the bootloader to Limine. See README.md section 9."

# Everything below assumes the repo is checked out here: hyprland.lua, the
# stow invocations and the sddm theme permissions all refer to it by path.
DOTFILES="$HOME/dotfiles"
[[ -d "$DOTFILES" ]] || {
  echo "Expected the repo at $DOTFILES, but it is not there."
  exit 1
}

# Steps that must never take the whole install down on their own -- a dead AUR
# package, a network blip mid-clone, a repo that has not caught up yet.
#
# This used to stop and ask "skip it and continue? [Y/n]" on every casualty.
# It no longer asks anything, because the answer was always yes and the
# question was always asked while nobody was looking at the screen: an install
# that pauses on question 3 of 40 and then sits there is worse than one that
# runs to the end and hands you a list. Everything skipped is printed in the
# summary at the end, which is the one place it is actually read.
#
# What replaced the question is the guard at the point of use. A step whose
# failure would break *later* steps is not something try() can know about, so
# each dependant checks for what it needs first -- `pacman -Q <pkg>`,
# `command -v <tool>` -- and skips itself with one line rather than failing
# again once per dependant. yay, herdr, kanata, docker-desktop,
# limine-snapper-sync and the Claude Code CLI are all gated that way. The steps
# that genuinely cannot be survived (the initial -Syu, stow, Hyprland missing
# at the end) are still fatal and deliberately not routed through here.
FAILED=()
try() {
  local what="$1"
  shift
  "$@" && return 0
  echo "!! skipped: $what"
  FAILED+=("$what")
}

# Same thing for a step that never ran because what it needed is not there.
# It belongs in the same summary: "skipped because yay is missing" is the line
# that explains the other fifteen.
skip() {
  echo "!! skipped: $1"
  FAILED+=("$1")
}

# Every pacman install goes through here. The batch runs as one transaction,
# because forty invocations is forty database reads and forty sudo timestamps.
# But a batch is all-or-nothing -- one unresolvable name or one conflict and
# pacman installs none of the forty -- so a failed batch is retried package by
# package. That turns "the whole list failed, skip it?" into one question about
# the one package that is actually broken, with the other thirty-nine landing.
pac() {
  sudo pacman -S --needed --noconfirm "$@" && return 0
  echo "!! that pacman batch failed; retrying one package at a time"
  local pkg
  for pkg in "$@"; do
    try "pacman: $pkg" sudo pacman -S --needed --noconfirm "$pkg"
  done
}

# stow refuses to replace a real file, and several of these apps write their
# own config the first time they run -- Claude Code's settings.json, for one.
# Ask stow what it would collide with and move those aside so the
# repo's copy wins, keeping the original next to it as .pre-stow.
resolve_stow_conflicts() {
  local target
  while read -r target; do
    [[ -n "$target" && -f "$HOME/$target" && ! -L "$HOME/$target" ]] || continue
    mv "$HOME/$target" "$HOME/$target.pre-stow"
    echo "==> Moved existing ~/$target aside as ~/$target.pre-stow"
  done < <(stow -n -v 2 "$@" 2>&1 |
    sed -n 's/^  \* cannot stow .* over existing target \(.*\) since.*/\1/p')
}

############################################################
# DIRECTORY STRUCTURE                                      #
############################################################

# Screenshots is where screenshot.sh writes, Videos is where
# screen-record.sh does and Music/Recordings is where audio-record.sh does; Code is where the repos live and what the GTK dialog
# sidebar points at.
echo "==> Creating directories"
mkdir -p \
  "$HOME/Downloads" \
  "$HOME/Pictures/Screenshots" \
  "$HOME/Videos" \
  "$HOME/Music/Recordings" \
  "$HOME/Code"

############################################################
# DEBLOAT DEFAULT PACKAGES                                 #
############################################################

# mako and dunst are not merely unused: both ship a D-Bus service file claiming
# org.freedesktop.Notifications, so the first notification fired during login --
# before quickshell has finished starting and taken the name itself -- activates
# whichever of them is installed, and it holds the name for the rest of the
# session. The symptom is notifications that render in the daemon's own style
# (icons, its own palette, its own corner) instead of the bar's, seemingly at
# random, because it depends on what fired first at boot. Uninstalling is the
# only fix that sticks; masking the units leaves the .service files behind for
# dbus-daemon to activate directly.
echo "==> Removing unwanted packages"
sudo pacman -Rns --noconfirm \
  kitty \
  dolphin \
  wofi \
  mako \
  dunst ||
  true

############################################################
# MULTILIB REPOSITORY                                      #
############################################################

# archinstall leaves [multilib] commented out, and steam lives nowhere else --
# this is why `pacman -S steam` came back "target not found" and steam got
# pulled from the list rather than fixed. It has to happen before the first
# -Syu so the database is there when the package list below is resolved.
# The anchored pattern will not touch [multilib-testing] just above it.
if ! grep -q '^\[multilib\]' /etc/pacman.conf; then
  echo "==> Enabling the multilib repository"
  sudo sed -i '/^#\[multilib\]$/,/^#Include/ s/^#//' /etc/pacman.conf
fi

############################################################
# CORE SYSTEM TOOLS                                        #
############################################################

# Only the nerd font actually referenced by the configs (ghostty, quickshell
# and hyprlock all ask for "JetBrainsMono Nerd Font") plus the symbol-only
# faces the bar glyphs come from. The `nerd-fonts` group is 69 packages and
# several GB for fonts nothing here names.
#
# noto-fonts is what the generic families resolve to: sans-serif, serif and
# monospace on any web page, and the system-ui and monospace stacks DevTools
# draws its interface with. With no general-purpose font installed, fontconfig
# fell back to the URW PostScript clones (Nimbus Sans, Nimbus Mono PS) in
# gsfonts, which evince and graphviz pull in, and DevTools looked wrong.
echo "==> Installing core tools"

# The one pacman step that is deliberately fatal and not routed through pac():
# a full -Syu that cannot complete means the mirrors, the keyring or the disk
# are wrong, and every package step below would fail the same way. Better to
# stop here than to ask forty times.
sudo pacman -Syu --noconfirm

pac \
  base-devel \
  git \
  openssh \
  sudo \
  curl \
  python \
  fcitx5 \
  fastfetch \
  usbutils \
  ttf-jetbrains-mono-nerd \
  ttf-nerd-fonts-symbols \
  ttf-nerd-fonts-symbols-mono \
  noto-fonts \
  stow

# CPU microcode, picked by vendor rather than listed, because the desktop has
# been both: an i5-9600K first, a Ryzen 7 5800X3D after a board swap. Before
# this step the package only existed if the Arch installer happened to add it,
# and after that swap the machine kept intel-ucode and had no AMD microcode at
# all until it was installed by hand. The `microcode` hook in mkinitcpio embeds
# whichever one is present into the early CPIO, so it lands on the next image
# rebuild with nothing else to wire up. A VM or an unknown vendor gets neither.
case "$(awk -F': ' '/^vendor_id/ { print $2; exit }' /proc/cpuinfo)" in
  AuthenticAMD) pac amd-ucode ;;
  GenuineIntel) pac intel-ucode ;;
esac

############################################################
# IPv6 (off)                                             #
############################################################

# IPv6 is switched off on this machine, on purpose, for the whole system.
#
# The reason is the AUR: aur.archlinux.org publishes both A and AAAA records,
# glibc prefers the IPv6 one, and the IPv6 path from here does not work -- every
# `git clone` and every yay build dies with "Recv failure: Connection reset by
# peer", which takes the whole AUR half of the install with it. Other things go
# the same way for the same reason; the AUR is only where it is loudest.
#
# Two earlier attempts, both kept here because they are each half a fix and
# each looks like a whole one:
#  * `sysctl -w net.ipv6.conf.all.disable_ipv6=1` in front of each AUR step.
#    `-w` does not persist, so this was undone by the next boot -- and it was
#    being re-applied per step rather than once, which hid that.
#  * /etc/gai.conf precedence alone, leaving IPv6 up. That fixes what asks the
#    resolver which family to prefer, and does nothing for what opens an IPv6
#    socket without asking.
#
# So it goes off at three levels, because each one turns it back on by itself:
#  1. sysctl, persistently in /etc/sysctl.d, and applied to the interfaces that
#     already exist -- writing `all.disable_ipv6` does not retract an address an
#     interface is already holding, which is what the loop below is for.
#  2. NetworkManager (further down, once it is installed), which is what
#     actually configures the interfaces after the reboot and would hand out a
#     fresh IPv6 address on the next connection whatever sysctl says.
#  3. /etc/gai.conf, so anything that consults the resolver before or outside
#     those two still prefers IPv4 rather than a route that is not there.
#
# Loopback is the deliberate exception. `all.disable_ipv6` covers `lo` too, and
# taking ::1 away breaks any local daemon that binds it -- which has nothing to
# do with the problem being solved here. The last line re-enables it, and the
# order matters: sysctl applies a file top to bottom, so the specific `lo` key
# has to come after the `all` key it is overriding.
echo "==> Disabling IPv6"
sudo tee /etc/sysctl.d/40-disable-ipv6.conf >/dev/null <<'SYSCTL'
# Managed by dotfiles/install.sh -- see the IPv6 section of install.sh
net.ipv6.conf.all.disable_ipv6 = 1
net.ipv6.conf.default.disable_ipv6 = 1
# Loopback stays on: ::1 is not the problem and local daemons bind it.
net.ipv6.conf.lo.disable_ipv6 = 0
SYSCTL

# Interfaces that already exist and already hold an address. Done before
# `sysctl --system` so that the file's `lo` line has the last word.
for _disable in /proc/sys/net/ipv6/conf/*/disable_ipv6; do
  # -e as well as the lo test: with no glob match the pattern comes through
  # literally, which is what a machine that already boots with ipv6.disable=1
  # looks like.
  [[ -e "$_disable" && "$_disable" != */lo/* ]] || continue
  echo 1 | sudo tee "$_disable" >/dev/null 2>&1 || true
done
# -q because --system otherwise echoes every key in every file under
# /etc/sysctl.d, which is a screenful that says nothing.
try "apply sysctl" sudo sysctl -q --system

sudo tee /etc/gai.conf >/dev/null <<'GAI'
# Managed by dotfiles/install.sh
#
# Prefer IPv4 over IPv6. See the IPv6 section of install.sh for why; the short
# version is that the AUR is unreachable over IPv6 from here, and this is the
# resolver half of switching it off.
#
# Everything else is glibc's default and is left implicit on purpose: this file
# replaces /etc/gai.conf wholesale, and listing the defaults would only create
# something to drift.
precedence ::ffff:0:0/96  100
GAI

############################################################
# AUR HELPER (yay)                                         #
############################################################

# Wrapped in try() rather than left to `set -e`: a clone that times out here
# used to abort the whole install on its first minute. Everything that needs
# yay checks for it instead (the AUR section below).
#
# Build and install split in two for the same reason as the Limine builds
# further down: makepkg's --noconfirm only covers dependency resolution, and the
# `pacman -U` that `-i` runs afterwards is where the [Y/n] and the password
# prompt come from. See the comment on build_with_vendored_gradle.
install_yay() {
  local tmpdir status
  local built=()
  tmpdir="$(mktemp -d)"
  (
    cd "$tmpdir" || exit 1
    git clone https://aur.archlinux.org/yay-bin.git . &&
      makepkg -s --noconfirm --needed
  )
  status=$?
  if ((status == 0)); then
    mapfile -t built < <(cd "$tmpdir" && makepkg --packagelist)
    if ((${#built[@]})); then
      sudo pacman -U --noconfirm --needed "${built[@]}"
      status=$?
    else
      status=1
    fi
  fi
  rm -rf "$tmpdir"
  return $status
}

# yay asks two questions of its own that --noconfirm does not cover: whether to
# show the PKGBUILD diff, and whether to clean an existing build directory.
# Unanswered they block forever on a machine nobody is watching.
YAY_FLAGS=(--needed --noconfirm --answerdiff=None --answerclean=None --removemake)

if ! command -v yay >/dev/null 2>&1; then
  echo "==> Installing yay (yay-bin)"
  pac base-devel git
  try "yay" install_yay
fi

# yay keeps every AUR build directory under ~/.cache/yay forever by default,
# sources and built packages both; it had reached 27G when this was added.
# cleanAfter removes each one once its install succeeds. --save writes it to
# ~/.config/yay/config.json, which is tool-managed and so not stowed here.
if command -v yay >/dev/null 2>&1; then
  try "yay cleanAfter" yay --save --cleanafter
fi

############################################################
# AUR SIGNING KEYS                                         #
############################################################

# The 1password and 1password-cli PKGBUILDs pin the same validpgpkeys, so makepkg refuses to build until
# the key is in the user keyring. --noconfirm cannot answer the import prompt,
# so an unimported key fails the build and, without this, took the rest of the
# install down with it.
echo "==> Importing AUR signing keys"
try "1Password signing key" gpg --keyserver keyserver.ubuntu.com \
  --recv-keys 3FEF9748469ADBE15DA7CA80AC2D62742012EA22

############################################################
# HYPRLAND + WAYLAND STACK + QUICKSHELL                    #
############################################################

# libnotify and sound-theme-freedesktop are both here for the reminders:
# quickshell is the notification daemon, but a reminder coming due has to arrive
# as a real notification for it to land in the history with everything else, and
# notify-send is what sends it (scripts/reminder-notify.sh). The sound theme is
# where the reminder chime (complete.oga) comes from -- the one sound in this
# config that is not in ~/dotfiles/sounds, because there is no sense checking in
# a copy of a file a packaged theme already has.
echo "==> Installing Hyprland and Wayland stack"

pac \
  hyprland \
  wayland \
  xorg-xwayland \
  xdg-desktop-portal \
  xdg-desktop-portal-hyprland \
  xdg-desktop-portal-gtk \
  xdg-utils \
  qt5-wayland \
  qt6-wayland \
  pipewire \
  pipewire-pulse \
  pipewire-alsa \
  pipewire-jack \
  wireplumber \
  libpulse \
  playerctl \
  brightnessctl \
  upower \
  power-profiles-daemon \
  grim \
  slurp \
  polkit \
  polkit-kde-agent \
  quickshell \
  breeze-icons \
  libnotify \
  sound-theme-freedesktop

# The polkit half of "ask once and never again" -- see the ONE PASSWORD, ONCE
# section for why it exists and why it can only be written here, once the batch
# above has created /etc/polkit-1/rules.d. Everything from this point on that
# talks to a system daemon over D-Bus (snapper, systemd) is covered.
echo "==> Allowing this user's polkit actions for the length of the install"
install_polkit_rule

# power-profiles-daemon is D-Bus activated, but the quickshell battery panel
# asks systemd whether it is active before offering the profile buttons -- an
# activatable-but-never-started daemon would leave them showing a profile
# nothing had chosen. Enabling it settles that.
sudo systemctl enable power-profiles-daemon.service

# The charge threshold -- the percentage the firmware stops charging at, which
# the battery panel's slider sets -- is a root-owned sysfs attribute, so without
# this every move of that slider is a polkit password prompt. The rule hands
# write access to `wheel` on every pack that has the attribute, at every plug
# and unplug, so the panel can set it directly. Reading it never needed the
# rule; only writing does.
echo "==> Letting wheel set the battery charge threshold"
sudo tee /etc/udev/rules.d/99-charge-threshold.rules >/dev/null <<'THRESHOLD'
# Managed by dotfiles/install.sh -- see quickshell/.config/quickshell/scripts/charge-limit.sh
ACTION=="add|change", SUBSYSTEM=="power_supply", KERNEL=="BAT*", RUN+="/bin/sh -c 'chgrp wheel /sys%p/charge_control_end_threshold /sys%p/charge_control_start_threshold 2>/dev/null; chmod g+w /sys%p/charge_control_end_threshold /sys%p/charge_control_start_threshold 2>/dev/null'"
THRESHOLD
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=power_supply

# Hand the lid to Hyprland. Closing it can mean lock, blank, suspend, or
# nothing at all depending on the external monitor and the power adapter --
# a decision only the compositor has the facts for, and logind would beat it
# to the suspend. See hypr/.config/hypr/scripts/lid.sh.
echo "==> Handing lid-switch handling to Hyprland"
sudo mkdir -p /etc/systemd/logind.conf.d
sudo tee /etc/systemd/logind.conf.d/10-lid.conf >/dev/null <<'LID'
# Managed by dotfiles/install.sh -- see ~/.config/hypr/scripts/lid.sh
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
LID

# hypridle suspends after 20 minutes idle on every machine, and on the desktop
# that idle is usually the KVM having switched to the other computer. Two
# things kept that from coming back, and both are fixed here rather than by
# never sleeping.
#
# The GPU. nvidia-utils ships nvidia-suspend/resume/hibernate but leaves them
# disabled. Without them the driver relies on its in-kernel save/restore, which
# NVIDIA documents as not covering UVM (nvidia_uvm is loaded here for Sunshine's
# NVENC and Docker's CUDA), and resumes from that path sometimes never came
# back. The units walk the driver through /proc/driver/nvidia/suspend instead.
# Guarded on the unit file so non-NVIDIA machines skip it silently.
if [[ -e /usr/lib/systemd/system/nvidia-suspend.service ]]; then
  echo "==> Enabling NVIDIA suspend/resume units"
  try "nvidia sleep units" sudo systemctl enable \
    nvidia-suspend.service nvidia-resume.service nvidia-hibernate.service
fi

# Waking up. The kernel leaves USB wakeup off on hubs and on any keyboard that
# is not a boot-protocol one (the Lily58 is not), so a sleeping desktop ignored
# both a keypress and the KVM switching back. The KVM drops the whole hub off
# the root port and plugs it back in, so what has to be armed is the root
# hub's wake-on-connect, which xhci only sets when the root hub itself may wake.
# Every hub then, root hubs included, plus every device with a HID interface;
# the interface rule writes to its parent because power/wakeup lives on the
# device, not the interface.
echo "==> Arming USB wakeup on hubs and input devices"
sudo tee /etc/udev/rules.d/90-usb-wakeup.rules >/dev/null <<'WAKEUP'
# Managed by dotfiles/install.sh -- see the "Idle suspend" section of README.md
ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{bDeviceClass}=="09", TEST=="power/wakeup", ATTR{power/wakeup}="enabled"
ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_interface", ATTR{bInterfaceClass}=="03", RUN+="/bin/sh -c 'echo enabled > /sys%p/../power/wakeup'"
WAKEUP

# Not waking straight back up. On the B550M AORUS ELITE, `systemctl suspend`
# entered S3 and came out of it in the same second: the AMD GPP root ports
# (1022:1483, Matisse/Vermeer; GPP0 holds the NVMe, GPP8 the GPU) raise a
# wake as the board goes down, a known Gigabyte firmware bug. Disabling GPP0
# alone was what the test needed, but both are disarmed because no NVMe or GPU
# is ever a legitimate reason to wake. USB wake is on its own controllers
# (XHC0, PTXH) and stays armed above. Matching on the bridge ID rather than a
# board name makes it a no-op on any machine without these ports.
echo "==> Disarming wakeup on AMD GPP root ports"
sudo tee /etc/udev/rules.d/90-pci-gpp-wakeup.rules >/dev/null <<'GPP'
# Managed by dotfiles/install.sh -- see the "Idle suspend" section of README.md
ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1022", ATTR{device}=="0x1483", TEST=="power/wakeup", ATTR{power/wakeup}="disabled"
GPP
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=usb --action=add
sudo udevadm trigger --subsystem-match=pci --attr-match=vendor=0x1022 --attr-match=device=0x1483 --action=add

############################################################
# DISPLAY MANAGER (SDDM)                                   #
############################################################

# The sddm theme is stowed out of this repo rather than copied, so the sddm
# user has to be able to traverse every directory down to it -- including
# $HOME, which archinstall creates as 700.
echo "==> Installing and enabling SDDM"

pac sddm

sudo chmod o+x /home "$HOME"
theme_path="$DOTFILES"
for segment in sddm usr share sddm themes minimal-input; do
  theme_path="$theme_path/$segment"
  sudo chmod o+x "$theme_path"
done

# The theme draws the current wallpaper, through the same
# ~/.local/state/hypr/wallpaper link hyprlock reads. Whatever tool creates
# ~/.local/state first tends to make it 700; o+x lets the sddm user walk through
# to that one name without being able to list anything. The rest of the path,
# ~/.local/state/hypr and the wallpapers in this repo, is already 755.
mkdir -p "$HOME/.local/state/hypr"
chmod o+x "$HOME/.local/state"

sudo systemctl enable sddm

############################################################
# CORE / DEV / CLI PACKAGES                                #
############################################################

# bluez/bluez-utils back the quickshell Bluetooth module and panel, bluetui, and
# the `bluetoothctl pair` the panel falls back to for a device that wants a
# passkey confirmed; nothing else here depends on them. pacman-contrib is what provides
# `checkupdates`, which the bar's updates module shells out to. wtype is the
# virtual-keyboard client behind copy-and-paste.sh, which is how picking an
# entry in the clipboard history, or an emoji in the quickshell picker, pastes
# it rather than only refilling the clipboard.
#
# cliphist and libqalculate are the two halves of the launcher that are not
# quickshell's own: cliphist is the clipboard store the `wl-paste --watch` pair
# in hyprland.lua feeds, and libqalculate brings `qalc`, which answers the `=`
# prefix. Both replaced an elephant provider, and both are in the official
# repos where those were three AUR builds.
echo "==> Installing pacman packages"

#
# ghostty, btop, bluetui and wiremix are here rather than in the AUR list
# because they are all in [extra] now. Each one was a source build every time
# this script ran on a new machine -- ghostty in Zig, bluetui and wiremix in
# Rust -- and is a download from a mirror instead. ghostty's AUR package no
# longer exists at all; it was dropped when the repo package landed.
#
# mpv is the video player: yazi's `play` opener calls it directly and the
# default-applications step below makes it the handler for video/*, which is
# what every xdg-open goes through. mpv-mpris is a system-wide mpv
# script that publishes playback over MPRIS, which is how an mpv window shows
# up in the bar's media module and panel alongside a browser or Spotify.
#
# rclone backs game saves up to Google Drive. Its login is per machine and stays
# out of this repo: post-install.sh runs `rclone-gdrive-setup` once 1Password
# is signed in, which reads our own OAuth client from it (README section 3).
#
# Brave (AUR, below) is the default browser and runs the web apps.
pac \
  stow \
  neovim \
  lazygit \
  github-cli \
  ghostty \
  btop \
  bluetui \
  wiremix \
  fzf \
  ripgrep \
  fd \
  wl-clipboard \
  cliphist \
  libqalculate \
  wtype \
  wf-recorder \
  unzip \
  yazi \
  ffmpeg \
  7zip \
  jq \
  poppler \
  zoxide \
  uv \
  imagemagick \
  tesseract \
  tesseract-data-eng \
  tesseract-data-por \
  pacman-contrib \
  bluez \
  bluez-utils \
  hyprpaper \
  hyprlock \
  hypridle \
  hyprpicker \
  hyprsunset \
  gvfs-mtp \
  udiskie \
  adw-gtk-theme \
  qt5ct \
  qt6ct \
  kdeconnect \
  transmission-gtk \
  mpv \
  mpv-mpris \
  zathura \
  zathura-pdf-mupdf \
  rclone \
  cifs-utils \
  steam \
  mangohud \
  lib32-mangohud

# The package cache otherwise keeps every version pacman ever downloaded; it had
# reached 23G when this was added. paccache.timer (pacman-contrib) runs weekly
# and keeps the last three versions of each package, which is still enough to
# downgrade out of a bad update.
sudo systemctl enable paccache.timer

############################################################
# BTRFS SNAPSHOTS                                          #
############################################################

# The recovery story for this system, and the reason it can survive a bad
# upgrade without an ISO. snapper takes the snapshots, snap-pac fires a pair
# around every pacman transaction (so `pkg` and `yay` are covered too -- they
# both end up in libalpm), and Limine puts the root snapshots in the boot menu
# with the kernel each one was taken with.
#
# That last clause is why this is Limine and not GRUB. archinstall mounts the
# ESP at /boot, so vmlinuz and the initramfs live outside every btrfs snapshot;
# rolling back with grub-btrfs would boot today's kernel against an old
# /usr/lib/modules. limine-snapper-sync copies each snapshot's boot files onto
# the ESP and pairs them back up. It is also what omarchy does.
#
# Everything machine-specific here is derived at run time -- filesystem UUID,
# root subvolume, the installing user. snapshots/ holds only what is portable.
if [[ "$(findmnt -no FSTYPE /)" == "btrfs" ]]; then
  echo "==> Installing btrfs snapshot tooling"

  pac \
    btrfs-progs \
    snapper \
    snap-pac \
    btrfs-assistant \
    inotify-tools \
    limine

  # create-config fails if the config already exists, which is the re-run case.
  [[ -f /etc/snapper/configs/root ]] ||
    try "snapper root config" sudo snapper -c root create-config /
  [[ -f /etc/snapper/configs/home ]] ||
    try "snapper home config" sudo snapper -c home create-config /home

  # The curated configs are copied over whatever create-config produced, every
  # run, so a re-run re-asserts them. They cannot be stow symlinks: snapper
  # rewrites its own config file whenever anything calls set-config, and that
  # would have it writing into this repo. Same shape as gtk/dconf.ini.
  #
  # snapperd is stopped first, and ALLOW_USERS is substituted into the file
  # rather than applied afterwards with `snapper set-config`. Both for the same
  # reason: snapperd caches each config in memory and set-config writes the
  # whole file back from that cache, so copying the file and then calling
  # set-config silently reverts everything except the key just set. It is
  # dbus-activated, so stopping it costs nothing -- the next snapper call brings
  # it back, reading the file fresh.
  try "stop snapperd" sudo systemctl stop snapperd.service
  for cfg in root home; do
    if [[ -f "/etc/snapper/configs/$cfg" ]]; then
      sed "s|@@ALLOW_USERS@@|$USER|" "$DOTFILES/snapshots/snapper-$cfg" |
        sudo install -m 640 -o root -g root /dev/stdin "/etc/snapper/configs/$cfg"
    fi
  done

  sudo install -m 644 -o root -g root "$DOTFILES/snapshots/snap-pac.ini" /etc/snap-pac.ini

  # Quota accounting is expensive on a large filesystem and nothing here reads
  # it: snapper's space-aware cleanups use SPACE_LIMIT/FREE_LIMIT, which work
  # off plain statfs. Fails harmlessly when quota was never enabled.
  try "btrfs quota" sudo btrfs quota disable /

  sudo systemctl enable snapper-timeline.timer snapper-cleanup.timer

  # Downloads, games, caches, AI models and container/VM images each become a
  # subvolume of their own, which no snapshot descends into. Without it a
  # deleted 200G download stays on disk for as long as the snapshots that saw
  # it, up to four weeks. The list and the reasoning are in the script.
  try "exclude bulk data from snapshots" "$DOTFILES/snapshots/exclude.sh"

  # -- Limine ------------------------------------------------------------

  # Where the ESP actually is. /boot on the archinstall systemd-boot layout this
  # repo documents, /boot/efi on the GRUB layout older versions of
  # archinstall.md told you to pick.
  esp_path="$(bootctl --print-esp-path 2>/dev/null || echo /boot)"

  # A machine that genuinely boots GRUB is left alone. Installing Limine there
  # would put it first in NVRAM and quietly replace a working bootloader on a
  # machine nobody is watching -- and that layout usually mounts the ESP at
  # /boot/efi with /boot inside the root subvolume, which is not what any of
  # this was built or tested against. Removing GRUB is a decision to make
  # deliberately, not a side effect of re-running the installer.
  #
  # Note this repo's own history: archinstall.md used to specify GRUB, so a
  # machine set up from these dotfiles before the Limine switch will land here.
  # Snapshots still work on it -- snapper, snap-pac and `snapshot` are all
  # configured above. It is only the boot menu that waits.
  grub_is_live=no
  [[ -f /boot/grub/grub.cfg || -f "$esp_path/grub/grub.cfg" ]] && grub_is_live=yes
  pacman -Qq grub >/dev/null 2>&1 && pacman -Qeq grub >/dev/null 2>&1 && grub_is_live=yes

  if [[ "$grub_is_live" == "yes" && "${DOTFILES_FORCE_LIMINE:-}" != "1" ]]; then
    echo "==> GRUB is this machine's bootloader; leaving it alone"
    echo "    Snapshots are configured and working, but they will not appear in"
    echo "    the boot menu. To switch this machine to Limine deliberately:"
    echo "      sudo pacman -Rns grub grub-btrfs && DOTFILES_FORCE_LIMINE=1 ./install.sh"
  else

    # Both AUR, and both slow: they compile a native image with gradle against a
    # GraalVM their PKGBUILD downloads, so expect a long first run. A failure
    # here costs the boot menu, not the snapshots -- those keep working.
    #
    # They cannot be installed with a plain `yay -S`, because Arch's gradle
    # package is incomplete for this build. Gradle 9 moved its public API into
    # lib/api/ inside the distribution, and `gradle 9.7.0-1` ships no lib/api
    # directory at all, so configuring either project dies with:
    #
    #   Cannot find module 'gradle-public-api-legacy' in distribution directory
    #   '/usr/share/java/gradle'.
    #
    # The official distribution does ship it. So: vendor the official Gradle,
    # and rewrite the hardcoded /usr/bin/gradle in each PKGBUILD to point at it.
    # Nothing pacman owns is touched.
    gradle_version=9.7.0
    gradle_sha256=84fbba45c7f4c64abc77460e1c00f541e9f960e3c7ed2538f1ede19eacd873ae
    gradle_home="$HOME/.local/share/gradle-${gradle_version}"

    if [[ ! -x "$gradle_home/bin/gradle" ]]; then
      echo "==> Vendoring Gradle ${gradle_version} (Arch's package cannot build these)"
      gradle_zip="$(mktemp -d)/gradle.zip"
      if curl -fsSL -o "$gradle_zip" \
        "https://services.gradle.org/distributions/gradle-${gradle_version}-bin.zip" &&
        echo "${gradle_sha256}  ${gradle_zip}" | sha256sum -c --quiet -; then
        mkdir -p "$HOME/.local/share"
        unzip -q -o "$gradle_zip" -d "$HOME/.local/share"
      else
        echo "!! could not fetch or verify Gradle ${gradle_version}"
      fi
      rm -rf "$(dirname "$gradle_zip")"
    fi

    # Build one AUR package from a PKGBUILD patched to use the vendored Gradle.
    #
    # Two details that are not obvious and that cost an afternoon each:
    #  * GRADLE_HOME must be set explicitly. /etc/profile.d/gradle.sh exports it
    #    as /usr/share/java/gradle, and the official launcher honours it -- so
    #    without this the vendored Gradle politely uses the broken tree anyway.
    #  * --no-daemon, because a daemon already started from Arch's distribution
    #    is reused across builds and fails exactly the same way.
    build_with_vendored_gradle() {
      local pkg="$1"
      local builddir="$HOME/.cache/dotfiles/aur/$pkg"

      pacman -Q "$pkg" >/dev/null 2>&1 && return 0
      [[ -x "$gradle_home/bin/gradle" ]] || return 1

      rm -rf "$builddir"
      mkdir -p "$(dirname "$builddir")"
      git clone --depth 1 "https://aur.archlinux.org/${pkg}.git" "$builddir" || return 1

      sed -i "s|/usr/bin/gradle|env GRADLE_HOME=\"${gradle_home}\" \"${gradle_home}/bin/gradle\" --no-daemon|" \
        "$builddir/PKGBUILD"
      # If upstream stops calling /usr/bin/gradle the substitution is a no-op and
      # the build would silently use the broken one. Fail loudly instead.
      grep -q "${gradle_home}/bin/gradle" "$builddir/PKGBUILD" || {
        echo "!! ${pkg}: PKGBUILD no longer calls /usr/bin/gradle; patch needs revisiting"
        return 1
      }

      # Build and install as two steps rather than one `makepkg -si`.
      #
      # makepkg's `--noconfirm` is narrower than it looks: the man page says it
      # covers confirmation "when resolving dependencies", and the install that
      # `-i` performs afterwards is a separate `pacman -U` that makepkg drives
      # itself. That is where the [Y/n] and the password prompt in the middle of
      # the Limine builds come from -- inside a step that from here looks like
      # one command with --noconfirm already on it.
      #
      # Doing the install ourselves means the flags are ours: --noconfirm, and a
      # sudo that the NOPASSWD rule from the top of the script covers. --needed so
      # a re-run that rebuilt an identical version does not reinstall it.
      #
      # `makepkg --packagelist` prints the exact paths that this PKGBUILD will
      # produce -- more than one for a split package -- which is what makes this
      # exact rather than a *.pkg.tar.zst glob that would also match whatever an
      # earlier build left in the directory.
      (cd "$builddir" && makepkg -s --noconfirm --needed) || return 1

      local built=()
      mapfile -t built < <(cd "$builddir" && makepkg --packagelist)
      [[ ${#built[@]} -gt 0 ]] || return 1

      sudo pacman -U --noconfirm --needed "${built[@]}"
    }

    for pkg in limine-mkinitcpio-hook limine-snapper-sync; do
      try "AUR: $pkg" build_with_vendored_gradle "$pkg"
    done

    if pacman -Q limine-snapper-sync >/dev/null 2>&1; then
      # Both limine tools and the `snapshot` command must agree on where the ESP
      # is, so the detected value is written into both configs rather than
      # auto-detected separately by each of them.
      sed -e "s|@@ESP_PATH@@|${esp_path}|" \
        "$DOTFILES/snapshots/limine-snapper-sync.conf" |
        sudo install -m 644 -o root -g root /dev/stdin /etc/limine-snapper-sync.conf

      # A read-only snapshot cannot be booted by a system that expects to write
      # to /, so btrfs-overlayfs gives it a writable overlay. Derived from the
      # live HOOKS rather than shipped as a fixed line, so it composes with
      # whatever else a given machine needs, and re-running is idempotent.
      #
      # kms is dropped on NVIDIA machines only. The hook pulls the in-tree
      # nouveau driver's firmware into the early CPIO -- GSP blobs for every
      # chip, ~107 MiB of it -- which is dead weight when the proprietary driver
      # is in use, and it is charged against the ESP once per kernel generation
      # that limine-snapper-sync has to keep. On amdgpu/intel, early KMS is
      # wanted and the firmware is a fraction of the size, so it stays.
      hooks="$(sed -nE 's/^HOOKS=\((.*)\)$/\1/p' /etc/mkinitcpio.conf | tail -1)"
      # One package at a time: `pacman -Q a b c` exits non-zero when *any* of them
      # is missing, so querying the whole list at once would never match.
      drop_kms=no
      for driver in nvidia-open-dkms nvidia-open nvidia-dkms nvidia; do
        pacman -Qq "$driver" >/dev/null 2>&1 && drop_kms=yes && break
      done
      new_hooks=""
      for hook in $hooks; do
        [[ "$hook" == "kms" && "$drop_kms" == "yes" ]] && continue
        [[ "$hook" == "btrfs-overlayfs" ]] && continue
        new_hooks+="$hook "
        [[ "$hook" == "filesystems" ]] && new_hooks+="btrfs-overlayfs "
      done
      sudo mkdir -p /etc/mkinitcpio.conf.d
      sudo tee /etc/mkinitcpio.conf.d/btrfs-snapshots.conf >/dev/null <<HOOKSCONF
# Managed by dotfiles/install.sh -- see snapshots/README.md
# Derived from HOOKS in /etc/mkinitcpio.conf; re-run install.sh to regenerate.
HOOKS=(${new_hooks% })
HOOKSCONF

      # Writing the drop-in changes nothing until the images are rebuilt: the
      # running initramfs keeps whatever HOOKS it was born with, so without this
      # a read-only snapshot has no btrfs-overlayfs to give it a writable layer
      # and the ESP keeps paying for firmware nobody loads. Regenerating also
      # fires limine-mkinitcpio-hook, which is what puts the kernel entries in
      # limine.conf in the first place.
      #
      # /usr/bin/mkinitcpio by absolute path, and that is the whole point of the
      # line. limine-mkinitcpio-hook ships /usr/local/bin/mkinitcpio, a wrapper
      # that runs the real one and then, for any -P or -p invocation, asks:
      #
      #   ==> Would you like to run 'limine-mkinitcpio' now? [Y/n]:
      #
      # It is a bare `read` with no check for whether anything is listening, and
      # /usr/local/bin comes first in sudo's secure_path, so a plain `sudo
      # mkinitcpio -P` sits there waiting for a keystroke in the middle of an
      # install that is supposed to run unattended. Calling the real binary skips
      # the wrapper and its question.
      #
      # Nothing is lost by skipping it. The answer would have been no in any case:
      # the wrapper's limine-mkinitcpio would run *here*, before
      # /etc/limine-entry-tool.conf is written a few lines down, so it would build
      # its entries from a kernel command line this script has not composed yet.
      # `limine-update` below does the same work in the right order.
      try "regenerate initramfs" sudo /usr/bin/mkinitcpio -P

      # The kernel command line, built from the running system. A committed
      # PARTUUID would boot the wrong disk on the next machine.
      root_uuid="$(findmnt -no UUID /)"
      root_subvol="$(findmnt -no OPTIONS / | tr ',' '\n' | sed -n 's/^subvol=\/\?//p' | head -1)"
      # Everything the running kernel was given except what the bootloader
      # supplies itself -- so zswap.enabled=0 and friends survive the migration.
      extra_cmdline="$(tr ' ' '\n' </proc/cmdline |
        grep -vE '^(BOOT_IMAGE|initrd|root|rootflags|rootfstype|ro|rw)(=|$)' |
        tr '\n' ' ' | sed 's/ *$//')"
      cmdline="rw root=UUID=${root_uuid} rootfstype=btrfs rootflags=subvol=${root_subvol}${extra_cmdline:+ $extra_cmdline}"

      sed -e "s|@@CMDLINE@@|${cmdline}|" -e "s|@@ESP_PATH@@|${esp_path}|" \
        "$DOTFILES/snapshots/limine-entry-tool.conf" |
        sudo install -m 644 -o root -g root /dev/stdin /etc/limine-entry-tool.conf

      # Writes the boot entries and installs the EFI binary. Non-fatal: a machine
      # whose ESP is somewhere unexpected should report that and carry on rather
      # than take the whole install down.
      try "limine boot entries" sudo limine-update

      sudo systemctl enable limine-snapper-sync.service
    fi

  fi

  # grub-btrfs was this repo's previous answer, and on an archinstall layout it
  # never worked: the bootloader is not GRUB, so grub-btrfsd regenerated a
  # grub.cfg that nothing read. Removed rather than left running, and `grub`
  # goes with it -- but only when it was an orphaned dependency, which `-Rns`
  # decides. On a machine that really does boot GRUB, grub-btrfs is doing its
  # job and both stay: that is the same machine the guard above left alone.
  if [[ "$grub_is_live" != "yes" ]] && pacman -Q grub-btrfs >/dev/null 2>&1; then
    echo "==> Removing grub-btrfs (superseded by limine-snapper-sync)"
    sudo systemctl disable --now grub-btrfsd.service 2>/dev/null || true
    sudo rm -f /etc/systemd/system/grub-btrfsd.service
    try "remove grub-btrfs" sudo pacman -Rns --noconfirm grub-btrfs
  fi
else
  echo "==> Root is not btrfs, skipping snapshot tooling"
fi

############################################################
# WIFI DONGLE (Realtek RTL8188GU)                          #
############################################################

# The RTL8188GU dongle boots in USB CD-ROM mode and has no
# in-kernel driver. usb_modeswitch flips it into wifi mode,
# and the rtl8188gu-dkms-git driver (in the AUR list below)
# provides the kernel module. dkms + linux-headers are
# required to build that module against the running kernel.
# NetworkManager (next section) drives the dongle via
# wpa_supplicant, so no separate wifi backend is enabled here.

echo "==> Installing wifi dongle support (RTL8188GU)"

pac \
  usb_modeswitch \
  dkms \
  linux-headers

############################################################
# NETWORKING (NetworkManager) + PROTON VPN                 #
############################################################

# Proton VPN's Linux app only ships a NetworkManager backend,
# so NetworkManager must own networking. We enable it and mask
# systemd-networkd (set up by archinstall) so the two don't
# fight over interfaces. networkd is socket-activated, so its
# sockets are masked too or it comes back to life. The switch
# takes effect on the reboot at the end of this script, so the
# rest of the install keeps its current network.

echo "==> Installing NetworkManager + Proton VPN"

pac \
  networkmanager \
  wpa_supplicant \
  network-manager-applet \
  networkmanager-openvpn \
  gnome-keyring \
  proton-vpn-gtk-app

sudo systemctl enable NetworkManager

# NetworkManager is what configures the interfaces after the reboot, and it
# would put an IPv6 address back on the next connection whatever the sysctl in
# the IPv6 section says -- the sysctl disables the protocol on the interfaces
# that exist now, NM creates the configuration for the ones that exist later.
# Setting the per-connection default here covers both wifi and ethernet without
# editing individual connection profiles, which are machine state and not in
# this repo.
sudo mkdir -p /etc/NetworkManager/conf.d
sudo tee /etc/NetworkManager/conf.d/10-disable-ipv6.conf >/dev/null <<'NMIPV6'
# Managed by dotfiles/install.sh -- see the IPv6 section of install.sh
[connection]
ipv6.method=disabled
NMIPV6

sudo systemctl mask \
  systemd-networkd.service \
  systemd-networkd.socket \
  systemd-networkd-varlink.socket \
  systemd-networkd-varlink-metrics.socket \
  systemd-networkd-resolve-hook.socket

# Auto-unlock the GNOME keyring at login so Proton VPN can store
# its session/credentials (via libsecret) without a separate
# prompt. pam_gnome_keyring is optional, so a missing module
# never blocks login.
if ! grep -q pam_gnome_keyring /etc/pam.d/sddm; then
  echo "==> Enabling GNOME keyring auto-unlock in SDDM PAM"
  echo 'auth       optional     pam_gnome_keyring.so' |
    sudo tee -a /etc/pam.d/sddm >/dev/null
  echo 'session    optional     pam_gnome_keyring.so auto_start' |
    sudo tee -a /etc/pam.d/sddm >/dev/null
fi

############################################################
# TAILSCALE                                                #
############################################################

echo "==> Installing Tailscale"

# Only the daemon is enabled here. Joining the tailnet is a browser login, so it
# waits for post-install.sh, which also makes this user the operator so that
# `tailscale up/down/set` work without sudo afterwards. It coexists with Proton
# VPN: both are WireGuard, but tailscale0 only routes 100.64.0.0/10 and the
# tailnet's own routes, so neither takes the other's default route.
pac tailscale
sudo systemctl enable tailscaled

############################################################
# DOCKER                                                   #
############################################################

echo "==> Installing Docker"

# Only the engine here. docker-buildx (and compose, debug, mcp, scout) are
# *provided by* the docker-desktop AUR package installed further down, and
# pacman treats provider and provided as a hard conflict -- asking for
# docker-buildx by name aborts the transaction on a machine that already has
# docker-desktop, and on a fresh one it wins the race and makes the later
# docker-desktop build the casualty instead. Let docker-desktop supply them.
pac docker

# The socket, not the service. docker.socket is an idle listener on
# /var/run/docker.sock costing nothing until something connects, and it
# `Triggers=docker.service`, so the first `docker` command starts the daemon
# and every one after it finds it already up. Enabling docker.service instead
# runs dockerd and containerd from boot -- about 200 MB resident and a
# container restore pass -- on every session, including the many that never
# touch a container. The disable is for machines installed before this changed:
# the script is re-runnable, and enabling the socket does not undo the service.
sudo systemctl disable docker.service
sudo systemctl enable docker.socket
# Takes effect at the next login, which the reboot at the end covers.
sudo usermod -aG docker "$USER"

############################################################
# AUR PACKAGES                                             #
############################################################

# One package at a time: the AUR moves, and a single dead or unbuildable
# target used to abort the whole script -- taking the dotfiles, the shell and
# the graphics drivers down with it. Now a casualty is reported and skipped.
echo "==> Installing AUR packages"

# ghostty, btop, bluetui and wiremix used to be here and are not any more: all
# four landed in [extra], and they are installed with the pacman packages
# further up. That is four source builds -- ghostty's Zig one and two Rust ones
# -- traded for four downloads. ghostty is the one that had to move rather than
# merely wanted to: its AUR package was deleted when the repo package appeared,
# so `yay -S ghostty` now resolves to [extra] anyway and the entry here was
# doing nothing but confusing the reader.
#
# What is left is genuinely AUR: our own tools, the repackaged proprietary
# ones, and four that still compile -- rtl8188gu-dkms-git because a kernel
# module has to be built against the running kernel, tensaku, wifitui and
# xdg-desktop-portal-termfilechooser because none has a -bin variant. README
# section 9 has the accounting.
aur_packages=(
  rtl8188gu-dkms-git
  herdr-bin
  gh-dash-bin
  ttf-joypixels # the colour emoji font, and what gen-emoji-data.py checks coverage against
  1password
  1password-cli # `op`; needs the app's "Integrate with 1Password CLI" toggle (README section 3)
  brave-bin
  orca-slicer-bin
  wifitui
  xdg-desktop-portal-termfilechooser # the yazi file picker; see portal/
  docker-desktop
  kanata-bin
  tensaku # the screenshot annotation editor clicking a screenshot notification opens
  vtsls   # nvim's TypeScript language server; the rest are pacman packages above
)

if command -v yay >/dev/null 2>&1; then
  for pkg in "${aur_packages[@]}"; do
    try "AUR: $pkg" yay -S "${YAY_FLAGS[@]}" "$pkg"
  done
else
  # One line instead of sixteen identical failures: without yay none of these
  # can be attempted, and the summary should say why once.
  skip "every AUR package (yay is not installed)"
fi

# docker-desktop ships a user unit wanted by graphical-session.target, and
# left enabled it costs about 5 GB of RSS from login: com.docker.backend, an
# Electron UI, and a qemu VM given 8 GB that measured 3.3 GB resident on a
# machine that had not run a container all session. Docker Desktop is a GUI
# app, so it is launched from the launcher like any other -- its .desktop entry
# starts the unit -- and the disable is what stops it also being a boot
# service. Explicitly disabled rather than merely not enabled because this
# script is re-runnable and has to undo the enable it used to do.
#
# systemd's bookkeeping is deliberately left in /etc rather than a .wants
# symlink stowed from here: the state is one flag, and a repo that owned it
# would have to own the whole user unit directory to express it.
if pacman -Q docker-desktop >/dev/null 2>&1; then
  systemctl --user disable docker-desktop.service
fi

# Brave is configured with enterprise policy, the only part of its setup that
# can live in a repo: the profile's Preferences files are signed per machine,
# and Brave resets any value it finds edited behind its back. Policy is also
# the only switch that removes the extras' toolbar buttons and menu entries,
# and it survives a profile reset.
#
# managed.json is enforced and greyed out in Settings: the debloat (Rewards,
# Wallet, VPN, Leo, News, Talk, Tor, telemetry, bookmarks), the force-installed
# extensions, spellcheck and per-site notifications. recommended.json only sets
# a default that Settings can still change, which is why the search engine is
# there. Policies that Chromium does not accept as recommended (the URL lists,
# ExtensionInstallForcelist, SpellcheckLanguage) have to stay in managed.json;
# brave://policy flags one put in the wrong file.
#
# Chromium reads every JSON file in each directory, so dotfiles.json is ours
# alone and nothing else there is touched. Copied rather than symlinked: a
# root-read policy file pointing into $HOME would let anything running as the
# user rewrite browser policy. After editing either file, re-run these lines and
# press "Reload policies" in brave://policy.
for level in managed recommended; do
  try "brave $level policy" sudo install -D -m 644 -o root -g root \
    "$DOTFILES/brave/$level.json" "/etc/brave/policies/$level/dotfiles.json"
done

# Keyboard shortcuts have no policy, and patching them needs Brave to have run
# once and be closed, which an unattended run cannot arrange. post-install.sh
# does it.

# docker-desktop points the CLI at its own socket by writing a `desktop-linux`
# context and making it current, which is the right answer only while Desktop
# is running. With Desktop no longer a boot service, that context leaves
# `docker ps` failing to connect instead of socket-activating the system
# daemon, so the CLI is pointed back at /var/run/docker.sock. Launching Docker
# Desktop switches the context back to its own and does not switch it away
# again on quit -- re-run this line, or `docker context use default`, after a
# session that used it.
try "docker context" docker context use default

############################################################
# NODE SETUP                                               #
############################################################

echo "==> Installing Node.js and packages"

pac nodejs npm

# tree-sitter-cli is what nvim-treesitter compiles parsers with. It used to come
# from `npm install -g`, but that package is a shell whose install script
# downloads the real binary, and the script silently did not run: the result was
# a /usr/bin/tree-sitter pointing at a file that was never there, and every
# parser build failing with ENOENT. [extra] packages the binary itself. A
# machine that still has the npm copy has to lose it first, or pacman refuses
# over the conflicting /usr/bin/tree-sitter.
if command -v npm >/dev/null 2>&1 && npm ls -g tree-sitter-cli >/dev/null 2>&1; then
  try "remove npm tree-sitter-cli" sudo npm uninstall -g tree-sitter-cli
fi
pac tree-sitter-cli

# The language servers and formatters nvim uses (nvim/.config/nvim/lua/plugins/
# lsp.lua and formatting.lua). They used to come from mason.nvim, which
# downloaded its own copies into nvim's data dir on first start; as packages
# they are on PATH for every tool, and pacman keeps them current. vtsls, the
# TypeScript server, is the one not in [extra] and sits in the AUR list.
pac lua-language-server stylua shfmt biome tailwindcss-language-server

############################################################
# RUST TOOLCHAIN                                           #
############################################################

# Not what installs pkg any more -- since v0.1.2 it ships prebuilt binaries for
# all four linux/macOS targets and the block below downloads one. It stays
# because this box is where pkg gets worked on: pointing it at a clone means
# `cargo install --path ~/Code/pkg --root ~/.local` (README section 12), and
# that needs cargo on a machine that has never had it.
#
# Not for the installer's cargo fallback, which sounds like a second reason and
# is not -- it runs `cargo install --git` against the same GitHub the release
# download just failed to reach, so it only rescues a target with no published
# asset, and all four are published.
#
# rustup rather than the `rust` package so the toolchain can be updated
# independently of the distro, and the pacman build of rustup rather than the
# one from rustup.rs because that installer appends `. "$HOME/.cargo/env"` to
# .zshenv, .profile, .bashrc and .bash_profile -- none of which are in this
# repo. The pacman package puts its shims in /usr/bin, so nothing here has to
# touch PATH.
echo "==> Installing Rust"

# Arch's `rust` package and rustup's shims own the same paths, so pacman calls
# them a conflict and asks ":: rustup and rust are in conflict. Remove rust?
# [y/N]" -- a question --noconfirm answers with the default, which is no, which
# aborts the transaction. That is why `pacman: rustup` came back as a skipped
# step on a machine that happened to have `rust` installed, and why `rust
# stable toolchain` was skipped straight after it: nothing had installed the
# shims. Removing it first turns both back into no-ops. Nothing in this repo
# wants the distro toolchain; the whole point of rustup here is updating it
# independently of the distro.
if pacman -Qq rust >/dev/null 2>&1; then
  echo "==> Removing the rust package (rustup replaces it)"
  try "remove rust" sudo pacman -Rs --noconfirm rust
fi

pac rustup

# The package ships the shims only. Until a default toolchain is chosen every
# `cargo` call fails with "no default toolchain configured"; this both picks
# stable and downloads it, and is a no-op once it is in place.
if command -v rustup >/dev/null 2>&1; then
  try "rust stable toolchain" rustup default stable
else
  skip "rust stable toolchain (rustup is not installed)"
fi

############################################################
# TOOLS INSTALLED OUTSIDE PACMAN                           #
############################################################

# Claude Code has no Arch package; its installer drops a versioned binary in
# ~/.local/share/claude and links it into ~/.local/bin, which .zshrc puts on
# PATH. The bar's agent-usage module reads the state this writes.
if ! command -v claude >/dev/null 2>&1 && [[ ! -x "$HOME/.local/bin/claude" ]]; then
  echo "==> Installing Claude Code"
  try "Claude Code" bash -c 'curl -fsSL https://claude.ai/install.sh | bash'
fi

# The blocks below install our own projects the way a stranger would --
# from GitHub over HTTPS, not from ~/Code. A fresh machine has no checkouts yet
# and the 1Password SSH agent is not signed in at this point, so nothing here
# can be an editable install. Swapping one for a working copy later is a single
# command, noted in each block.

# buds-tui: `buds` in a terminal, for the earbud readings BlueZ does not carry
# -- battery per bud, noise-cancelling mode, equaliser. The quickshell Bluetooth
# module used to launch it on a click and opens its own panel now, so nothing in
# the shell depends on this being installed. For development, clone it and
# `uv tool install --force --python /usr/bin/python3 --editable ~/Code/buds-tui`.
#
# --python is not optional: without it uv builds the tool against a standalone
# interpreter that has no Bluetooth sockets, and buds cannot reach the earbuds.
if [[ ! -x "$HOME/.local/bin/buds" ]]; then
  echo "==> Installing buds-tui"
  try "buds-tui" uv tool install --python /usr/bin/python3 \
    git+https://github.com/danilolucasmd/buds-tui.git
fi

# pkg: one set of verbs over pacman, yay and flatpak. Its installer downloads
# the prebuilt binary for this platform from the latest GitHub release and puts
# it in ~/.local/bin, building from source with cargo only if that fails -- the
# rust toolchain above is what makes that fallback a fallback rather than an
# error. For development, clone it and
# `cargo install --path ~/Code/pkg --root ~/.local`.
#
# PKG_NO_MODIFY_PATH because .zshrc is a stow symlink into this repo: left to
# itself the installer appends its own PATH line straight into the dotfiles.
# ~/.local/bin is already exported there.
if [[ ! -x "$HOME/.local/bin/pkg" ]]; then
  echo "==> Installing pkg"
  try "pkg" bash -c 'set -o pipefail
    curl -fsSL https://raw.githubusercontent.com/danilolucasmd/pkg/main/install.sh |
      PKG_NO_MODIFY_PATH=1 sh'
fi

# vtrim: the vim-style video trimmer T opens from yazi (yazi/). No releases, so
# cargo builds it from the repo with the toolchain above; it links libmpv from
# the mpv package and shells out to ffmpeg, both installed earlier. Its config
# is the vtrim stow package. For development, clone it and
# `cargo install --path ~/Code/vtrim --root ~/.local`.
if [[ ! -x "$HOME/.local/bin/vtrim" ]]; then
  echo "==> Installing vtrim"
  try "vtrim" cargo install --locked --root "$HOME/.local" \
    --git https://github.com/danilolucasmd/vtrim.git
fi

############################################################
# SYSTEM DOTFILES                                          #
############################################################

echo "==> Applying system dotfiles"
cd "$DOTFILES"
sudo stow -t / sddm

############################################################
# USER DOTFILES                                            #
############################################################

echo "==> Applying user dotfiles"
resolve_stow_conflicts \
  btop fastfetch ghostty git hypr lazygit mangohud mpv nvim scripts sounds \
  portal quickshell tensaku udiskie vtrim wallpapers wireplumber xcompose yazi zathura zsh
stow \
  btop \
  fastfetch \
  ghostty \
  git \
  hypr \
  lazygit \
  mangohud \
  mpv \
  nvim \
  portal \
  scripts \
  sounds \
  quickshell \
  tensaku \
  udiskie \
  vtrim \
  wallpapers \
  wireplumber \
  xcompose \
  yazi \
  zathura \
  zsh

# The wallpaper is addressed through one stable path, ~/.local/state/hypr/wallpaper,
# which hyprland.lua exports as $ACTIVE_WALLPAPER_PATH and both hyprpaper and
# hyprlock read. The link is runtime state and deliberately not in the repo --
# it is what the quickshell picker retargets when a wallpaper is chosen -- so a
# fresh machine has to be given one, and only a fresh machine: a link that is
# already there points at whatever was last picked and must survive a re-run.
# Repointed rather than left alone when it dangles, which is what a wallpaper
# deleted from the repo leaves behind.
if [[ ! -e "$HOME/.local/state/hypr/wallpaper" ]]; then
  mkdir -p "$HOME/.local/state/hypr"
  ln -sfn "$HOME/.config/wallpapers/Pablo Garcia Saldana.jpg" \
    "$HOME/.local/state/hypr/wallpaper"
fi

# dbus, claude and herdr are stowed with --no-folding so that
# ~/.local/share/dbus-1/services, ~/.claude and ~/.config/herdr stay real
# directories. Each of them is written into by something other than this repo --
# Claude Code keeps its credentials, history and caches in ~/.claude, and herdr
# keeps its session layout, logs, sockets and installed plugins (clone-layout,
# below) in ~/.config/herdr -- and letting stow fold any of them into a single
# symlink would send all of that into this repo.
#
# dbus carries one file: the activation entry that makes yazi-filemanager1
# (scripts/) the session's org.freedesktop.FileManager1, which is what "Show in
# folder" in Brave and OrcaSlicer calls. See dbus/README.md.
stow --no-folding dbus

# gtk carries the GTK Open/Save dialogs' sidebar bookmarks,
# ~/.config/gtk-3.0/bookmarks, which GTK 4 still reads from the gtk-3.0 path.
# --no-folding so that ~/.config/gtk-3.0 stays a real directory:
# folding it would pull the whole GTK 3 config dir into this repo, and theme
# tools like nwg-look write a settings.ini in there. --ignore keeps dconf.ini,
# which is loaded below rather than symlinked, out of $HOME; it adds to stow's
# built-in ignore list rather than replacing it, so README.md is still skipped.
resolve_stow_conflicts --no-folding --ignore='^dconf\.ini$' gtk
stow --no-folding --ignore='^dconf\.ini$' gtk

# The dialogs' preferences -- hidden files shown, newest first -- live in dconf, a binary database the whole
# desktop shares, so it is the one thing here that cannot be a stow symlink.
# `dconf load` merges: it writes the keys in the keyfile and leaves every other
# key alone, which is what makes loading at `/` safe and re-runnable. Only keys
# that differ from the GSettings schema defaults are in there; see
# gtk/README.md for how to add one. Needs a dconf the user can write, so
# it is deliberately not sudo.
try "GTK dialog preferences" dconf load / <"$DOTFILES/gtk/dconf.ini"

# yazi plugins are not in the repo: package.toml pins each one by commit and
# hash, and `ya pkg install` fetches exactly that into the stowed plugins/
# directory, which .gitignore keeps out of git. A network step, so wrapped.
try "yazi plugins" ya pkg install

# panels carries the desktop entries that put every quickshell panel in the
# launcher by name. --no-folding so that ~/.local/share/applications stays a real
# directory -- webapps/generate.sh writes the web-app launchers in there,
# and folding would send those into this repo. See panels/README.md.
stow --no-folding panels

# kanata carries two files: the keymap and a systemd user unit. --no-folding so
# that ~/.config/systemd/user stays a real directory -- `systemctl --user
# enable` writes its default.target.wants symlink in there, and folding would
# put systemd's bookkeeping inside this repo.
resolve_stow_conflicts --no-folding kanata
stow --no-folding kanata

# fcitx5 carries the keyboard engine's config, which unbinds hint mode (the
# word suggestion popup). --no-folding so that ~/.config/fcitx5 stays a real
# directory: fcitx5 writes its profile and a cache of every xkb layout in there.
# fcitx5-configtool would replace the symlink with a file of its own on save, so
# change this file here rather than through that tool.
resolve_stow_conflicts --no-folding fcitx5
stow --no-folding fcitx5

# kanata reads the built-in keyboard from /dev/input/event* (group `input`) and
# writes the remapped stream to /dev/uinput. logind already grants the active
# seat's user an ACL on /dev/uinput, so `input` is the only group needed. Takes
# effect at the next login.
sudo usermod -aG input "$USER"

# /dev/uinput only exists once the module is loaded; on a fresh boot nothing
# else pulls it in.
echo uinput | sudo tee /etc/modules-load.d/uinput.conf >/dev/null

if pacman -Q kanata-bin >/dev/null 2>&1; then
  systemctl --user enable kanata.service
fi

resolve_stow_conflicts --no-folding claude
stow --no-folding claude

# caveman is a Claude Code plugin that swaps Claude's prose for clipped,
# telegraphic answers -- same technical content, far fewer output tokens. The
# marketplace it comes from and its enabled state are both declared in the
# settings.json stowed just above, but those declarations do not install
# anything on their own: the plugin CLI still has to clone the marketplace into
# ~/.claude/plugins and register the plugin. That is all these two commands do,
# and they write back into the same stowed settings.json, so the entries this
# repo already tracks are rewritten identically and the file stays clean.
#
# Deliberately after the stow: run before it and the CLI would create a real
# ~/.claude/settings.json, which resolve_stow_conflicts would then shove aside
# as .pre-stow. Upstream: https://github.com/JuliusBrussee/caveman
#
# `claude` is in ~/.local/bin, which .zshrc puts on PATH -- but this script is
# bash and never sources it, so the binary is addressed by path when the
# command is not already visible.
CLAUDE_BIN="$(command -v claude || echo "$HOME/.local/bin/claude")"
if [[ -x "$CLAUDE_BIN" ]]; then
  if ! "$CLAUDE_BIN" plugin marketplace list 2>/dev/null |
    grep -q 'JuliusBrussee/caveman'; then
    try "caveman marketplace" \
      "$CLAUDE_BIN" plugin marketplace add JuliusBrussee/caveman
  fi

  if ! "$CLAUDE_BIN" plugin list 2>/dev/null | grep -q 'caveman@caveman'; then
    try "caveman plugin" \
      "$CLAUDE_BIN" plugin install caveman@caveman --scope user
  fi
fi

# open-link is our own Claude Code plugin: /open opens a link from Claude's
# last reply with xdg-open, without spending a model turn on it. It lives in
# its own repo, which doubles as its marketplace, and is declared in the
# stowed settings.json the same way caveman is; these two commands do the
# cloning and registering those declarations cannot do on their own.
# Source: https://github.com/danilolucasmd/claude-open-link
if [[ -x "$CLAUDE_BIN" ]]; then
  if ! "$CLAUDE_BIN" plugin marketplace list 2>/dev/null |
    grep -q 'danilolucasmd/claude-open-link'; then
    try "open-link marketplace" \
      "$CLAUDE_BIN" plugin marketplace add danilolucasmd/claude-open-link
  fi

  if ! "$CLAUDE_BIN" plugin list 2>/dev/null |
    grep -q 'open-link@claude-open-link'; then
    try "open-link plugin" \
      "$CLAUDE_BIN" plugin install open-link@claude-open-link --scope user
  fi
fi

# caveman resolves its default mode from, in order: $CAVEMAN_DEFAULT_MODE, a
# checked-in .caveman.json in the repo being worked on, this user config, and
# finally its own built-in default -- which happens to be `full` today, so
# without this file the mode every session opens in is whatever upstream last
# decided. Pinning it here makes the choice ours and survives that changing.
#
# --no-folding so ~/.config/caveman stays a real directory: the caveman CLI
# writes its own state (login token, cavemem) alongside this file, and none of
# that belongs in the repo.
resolve_stow_conflicts --no-folding caveman
stow --no-folding caveman

resolve_stow_conflicts --no-folding herdr
stow --no-folding herdr

# herdr writes ~/.claude/hooks/herdr-agent-state.sh and owns it -- the file says
# so in its header, and herdr overwrites it on every update. The hook entry that
# calls it is in the settings.json above; this puts the script itself in place.
#
# Both of these need the herdr binary, which comes from herdr-bin in the AUR
# section -- so when that build was a casualty, they are skipped once with a
# reason rather than failing twice with "command not found".
if command -v herdr >/dev/null 2>&1; then
  try "herdr Claude integration" herdr integration install claude

  # Our own herdr plugin: every new workspace or worktree opens with the tab
  # and pane geometry of the one it was created from. Fetched from GitHub into
  # ~/.config/herdr/plugins, which the --no-folding stow above keeps out of
  # this repo. Needs jq, installed with the pacman packages. For development,
  # clone it and `herdr plugin link ~/Code/herdr-clone-layout` against a
  # running server.
  try "herdr clone-layout plugin" herdr plugin install \
    danilolucasmd/herdr-clone-layout --yes

  # Also ours: Ctrl+` toggles a shell pane under the left pane of the current
  # tab. Same story as above, `herdr plugin link ~/Code/herdr-terminal` for
  # development.
  try "herdr terminal plugin" herdr plugin install \
    danilolucasmd/herdr-terminal --yes
else
  skip "herdr Claude integration and plugins (herdr is not installed)"
fi

############################################################
# ZSH + on-my-zsh                                          #
############################################################

pac zsh

export RUNZSH=no
export CHSH=no
export KEEP_ZSHRC=yes

if [[ ! -d "$HOME/.oh-my-zsh" ]]; then
  try "oh-my-zsh" bash -c 'set -o pipefail
    curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh | sh'
fi

############################################################
# ZSH PLUGINS (oh-my-zsh custom)                           #
############################################################

echo "==> Installing zsh plugins"

ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

# .zshrc names all three in its plugins list, and zsh warns rather than fails
# for one that is missing -- so a clone that times out costs an autosuggestion,
# not a login shell. try() rather than a bare clone for the same reason the AUR
# packages use it: one dead network moment should not end the install.
if [[ ! -d "$ZSH_CUSTOM/plugins/zsh-autosuggestions" ]]; then
  try "zsh-autosuggestions" git clone https://github.com/zsh-users/zsh-autosuggestions \
    "$ZSH_CUSTOM/plugins/zsh-autosuggestions"
fi

if [[ ! -d "$ZSH_CUSTOM/plugins/fzf-tab" ]]; then
  try "fzf-tab" git clone https://github.com/Aloxaf/fzf-tab \
    "$ZSH_CUSTOM/plugins/fzf-tab"
fi

if [[ ! -d "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting" ]]; then
  try "zsh-syntax-highlighting" git clone https://github.com/zsh-users/zsh-syntax-highlighting \
    "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting"
fi

############################################################
# NAS                                                      #
############################################################

# pinas (a Raspberry Pi running OpenMediaVault) serves one SMB share, mounted
# at ~/NAS so yazi and everything else see it as an ordinary folder.
#
# x-systemd.automount rather than a boot-time mount: nothing touches the NAS
# until the folder is opened, so a powered-off Pi costs nothing at boot or at
# login. noauto keeps the mount itself out of local-fs, and nofail makes sure
# a missing NAS can never drop boot into emergency mode.
#
# soft and mount-timeout=5 are what stop a dead NAS from freezing whatever
# opened the folder: the default hard mount retries forever, which in a file
# manager means a window that hangs until the Pi comes back. idle-timeout
# unmounts after ten quiet minutes, so a NAS that rebooted in the meantime is
# simply mounted afresh on the next access instead of leaving a stale handle.
#
# The password is per machine and lives in /etc/samba/credentials/pinas,
# written by `nas-setup`, which post-install.sh runs. Until then, opening
# ~/NAS fails with a permission error and nothing else is affected.
echo "==> Adding the NAS automount"
mkdir -p "$HOME/NAS"
if ! grep -q '^//pinas/shared ' /etc/fstab; then
  printf '\n# pinas SMB share, mounted on first access (see install.sh, NAS)\n//pinas/shared %s cifs credentials=/etc/samba/credentials/pinas,uid=%s,gid=%s,vers=3.1.1,soft,_netdev,nofail,noauto,x-systemd.automount,x-systemd.mount-timeout=5,x-systemd.idle-timeout=10min 0 0\n' \
    "$HOME/NAS" "$(id -u)" "$(id -g)" | sudo tee -a /etc/fstab >/dev/null
fi
try "NAS automount" sudo systemctl daemon-reload
try "NAS automount" sudo systemctl restart remote-fs.target

############################################################
# TRASH                                                    #
############################################################

# ~/Trash is a symlink into the freedesktop trash that yazi's d (and every GTK
# app) moves files to, so it sits in the home folder beside NAS instead of
# behind a hidden path. It points at files/, not the Trash root: the root also
# holds info/, the .trashinfo records that say where each file came from, and
# showing those next to the files would only be clutter. Moving a file out of
# ~/Trash by hand leaves its record behind, which is harmless; trash-restore
# style tools just stop listing it. mkdir first because the trash only exists
# once something has been deleted, and a link to nothing would show as broken.
echo "==> Linking ~/Trash"
mkdir -p "$HOME/.local/share/Trash/files" "$HOME/.local/share/Trash/info"
[ -e "$HOME/Trash" ] && [ ! -L "$HOME/Trash" ] || ln -sfn "$HOME/.local/share/Trash/files" "$HOME/Trash"

############################################################
# SERVICES                                                 #
############################################################

echo "==> Enabling services"
sudo systemctl enable bluetooth.service

############################################################
# DEFAULT APPLICATIONS                                     #
############################################################

# yazi owns directories, through yazi-folder.desktop (the yazi package), which
# opens it in a ghostty window. Not yazi's own yazi.desktop: that one is
# Terminal=true, which xdg-open outside a desktop environment can only run in
# the terminal it was started from, and an app opening a folder has none.
# xdg-mime writes whatever it is given without checking, so a wrong name here
# sits in mimeapps.list doing nothing but shadowing the real handler.
echo "==> Setting default applications"
xdg-mime default yazi-folder.desktop inode/directory

# mpv owns video. Taken from the MimeType list mpv.desktop itself declares
# rather than a hand-kept list, so a format mpv learns to claim is picked up on
# the next run. Without this the handler is whichever installed app sorted
# first, which on this machine was once Video Trimmer (since replaced by vtrim):
# double-clicking a film in a file manager opened an editor. Audio is left alone on purpose.
if [[ -f /usr/share/applications/mpv.desktop ]]; then
  mapfile -t mpv_video_types < <(
    sed -n 's/^MimeType=//p' /usr/share/applications/mpv.desktop | tr ';' '\n' | grep '^video/'
  )
  try "mpv as video handler" xdg-mime default mpv.desktop "${mpv_video_types[@]}"
fi

# Brave is the browser for every link opened outside a browser: xdg-open, and
# through it terminal links (ghostty, herdr) and other apps. Set explicitly
# so no other installed app's desktop entry can win the same types. xdg-settings covers http, https and text/html;
# about: and unknown schemes go with them. mailto: is left to Brave's own entry.
try "brave as web browser" xdg-settings set default-web-browser brave-browser.desktop
try "brave for about/unknown" xdg-mime default brave-browser.desktop \
  x-scheme-handler/about x-scheme-handler/unknown
# Images and XML too, named so the fallback cannot land on another app. Enter
# on a picture in yazi opens tensaku regardless (yazi's own opener).
try "brave for images/xml" xdg-mime default brave-browser.desktop \
  image/png image/jpeg image/gif image/webp \
  text/xml application/xml application/xhtml+xml application/xhtml_xml \
  application/rss+xml application/rdf+xml
# PDFs in zathura rather than the browser: a viewer of its own keeps them out
# of the tabs.
# The desktop entry is the mupdf backend's, which is the one that lists PDF.
try "zathura for pdf" xdg-mime default org.pwmt.zathura-pdf-mupdf.desktop application/pdf

# Through sudo, not as a bare `chsh`: chsh authenticates the user with PAM in
# its own right, so a plain call asks for the password again -- at the very end
# of an install that was given one at the start and has held it since. Under
# sudo it writes the same field in /etc/passwd with nothing to type, and the
# username has to be named explicitly because sudo's own user is root.
if [[ "$SHELL" != *zsh ]] && command -v zsh >/dev/null 2>&1; then
  echo "==> Making zsh the login shell"
  try "default shell" sudo chsh -s /usr/bin/zsh "$USER"
fi

############################################################
# GTK CEDILLA FIX                                          #
############################################################

# Makes ' + c produce ç rather than ć on the us-intl layout in GTK apps that do
# their own compose handling. The compose table itself is ~/.XCompose, stowed
# above; this patches gtk3's immodules.cache, which an upgrade regenerates, so
# it has to run again after one (README section 10 has the command).
echo "==> Applying GTK cedilla fix"
for cache in /usr/lib/gtk-2.0/2.10.0/immodules.cache /usr/lib/gtk-3.0/3.0.0/immodules.cache; do
  [[ -f "$cache" ]] || continue
  try "cedilla fix ($cache)" sudo sed -i \
    's/"az:ca:co:fr:gv:oc:pt:sq:tr:wa"/"az:ca:co:fr:gv:oc:pt:sq:tr:wa:en"/' "$cache"
done

############################################################
# WEB APPS                                                 #
############################################################

# Generate toolbar-free Brave web-app launchers (--app=URL)
# from webapps/apps.conf. See webapps/README.md.
echo "==> Generating Brave web app launchers"
try "Brave web apps" "$DOTFILES/webapps/generate.sh"

############################################################
# SANITY CHECKS                                            #
############################################################

command -v Hyprland >/dev/null || {
  echo "ERROR: Hyprland not found."
  exit 1
}

ls /usr/share/wayland-sessions/hyprland.desktop >/dev/null || {
  echo "ERROR: Hyprland session file missing."
  exit 1
}

############################################################
# DONE                                                     #
############################################################

echo "========================================================"
if ((${#FAILED[@]})); then
  echo " Setup complete, but these steps were skipped:"
  printf '   - %s\n' "${FAILED[@]}"
  echo
  # Nothing above stopped to ask, so this list is the only record of it. A
  # re-run is safe and idempotent, and picks up whatever has since been fixed
  # upstream -- which is usually all that a skipped AUR build needs.
  echo " Nothing was asked while these failed. Re-running install.sh retries them."
  echo
fi
echo " Reboot and log into the Hyprland session, then run ./post-install.sh"
echo " for the steps that need you there. README.md lists what is left after that."
echo "========================================================"
