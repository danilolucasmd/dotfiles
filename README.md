# Arch Linux Fresh Install – Manual & System Notes

This repository provides a reproducible setup for a fresh Arch Linux installation
using:

- pacman + yay for packages
- GNU Stow for dotfiles (user and system)
- A single `install.sh` bootstrap script

Most of the system is fully automated.
This document describes what is intentionally manual and what requires
special attention over time.

<img width="1920" height="1080" alt="image" src="https://github.com/user-attachments/assets/e086451d-e5fe-48d8-bd4f-c63ac52cff3c" />

<img width="1920" height="1079" alt="image" src="https://github.com/user-attachments/assets/9160ed21-6f24-4511-8e8b-94888a4214c0" />

---

### Archinstall

If Arch is not installed yet you can follow the [Arch Linux Installation Guide](https://github.com/danilolucasmd/dotfiles/blob/arch/archinstall.md).

Then:

```bash
sudo pacman -Syu --needed git
git clone -b arch https://github.com/danilolucasmd/dotfiles.git ~/dotfiles
cd ~/dotfiles
chmod +x install.sh
./install.sh
```

Reboot into Hyprland, then run the steps that need you there:

```bash
~/dotfiles/post-install.sh
```

It asks for the NAS password (`nas-setup`), connects Google Drive
(`rclone-gdrive-setup`), logs in to Tailscale and sets Brave's keyboard shortcuts, so sign in to 1Password with the CLI toggle on first
(section 3). What cannot be automated at all is in the "After installation"
lists below.

Two things that are load-bearing:

- **`-b arch`.** The repo's default branch is `omarchy`; a plain `git clone`
  checks that out instead and none of this applies.
- **`~/dotfiles`.** `install.sh` refuses to run anywhere else, and
  `hyprland.lua` and the SDDM theme refer to the path directly.

**It asks for your password once, at the very start, and never again.** sudo's
credential cache expires after five minutes of *not being used*, which on a
twenty-minute install means it lapses in the middle of every long AUR build. So
after that one authentication the script writes a NOPASSWD rule for your user
to `/etc/sudoers.d/99-dotfiles-install`, and removes it again on the way out —
the trap covers `EXIT`, `INT`, `TERM` and `HUP`, and is armed before either rule
is written rather than after, so there is no window where a Ctrl-C leaves one
behind. The file is checked with `visudo -c` before it is installed, because an
invalid file in `/etc/sudoers.d` makes sudo refuse to run at all.

**The one case no trap covers is `SIGKILL`, a power cut, or a reboot mid-run** —
both rules survive that, and the machine then has passwordless sudo until
something removes them. A re-run clears them before writing its own and prints a
warning saying it found them; failing that, `sudo rm -f
/etc/sudoers.d/99-dotfiles-install /etc/polkit-1/rules.d/49-dotfiles-install.rules`
by hand. If an install dies badly, that is the thing to check.

That means that for the length of the install, anything running as you can
become root without a password. It is a real widening, and it is deliberate:
the script already has root, on a machine that has just been installed and has
nothing on it yet. Keeping sudo's timestamp warm with a background `sudo -n`
loop was the previous attempt and is not reliable — one refresh that does not
land ends the loop silently, and the prompts come back with nothing on screen
to explain them.

**sudo is not the only thing that asks.** Several tools here don't run a binary
as root at all — they ask a system daemon to do something over D-Bus, and that
goes through **polkit**, which has its own rules and knows nothing about sudo's
timestamp or the NOPASSWD rule. On a TTY a polkit prompt names itself:

```
==== AUTHENTICATING FOR org.freedesktop.systemd1.manage-units ===
Authentication is required to ...
```

That action id after `====` is the only reliable way to tell the two apart. So
the script writes the matching polkit rule,
`/etc/polkit-1/rules.d/49-dotfiles-install.rules`, allowing this user's actions
for the length of the run, and the same trap removes it. It is the safer half
of the pair: a rule that returns nothing falls through to the next file, so it
can only ever add permission, and a broken rules file is logged and skipped
rather than bricking authorization the way a broken sudoers file does. It is
written after the Wayland package batch rather than at the top, because
`/etc/polkit-1/rules.d` is created by the `polkit` package and a hand-made copy
of that directory is one polkitd declines to read.

**`makepkg --noconfirm` is narrower than it reads.** The man page scopes it to
confirmation "when resolving dependencies" — the install that `-i` performs
afterwards is a separate `pacman -U` that makepkg drives itself, and that is
where a `[Y/n]` and a password prompt appeared in the middle of the Limine
builds, inside what looks from the script like one command that already has
`--noconfirm` on it. So the two hand-rolled builds — `yay` and the vendored-
Gradle Limine pair — now build with `makepkg -s` and install with an explicit
`sudo pacman -U --noconfirm --needed`, against the exact paths
`makepkg --packagelist` reports rather than a `*.pkg.tar.zst` glob that would
also match leftovers from an earlier build.

**`mkinitcpio` is not `mkinitcpio` on this machine.** `limine-mkinitcpio-hook`
installs `/usr/local/bin/mkinitcpio`, a wrapper that runs the real one and then
asks `Would you like to run 'limine-mkinitcpio' now? [Y/n]` for any `-P`. It is
a bare `read` with no test for whether anything is there to answer, and
`/usr/local/bin` comes first in sudo's `secure_path`, so the install stopped
dead on it. The script calls `/usr/bin/mkinitcpio -P` by absolute path. Nothing
is lost: the wrapper's `limine-mkinitcpio` would run before
`/etc/limine-entry-tool.conf` is written, building entries from a command line
the script has not composed yet, and the `limine-update` a few lines later does
the same work in the right order.

Nothing else in the script prompts either: `chsh` goes through sudo rather than
asking PAM for the password a second time, and `yay` is called with
`--answerdiff=None --answerclean=None` because `--noconfirm` does not cover
those two questions.

`install.sh` is safe to re-run, and **it never stops to ask you anything.**
Steps that can fail on their own — an AUR package that stopped building, a
package that has not landed in the repos yet, a clone that timed out — are
skipped, recorded, and printed as a list at the end. This used to be a `[Y/n]`
prompt per casualty; the answer was always yes, and the question was always
asked at the moment nobody was watching the screen. Re-running retries every
skipped step, which is usually all a broken AUR build needs.

What replaced the prompt is a guard in front of anything that *depends* on a
step: the AUR loop checks for `yay`, the herdr integration checks for `herdr`,
the Rust toolchain checks that `rustup` landed. A missing package skips its
dependants once, with a reason in the list, rather than failing again once per
dependant. The handful of steps that genuinely cannot be survived — the first
`pacman -Syu`, `stow`, Hyprland missing at the end — are still fatal.

Package installs are batched into one `pacman` transaction, and a batch is
all-or-nothing — so a failed batch is retried one package at a time, and what
lands in the list is the single package that is actually broken rather than the
whole batch.

---

## 1. Files: yazi Everywhere

Fully automated by `install.sh`, nothing to do by hand. yazi is the only file
manager; Nautilus is not installed. Everything that used to hand you to it
lands in yazi instead:

- **A folder opened from any app** (`xdg-open`, Brave's "Open folder"):
  `yazi-folder.desktop` (the `yazi` package) is the `inode/directory` handler
  and opens yazi in a ghostty window.
- **"Show in folder"** (Brave's downloads, OrcaSlicer after an export): apps
  call the `org.freedesktop.FileManager1` D-Bus interface, which
  `yazi-filemanager1` (`scripts/`) answers by opening yazi with the file
  highlighted. `dbus/README.md` has the activation entry and a command to test
  it.
- **Open and Save dialogs**: the yazi picker, through the desktop portal (see
  `portal/` and the notes in section 16). `GTK_USE_PORTAL=1` in `hyprland.lua`
  sends GTK 3 apps such as OrcaSlicer there too.
- **A phone**: <kbd>g</kbd> <kbd>p</kbd> in yazi mounts it over MTP (gvfs-mtp)
  if it is plugged in and goes there. Unlock it and pick "File transfer" first.
- **Trimming a video**: <kbd>T</kbd> on a video opens it in
  [vtrim](https://github.com/danilolucasmd/vtrim), the vim-style trimmer from
  section 12; Enter still plays it in mpv, and vtrim is also in the open-with
  menu (<kbd>O</kbd>). Its settings and keybindings are the `vtrim` stow
  package (`~/.config/vtrim/config.toml`).

The few apps that still draw GTK's own dialog get its sidebar bookmarks and
settings from the `gtk` stow package: `~/.config/gtk-3.0/bookmarks` is a stow
symlink, and `gtk/dconf.ini` is loaded with `dconf load /` (hidden files shown,
newest first). `gtk/README.md` has the details.

---

## 2. Brave Browser Settings

Most of Brave is set up by `install.sh` through enterprise policy, which copies
`brave/managed.json` and `brave/recommended.json` into
`/etc/brave/policies/{managed,recommended}/dotfiles.json`. `brave/` is not a
stow package: its profile files are signed per machine, so policy is the only
part of Brave that a repo can hold.

`managed.json` is enforced and shows as greyed out in Settings:

- Everything Brave bundles is switched off: Rewards, Wallet, VPN, Leo, News,
  Talk, Playlist, Speedreader, the Wayback Machine prompt, Tor windows, its
  usage pings and web discovery, and the built-in password manager and card
  autofill (1Password does both). Bookmarks are off too: the bar is hidden and
  the star and editing are locked out.
- 1Password, Dark Reader and YouTube Row Fixer are installed automatically
  and cannot be removed. Their own settings live in browser storage, not here.
- Spellcheck runs in English and Portuguese (Brazil).
- Notifications are allowed for Calendar, Claude and WhatsApp, and
  blocked for Netflix and YouTube.

`recommended.json` only sets defaults that Settings can still change: Google as
the search engine.

`brave://policy` lists what is in force and flags anything it rejected. After
editing either file, copy it again and press "Reload policies" there.

Keyboard shortcuts have no policy, but `post-install.sh` patches them into
the profile from `brave/shortcuts.json`, which lists the ones changed from
Brave's defaults. It needs Brave to have run once and to be closed, so the
script asks you to open and quit Brave first when it has not. Re-run it after
editing `shortcuts.json`.
Today it frees Ctrl+T (removed from "New tab") so the key reaches pages and
Vimode maps it to its `open -t` prompt. Only the shortcuts Chromium reserves
(Ctrl+T, Ctrl+W, Ctrl+N, Ctrl+Tab and a few more) need this; any other, like
Ctrl+L for Vimode's URL editor, reaches the page first and Vimode takes it.

Keyboard navigation is Vimode, our own extension, in its own repo at
`~/Code/vimode`. Vim-style keys (scrolling, history, the tab commands) with
modes that work like Vimium's: normal mode runs the keymap, and focusing a
text field or pressing `i` switches to insert mode until Escape. A
status bar runs along the bottom of every page, grey in
normal mode and green with "-- INSERT --" in insert mode, with the URL on the
right (green for https, blue for a hovered link) and any half-typed key
sequence after it. It overlays the bottom 20px, clicks pass through, it hides
in fullscreen, and it stays off WhatsApp, whose web app is all typing. `:`
opens a command line in the bar, listing every command with
its keys and narrowing the list as you type, and `?` shows every mapped key,
grouped, as Vimium's help does. `/` searches the page from a prompt in the
same bar, highlighting every match as you type, and `n`/`N` step through
them. `o` and `O` open a URL or search, here or in a new tab, with bookmarks
and history listed as you type.

Its keymap is `vimode/vimoderc`, in Vimium's `map` syntax, and it is the
whole keymap: nothing is built in, so a key does something only if a line
there maps it. Link hints work as in Vimium (`f`, `F`, `<a-f>`, `yf`), across
every frame; their characters are `set linkHintCharacters` in `vimoderc`, and
they keep Vimode's default look (an imported `style.css` could restyle them).

Like Vimium's settings, the file is imported rather than read live: an
extension cannot read files on disk by itself, and the alternative (a native
messaging host watching them) was a per-machine install that did not travel
well to a work computer. So after editing it, import it again with
`:importConfig`, which opens a file picker and lists any line it skipped.
There is no settings page: `:reloadExtension` reloads the extension's code.

Setup on a new machine, once the repo is cloned:

1. Nothing to do for the extension itself: `brave/managed.json` force-installs
   it from the Chrome Web Store, alongside 1Password. To work on it, load
   `~/Code/vimode` unpacked as well (`brave://extensions`, Developer mode on,
   "Load unpacked"); that copy has its own id, so disable one of the two
   while the other is in use.
2. On any web page, type `:importConfig` and pick `vimode/vimoderc`. Until
   then Vimode runs its own defaults, Vimium's keys, which differ from these
   (tabs on `H`/`L` here, history there).

Vimium's old exported settings are still in `vimium/`.

---

## 3. 1Password

After installation:

- Open 1Password
- Sign in
- Enable SSH agent
- Settings > Developer > enable **Integrate with 1Password CLI**

`install.sh` installs the `op` CLI (`1password-cli`) alongside the app. The CLI
has no account of its own: with that toggle on, it borrows the app's session and
asks the app to approve each new terminal, so there is no `op signin` and no
token to store. Without the toggle, every `op` command fails with "no account
found".

That toggle, like the SSH agent one, lives in the app's
`~/.config/1Password/settings/settings.json`, which the app rewrites as it runs.
It is not stowed for the same reason `snapshots/` is not: the app would be
writing into git.

`install.sh` imports 1Password's code-signing key before the AUR run, because
the `1password` and `1password-cli` PKGBUILDs pin the same `validpgpkeys` and
`makepkg --noconfirm` cannot answer the import prompt on its own.

Note the ordering: the SSH agent is not available until you have signed in, so
everything `install.sh` clones is cloned over HTTPS.

### Google Drive (rclone)

After signing in to 1Password with the CLI toggle on:

- Run `post-install.sh` (or `rclone-gdrive-setup` on its own) and log in to
  Google in the browser it opens

That creates rclone's `gdrive` remote. It authenticates with our own OAuth
client, a Desktop app client in the Google Cloud project "rclone", rather than
rclone's shared client_id, which Google is retiring and which logs a warning on
every run until then. The client ID and secret are kept in 1Password as the API
Credential "rclone Google Drive" and read with `op read`, so neither they nor
`~/.config/rclone/rclone.conf` (which also holds the login token) ever enter
this repo.

Google shows an "unverified app" warning at the login: the client is personal
and was never submitted for verification. Continue through **Advanced**. The
project is published to production on purpose; a project left in Testing
expires its logins every 7 days.

The script is safe to re-run. On a machine that already has the remote it
updates the credentials and logs in again, which is also how to rotate the
client secret.

---

## 4. Proton VPN

After installation:

- Open the Proton VPN app and sign in
- `install.sh` enables NetworkManager and masks `systemd-networkd`;
  the app cannot connect if `systemd-networkd` is running instead

### Tailscale

`install.sh` installs `tailscale` and enables `tailscaled`, and `post-install.sh`
joins the tailnet with `sudo tailscale up --operator=$USER --ssh`, which prints a
login URL to open in the browser. Being the operator means `tailscale up`, `down` and
`set` work without sudo from then on. `--ssh` turns on Tailscale SSH, which is
how Termux on the phone reaches herdr here: `tailscaled` answers SSH on the
tailnet only, `sshd` stays disabled and there is no key in `authorized_keys`, so
`ssh danilolucasmd@danilo-pc` and then `herdr` is all it takes. On a node that is
already logged in the step skips the login and only reapplies those two settings.

The tray icon (the nine dots) is `tailscale systray`, started from the autostart
block in `hyprland.lua`. It comes with the `tailscale` package and is how to
connect, disconnect or pick an exit node without a terminal; its toggles work
because of the operator setting above.

It runs alongside Proton VPN without either taking the other's default route:
`tailscale0` only carries the tailnet's `100.64.0.0/10` addresses and whatever
routes the tailnet advertises. DNS is the one place they meet. NetworkManager
writes `/etc/resolv.conf` itself here (`dns=default`, not systemd-resolved), so
MagicDNS runs in Tailscale's "direct" mode and rewrites that file, putting it
back whenever NetworkManager overwrites it on a reconnect.

---

## 5. Status Bar

The bar is [quickshell](https://quickshell.org) (`quickshell/.config/quickshell`),
launched by `hl.exec_cmd("qs")` in the `hyprland.start` handler in `hyprland.lua`.

It replaced waybar, which has since been deleted from the repo along with its
config and its stow entry. Every module that was a polling shell script under
waybar is now native — workspaces, keyboard layout, media, volume, bluetooth,
network, battery, tray and the notification badge read Hyprland / PipeWire /
BlueZ / NetworkManager / UPower / MPRIS directly — so the polling loops, the
Hyprland event daemon and every `pkill -RTMIN+N waybar` signal are gone with
it.

`playerctl` and `upower` are installed explicitly for this reason: they used to
arrive as waybar dependencies, and the media keys and the battery module need
them regardless. `power-profiles-daemon` is there for the battery panel's
profile switch — quickshell talks to it over D-Bus, and the panel hides that
section entirely when the daemon is not running.

Nine jobs still want a script in `quickshell/.config/quickshell/scripts/`,
because no service exposes them: weather, package updates, screen-recording
state, coding-agent usage, network counters, system counters,
backlight-to-monitor discovery, the battery facts UPower does not carry, and
matching a notification against the window list to find the app that sent it.
`updates.sh` shells out to `checkupdates`, which is why `pacman-contrib` is in
the package list.

The centre group is the weather and the clock, with four more things anchored
to its edges rather than laid out in it: the reminder alarm clock and then the
night light glyph on the left, the keep-awake mug, the recording dot, the
red muted-mic glyph and the audio recorder's wave on the right. The dot is the
screen recorder and the three-bar wave the audio recorder, which records the
microphone on the left channel and what the computer plays on the right, into
a stereo mp3 in `~/Music/Recordings`, for meetings bound for a transcriber that
can then label each line as yours or theirs (headphones required, or the mic
picks up the call too). `super+U` (or the
launcher, or a click on the wave) opens its panel, where a live input graph
doubles as a mic check and Enter starts or stops the recording and closes the
panel; stopping notifies with the path, like the screen recorder. Each has its
own slot, so a centre hover reveals both while idle. The wave follows PipeWire's peak meters on
the default output and input, and hovering it while live opens a card with the
last six seconds as a waveform, the elapsed time and a stop button. When an app
starts capturing the microphone and keeps it for three seconds, which is what
joining a call looks like, a "Call detected" notification offers to record it and stays up until answered;
it asks once per call and never while a recording is already running. When every
capture closes and stays closed for ten seconds while a recording runs, a "Call
ended" notification offers to stop it, also sticky. It goes by
app, not window title, so any Brave tab that takes the mic counts as a call. The mic glyph shows only while every input is
muted, which is what the mute key does (it mutes all of them, since apps like
Discord pick their own input), and clicking it unmutes. A fullscreen window
hides the bar, so while one is up a red badge with the same glyph appears in
that screen's bottom-right corner on the overlay layer (`MicMutedBadge.qml`).
All but the mug come and go mid-session, and anchoring is what keeps
the clock from sliding sideways when they do; the mug is always there, and is
what the dot anchors to. On the left the reminder glyph takes the slot against
the weather and pushes the night light outboard of it, so the pair grow leftward
away from the clock — one of the two has to move when the other appears, and it
may as well be the one that is only ever on screen after dark.

The right cluster is split in two. Media, keyboard layout, volume, network,
bluetooth, battery, display, performance, agent usage, updates and
notifications are always on screen; only the tray folds away behind a chevron that
stays the leftmost thing in the cluster. Clicking it slides them out rightward
from the chevron, with a hairline marking where they end and the always-visible
modules begin; those never shift.

Moving the pointer off the bar folds them away after a second, and coming
back restarts that countdown — a hand on its way to a tray icon dips off the bar
constantly. An open tray menu holds them regardless, since reaching one means
leaving the bar.

`super+X` does what the chevron does, through `qs ipc call extras toggle`.
Opened that way they stay out until it is pressed again, because the countdown
only starts when the pointer leaves the bar and a keybind never put it there.

The network module is one glyph — an Ethernet port, or the Wi-Fi wedge at the
strength it is seeing, with Ethernet winning when both links are up. Clicking it
(or `super+shift+W`) opens a panel with both links, whatever the active one is
doing right now — ping, packet loss, throughput, since-boot totals, address,
gateway, resolvers — and the Wi-Fi networks in range, saved ones first. Joining
one that is not saved prompts for the password in the panel and reports a
refusal there. Everything but the counters comes from NetworkManager over D-Bus;
`network-stats.sh` reads `/proc/net/dev`, `ip route` and a three-packet ping,
and only runs while the panel is open.

`s` runs a speed test, which is the one thing on that panel that has to be
asked for: the counters describe traffic that is already happening, so an idle
link reads as zero whether it is a gigabit or a dead socket, and finding out
otherwise means saturating it. `speedtest.sh` measures latency and jitter, then
download, then upload, against Cloudflare's `speed.cloudflare.com` — the same
endpoint the browser tests use, reached over whatever path everything else
takes, and needing no package beyond the `curl` and `jq` already here. Each
phase runs several connections at once and sums their rates, because one TCP
stream reports its own ceiling rather than the link's on anything much past
100 Mbit. The phases are six seconds each, so a run costs twelve seconds of
saturated link — `s` again cancels it, and closing the panel does too. The
script prints a line of JSON per phase rather than one at the end, which is
what fills the download figure in while the upload is still being measured.
The panel also names the Cloudflare edge that answered, since a test served
from another continent explains a figure that would otherwise look like a
fault, and it reports a refusal as one: the endpoint rate limits a run that
comes too soon after the last, and a rejection body arrives fast enough to
otherwise read as a very slow link.

The bluetooth module is one glyph too, in three shapes: the adapter off, the
adapter on with nothing connected, and something connected. It stays the same
colour in all three — the shape already says which, and a glyph that also
changed weight made the module flicker every time the earbuds went back in
their case. Clicking it (or `super+B`) opens a panel with the adapter's
switch, what BlueZ holds pairing keys for, and what is in range; right-clicking
flips the adapter without opening anything. Rows carry the device's own icon —
BlueZ derives one from the device class, so a headset does not look like a
mouse — with its state and, where the device reports one, its battery. Enter on
a row is the one obvious thing: drop it if it is up, bring it up if BlueZ has
its keys, pair it if it does not. `f` forgets, `b` flips the adapter, `s` stops
and starts the sweep.

Discovery runs only while the panel is open, and `s` stops it inside that:
sweeping takes the radio off the air to hop channels, which an A2DP stream
sharing that radio can be heard doing. Pairing goes through BlueZ directly and
works for devices that need no confirmation, which is most audio and most mice.
Quickshell registers no `org.bluez.Agent1`, so a device that wants a passkey
confirmed has nobody to confirm it; the panel says so and points at
`bluetoothctl pair` rather than leaving the row looking unchanged.

One thing the module does not take from Quickshell's BlueZ client, because it
cannot be trusted after a resume, is whether the adapter is powered. The
adapter here is a USB dongle: waking from suspend re-enumerates it, bluetoothd
drops `/org/bluez/hci0` and publishes it again, and the `PropertiesChanged` that
follows a few milliseconds later arrives before Quickshell has finished
subscribing to the new object — so it is delivered to nobody, and the bar and
the panel go on reporting a Bluetooth that is off while music plays through it.
`bluetooth-powered.sh` asks BlueZ directly, and the state writes the answer back
into the adapter when the two disagree. It runs when the adapter is replaced —
a burst of checks, since the dongle needs a few seconds to finish coming up —
and once more each time the panel is opened.

The script reads two properties, not one, and the second is what makes the
repair land. That missed signal carried `Powered` and `PowerState` together, so
both go stale together: Quickshell is left believing the adapter is powered off
*and* still `off-enabling`, a full second after BlueZ has settled it to `on`.
An adapter that looks mid-transition is one the state deliberately will not
write to — the switch is left alone rather than bounced a second time on a
double click — so the first version of this repair asked BlueZ the right
question every two seconds and then declined to act on the answer, forever.
Reading `PowerState` too means the mid-transition test is BlueZ's own answer
rather than the stale copy, and the two properties are believed or discarded as
a pair. A reading is discarded whenever the adapter has moved since it was
asked for, so a burst still in flight cannot undo a switch the user has just
flipped; the repair's own write is the one move that does not count, since it
lands on exactly what the reading said.

Until this panel existed, clicking the module opened buds-tui in a terminal —
reasonable while the only Bluetooth device here was one pair of earbuds, which
connect themselves the moment they leave the case. It stopped being reasonable
the moment anything else needed connecting. `buds` is still installed and still
the only thing that knows per-bud battery and ANC mode; it is a terminal
command again rather than something the bar launches.

The battery module is the charge glyph and the percentage, and clicking it (or
`super+shift+B`) opens a panel that says what the percentage is a percentage
*of*. This machine has two packs that wear at different rates, so each gets its
own meter and, under it, six readings: charge in watt-hours, health, cycle
count, capacity against the design figure, cell voltage, and what that pack in
particular is drawing or taking. The pair explains itself that way — the SMP
pack has done 1738 cycles and holds 17.5 of its 24 Wh, the LGC 89 cycles and
13.2 of 23.9 — which is the difference between "the battery is old" and knowing
which one to replace.

UPower carries about half of that. Percentage, health, change rate and the time
estimates come from it; the cycle count, the watt-hour figures, the voltage and
the charge threshold exist only in `/sys/class/power_supply`, so
`battery-info.sh` reads them and prints a line of JSON per pack. It polls every
three seconds with the panel open and every minute with it closed, since the
cycle count and the threshold move on the order of days. Firmware that reports
charge in µAh rather than energy in µWh is converted against the pack's design
voltage, so the panel has one unit to print.

The panel's slider sets the charge threshold: the percentage the firmware stops
charging at, from 20% to 100%, defaulting to 80%. A lithium pack ages fastest
across the top of its charge, and a laptop that lives on the cable spends all
day there; giving up the last fifth costs an hour of runtime and is the single
thing on this panel that changes how fast the packs wear out. The chosen figure
is written to every pack that has the attribute, and saved to
`$XDG_STATE_HOME/quickshell/charge-limit.json` so a reboot that clears the EC
does not quietly stop applying it. Where the limit is under 100% the meter
above carries a mark at it, which is what explains a machine that reads 80% on
the cable and never moves.

`charge_control_end_threshold` is root-owned, so `install.sh` drops
`/etc/udev/rules.d/99-charge-threshold.rules` to hand `wheel` write access to
it at every plug and unplug. Without the rule the panel still shows the
threshold and can still set it — `charge-limit.sh` falls back to one `pkexec`
for the whole gesture — but every move of the slider is a password prompt, and
the saved figure is not re-applied at login, since a shell that opened a polkit
dialog at every boot would be worse than one that left the setting alone.

The performance module is also one glyph, and it carries no number at all: it
is white while nothing is wrong, amber when a subsystem is saturated or warm,
red when something is hot or a filesystem is nearly full. Load can raise it to
amber but never to red, because a pegged processor is a compile rather than a
fault. Clicking it (or `super+P`) opens a panel with a meter each for
processor, graphics, memory and the root filesystem's disk, and under each the
readings a meter cannot carry — clock, temperature, load average, power draw,
VRAM, PCIe link, the memory sticks (generation, speed, layout, maker and
rank, in amber if the board runs them below their rating), cache, swap and the
traffic through it, the kernel's memory stall figure, and the drive's read and
write rates. The CPU meter has a strip of one bar per core beneath it, which is
the only thing on the panel that catches a single-threaded job pinning one core
of six: that reads as 17% on the aggregate and as one full column on the strip.

There is deliberately no process list — what is running is a question btop
already answers, and this panel is for the one a glance can answer. It is not
btop's replacement so much as the reason to open btop less often.

`system-stats.sh` is what gathers it: `/proc/stat`, `/proc/meminfo`,
`/proc/diskstats`, `/proc/loadavg`, the hwmon sensors, the SMBIOS memory
table udev exports unprivileged, and one `nvidia-smi`, in
about 70ms. No `lm_sensors` dependency — the temperatures are read straight out
of `/sys/class/hwmon`, found by the name each driver registers rather than by a
`hwmonN` path, since that numbering is not stable across boots. The counters in
`/proc` are cumulative since boot, so every percentage and rate on the panel is
a difference between two readings, worked out in the shell the way the network
panel does it rather than by sleeping inside the script. It samples every five
seconds with the panel closed, which is what the bar glyph needs, and every
second while it is open.

`d` runs a disk speed test, which is the one thing on that panel that has to be
asked for, for the same reason the network panel's is: the read and write rates
above it are what the drive happens to be carrying, which on an idle desktop is
nothing whatever the drive is worth, and `busy` is a share of an interval rather
than a speed. `disktest.sh` writes 2 GiB and reads it back, four `dd` streams at
a time — one stream is a single thread at queue depth 1, and an NVMe answers a
single outstanding request with a fraction of the parallelism it has, so one
`dd` reports about 1000 MB/s here where four report 1500 writing and 1800
reading.
The phases run in four passes rather than one long transfer, which is what moves
the progress bar and revises the running figure on the way through.

Two things have to be got right or the number is fiction. The data written is
incompressible, generated once from `/dev/urandom` into `/dev/shm` and then
written from memory — zeros would measure the `compress=zstd` mount option, and
generating the random data inside the write phase would measure `/dev/urandom`,
which manages about 430 MB/s. And the test directory gets `chattr +C`, because
btrfs will not serve `O_DIRECT` on a compressed inode: it falls back to the page
cache, and a read phase served from the page cache reports how fast memory is.
The files are removed and recreated each run so the attribute is inherited, and
removed again at the end.

The test writes into the cache directory, which is the one place the session
owns that is on a real filesystem — not `/tmp`, which is tmpfs here and would be
measuring RAM. So the panel names the drive and mount it actually landed on
beside the figures: on a machine where the cache and the root filesystem are on
different drives, that row is the number's explanation rather than a fault.
There is no random-IOPS figure, deliberately: measuring one honestly needs a
queue depth `dd` cannot produce — forking a process per 4 KiB read times the
fork, not the drive — and `fio` is a package nothing else here needs.

One gap worth knowing about: **this board's fan speeds are not readable.** The
B550M AORUS ELITE's Super I/O chip sits behind an ACPI resource conflict, so no
hwmon driver binds to it, and the `gigabyte_wmi` driver that does load only
reports temperatures. Only the GPU fan (read from `nvidia-smi`) has a
number. CPU and case fans would need the out-of-tree `it87-dkms` and
`acpi_enforce_resources=lax`, neither of which is installed. (The Z370M AORUS
this machine ran on before had the same problem, with an IT8686E.)

The display module is the one thing in the bar that is about the screen it is
drawn on rather than about the machine, so each screen's bar gets its own: the
wheel over the glyph dims that monitor, and clicking it opens the display panel
already pointed at it. `super+D` opens the same panel on the focused monitor,
having no screen of its own to name.

The panel carries brightness, refresh rate, scale and rotation, with tabs across
the top when more than one monitor is plugged in. Brightness is `brightnessctl`
on the same `-e4 -n2` curve the `XF86MonBrightness` keys use, so the slider and
the keys are the same percentage rather than two scales for one backlight; the
level itself is read straight out of sysfs, which delivers a change
notification, so the keys move the slider with nothing polling for it.
`backlights.sh` is what pairs a backlight with a screen — `brightnessctl -l`
names the devices but not which monitor they light, and sysfs hangs each one off
its connector's own node. A monitor with no backlight, which is every external
one without DDC/CI, gets no slider and says so.

The other three come from `hyprctl monitors -j`, which carries the transform,
the refresh rate and the mode list that Quickshell's own `Hyprland.monitors`
leaves empty. Rates are collapsed to the nearest whole hertz — 119.88, 119.98
and 120.00 are one button — and a scale that would not divide the mode into
whole logical pixels is greyed out rather than offered and refused. All three go
out as an `hl.monitor` rule through `hyprctl eval` and are therefore runtime only: a
`hyprctl reload` or the next login puts `hyprland.lua`'s `hl.monitor` rules back
in charge, which the panel's footer says outright. Those lines say `highrr`, so
a monitor comes up at the fastest mode it offers rather than the one it
advertises — the VG279QR advertises 60Hz and does 144. That one is the exception
and is pinned to 120 by name: at 144 it does not come back from suspend.

The agent module is the percentage of the current rate-limit window a coding
agent has burned, beside that agent's own glyph. Clicking it (or `super+A`)
opens a panel headed by that agent's actual mark — `quickshell/.config/quickshell/assets/claude.svg`
is the one Anthropic ships in `@anthropic-ai/sdk`, copied rather than redrawn,
and an agent with no logo falls back to its bar glyph. Below it, three sections,
in the order the questions get asked. **Limits**
is one meter per window the agent reports — a session window and a weekly one
for Claude Code, plus a per-model weekly window on the plans that have them —
each marked with how much of the window has *elapsed*, so the gap between the
fill and the mark is whether you are spending faster than it refills, and
annotated with where that rate lands at reset. **Tokens by day** is the last
seven days as a bar each, weekday-labelled and today emphasised, with the
seven-day total on the heading. **Tokens by model** is the same seven days split
the other way, which is where a habit shows that the daily totals hide: an
expensive model left selected for work that did not need it.

Both token sections count in tokens or in dollars, and `d` — or a click anywhere
on either heading — swaps between them; the headings say which, and the panel is
back on tokens the next time it opens. It is one column rather than two because
the card is 360px wide and a bar squeezed between a count and a price is a bar
with nothing left to say. The value column is sized to the wider unit either
way, so a press moves nothing but the text: sized to its own content, every bar
would grow or shrink on each toggle, which reads as the data having changed.

Tokens are the default because they are what the agent actually reports; the
price is a list price laid over the same reading, offered because a token is not
a unit anyone has intuition for and a dollar is. It is not a bill — a
subscription is a flat monthly fee and does not itemise — so it reads as the
worth of the week rather than as money owed, and it is the only way to weigh
Opus against Haiku, or today against Tuesday, in one number. The rates live in
`scripts/agents/claude-code.sh` and are per model,
with cache tokens priced as multiples of the input rate rather than listed
separately: every model charges 1.25x input for a 5-minute cache write, 2x for a
1-hour one and 0.1x for a read. That distinction is the whole of the arithmetic
— Claude Code is over 90% cache reads on a normal session, so pricing them at
the plain input rate would overstate the week by nearly ten times. Fast mode is
double, which `usage.speed` records per message. A model the table has not heard
of falls back to its family's current rate rather than to zero, since a model
released after the table was written is likelier to be priced like the rest of
its family than to be free.

The two token sections exist because a percentage cannot be compared against
yesterday — Anthropic reports a share of an allowance it does not publish, so
"71% of the session window" is not a quantity. Token counts are, and Claude Code
already writes every one of them to `~/.claude/projects/**/*.jsonl`. That is
300 MB here, and a full pass over the last eight days of it takes 1.2 seconds,
which is far too slow to sit on a 15-second refresh — so the parse is
incremental, keyed on each transcript's inode and size, and a steady-state run
touches only the file the live session is appending to (0.13s). Rows are
deduplicated by message id, which is not a nicety: resuming or compacting a
session copies its history into the new transcript, and the 7218 rows across
eight days here are only 3826 distinct messages. Summing the files as they lie
overstates every figure by nearly half. The whole thing runs only while the
panel is open.

The parsed rows are a cache, and the price of each one is baked into it, so the
store carries a schema stamp that includes a checksum of the price table: edit a
rate and the next run throws the store away and reparses. It costs one 1.2s
pass, and the alternative is a week of the panel drawing yesterday's prices.

Nothing in the panel is written against Claude Code. `scripts/agents/` holds one
script per agent, each answering a cheap `limits` and an expensive `tokens`
verb, and `agent-usage.sh` and `agent-tokens.sh` run every executable in there
and merge what comes back — so a second agent is a file dropped in that
directory and nothing else, and the panel grows a tab for it on the next tick.
Left and right walk the tabs, and the bar follows the tab you left open. Claude
Code is simply the only agent installed here. `scripts/agents/README.md` is the
contract.

The weather module is a glyph and a temperature, and clicking it opens the
conditions in full: what it feels like, humidity, wind with the compass point
spelled out, and a row each for the next three days — weekday, sky, high and
low. Three days rather than the sixteen Open-Meteo will hand over, because the
question a bar module gets asked is whether this week needs a jacket, and a
scrolling list is one nobody reads past the top of.

The header is also where the location is set. By default the reading follows the
machine: `weather-place.sh` turns the IP into coordinates through `ipwho.is` and
those into a neighbourhood and city through OpenStreetMap's Nominatim, cached
for an hour, and a small pin beside the name says that is what happened. Both
services are keyless, as Open-Meteo is, so the whole module needs no account
anywhere. Clicking the name opens an address box over it; anything Nominatim
recognises works, and the resolved point is written to
`~/.local/state/quickshell/weather-location.json` so it survives a relogin. The
pin is then replaced by a clear button that hands the reading back to the
machine.

The location used to be hardcoded to Pinheiros, with a comment explaining that
geolocating by IP reports the Proton VPN exit node rather than São Paulo. That
is still true, and it is now the reason the address box exists rather than the
reason there is no auto-detection: an IP lookup can do nothing about a VPN, and
a laptop that is somewhere else this week can do nothing with a coordinate pair
compiled into a script. The forecast cache holds the finished reading rather
than the raw response, so a stale one keeps the place name it was actually taken
at instead of relabelling old numbers with a new address.

The night light is one of two things in the bar with no panel and no keybind:
it is a blue-light filter, warming the screen to 4000K, and it is turned on by
name from the launcher and off again by clicking the glyph that turning it on
puts beside the weather. Nothing sits idle waiting for it. `hyprsunset` ships a
systemd user unit that would run all session and be told to go neutral while the
filter is off, but the filter *is* the process — the warm ramp lives on the
`wlr-gamma-control` object hyprsunset holds, and the compositor gives every
output its own ramp back the instant that client disconnects. So quickshell runs
it only while the filter is on, and "is the night light on" has one answer
instead of two that can disagree: a hyprsunset that died, or never started,
takes the glyph with it rather than leaving it lit over an untinted screen. The
cost is that reloading the shell turns the filter off, which is a thing that
happens while editing quickshell rather than while using it.

The glyph is a setting sun rather than the moon the desktop convention would
use, because the weather module two places along already draws a moon for a
clear night.

Keep awake is the other one with no panel: the coffee mug between the clock and
the recording dot. It fills as well as changes colour — an outlined dim cup
while the machine is free to lock and suspend, a filled yellow one while it is
not — and the two glyphs are the same drawing at the same ink box, so nothing
beside it moves when the state flips. It is drawn a notch smaller than every
other icon on the bar, at 14px rather than 16: the cup stands on a thin saucer
line, which puts its ink weight above the middle of the box it is centred in,
and at 16 it read as sitting high against the digits next to it. The gap it
leaves to the date is pulled back to match the gap between the temperature and
the date on the other side of the clock. Clicking it toggles, and so does its
launcher entry, which is the way in it was asked for — it has no keybind
either.

What it holds while it is on is a single logind inhibitor lock,
`systemd-inhibit --what=idle` wrapped around a command that never finishes.
hypridle watches logind's `BlockInhibited` property and skips every listener it
has while an idle lock is held, so one lock is the whole policy: no `hyprlock`
at 900s, no `dpms off` at 930s, and no idle suspend at 1200s either, since that
suspend is something hypridle asks for rather than something logind does on its
own. Nothing in `hypridle.conf` knows the toggle exists.

The lock is `--what=idle` and not `idle:sleep` on purpose. Closing the lid with
no external monitor still suspends on battery: that is a laptop going into a
bag, not a machine going idle, and blocking it would leave the thing running
warm in there because of a toggle flipped hours earlier for a download. Keep
awake stops the machine deciding to sleep on its own; asking it to sleep still
works. The state lives in the process the same way the night light's does —
`systemd-inhibit` dying takes the mug's colour with it rather than leaving it
lit over a machine that is free to lock again — and reloading the shell drops
the lock for the same reason it turns the filter off.

The emoji picker is a panel with no bar module at all: `super+E` is the only
thing that opens it, and it has nothing to say while it is closed. It is laid
out the way every emoji keyboard is — "Frequently Used" first, then the eight
standard categories under their headings, in CLDR order. Typing filters on the
CLDR search keywords as well as the names, so
`lol` finds 😂 and `hi` finds 👋, neither of which says so in its name; the
arrows walk the grid and Return picks. Choosing one copies it, closes the panel
and pastes it into whatever had focus, which is section 14 below.

`super+E` used to open walker on elephant's `symbols` provider, and ordering is
why it stopped. That provider sorts by name, so an empty query opened on "1st
place medal", "abacus", "accordion" — the emoji nobody wants next to the ones
everybody does, with no shape to the list at all. elephant had no ordering knob
to turn, and walker's list was flat and could not have carried the headings even
if it had. The picker outlived both of them; what did not survive is the rest of
that provider, the arrows and the maths and the currency signs, which went when
walker did (section 14). They were never emoji and never belonged in this grid,
and nothing has asked for them back.

The dataset is generated rather than written: `scripts/gen-emoji-data.py` builds
`quickshell/.config/quickshell/data/emoji.json` from Unicode's `emoji-test.txt`
(the emoji themselves, already in CLDR order) and CLDR's `annotations/en.xml`
(the search keywords), and drops anything the emoji font fontconfig resolves has
no glyph for, so nothing in the grid can render as a blank box. Skin-tone
variants are left out for the same reason macOS hides them behind a long press:
they would triple the list and bury the base glyph. The JSON is checked in, so a
fresh machine needs no network for it; the script is checked in so it can be
rebuilt when Unicode ships a release or the font is swapped. The 1500-odd
entries are parsed on the first open of a session rather than at login, and the
"Frequently Used" tally lives in `~/.local/state/quickshell/emoji-usage.json`.

The wallpaper picker is the one panel here that is not a card. It covers the
screen, because a wallpaper cannot be judged in a 360px box: the selection is
drawn full size, exactly as it will look, with a strip of the whole collection
floating over the bottom of it. The arrows walk the strip, and so do `h` and `l`
— there is no search field here, so a bare letter is free to mean that — and it
scrolls past a fixed point in the middle rather than marching a highlight to the
edge; Return sets what is under it and Escape leaves with nothing changed, since
browsing only ever changes the preview. Each step crossfades, which is two image
layers rather than one: the next wallpaper is decoded into whichever layer is not
being shown and only comes forward once it is ready, so the one it replaces stays
on screen underneath for the whole fade. A single layer faded in on `Ready` has
nothing to draw for the length of a 2560px JPEG decode, and what shows through
the gap is the wallpaper you already have — the picker flashed it between every
pair of candidates until this was two layers. It opens on the wallpaper that is
already up, so the first frame is indistinguishable from the desktop it just
covered, and the name above the strip says `· current` against it — which is the
only way to tell, from a preview that fills the screen, whether Return would
change anything. The bar
stays up while picking: the wallpaper runs under the bar in real life too, so
covering it would preview a screen that never exists. Like the night light and
keep awake it has no keybind, and the launcher entry is the only way in.

The collection is `~/.config/wallpapers`, which is the `wallpapers` stow package
-- so what the picker offers is exactly what a fresh clone brings, and dropping
an image in the repo is the whole of adding one.

Making a choice stick is the part with a decision in it. hyprpaper and hyprlock
both read `$ACTIVE_WALLPAPER_PATH` out of their own config, and a wallpaper has
to outlive the session, which left rewriting an `env =` line in a checked-in
config from a picker (runtime state in the repo) or `source`-ing a generated
fragment (a `source =` of a file that does not exist yet on a fresh clone is a
config error). It does neither. The var points at one stable path,
`~/.local/state/hypr/wallpaper`, which is a symlink; choosing a wallpaper
retargets the link. Nothing in the repo changes, nothing has to be re-applied at
the next login -- hyprpaper simply follows the link again -- and `hyprctl
reload` cannot undo it, which a runtime `hl.env` through `hyprctl eval` would not have
survived. `install.sh` creates the link on a fresh machine and leaves an
existing one alone, since that one points at whatever was last picked.

The link deliberately has no extension, so it can point at a `.jpg` or a `.png`
without being renamed. That is safe because both readers load images through
hyprgraphics, which sniffs the format with libmagic rather than trusting the
name, and both canonicalise the path first -- which is also why `hyprctl
hyprpaper listactive` answers with the real file and the picker can tell which
one of the collection is up. `scripts/wallpaper.sh` is the whole of the
plumbing: `list` for what the panel draws, `set` for the link and the one
`hyprctl hyprpaper wallpaper` that makes it visible without waiting for a login.
There is no preload and no unload, because hyprpaper 0.8 has dropped both
requests and loads on demand.

The login screen is the third reader. The SDDM theme in
`sddm/usr/share/sddm/themes/minimal-input` redraws `hyprlock.conf` in QML (the
blurred wallpaper, the clock, the date, the outlined password field) so booting
and unlocking look like the same place, and its `theme.conf` points at the same
link, so it follows the picker too. Two things make that work. The theme
declares `QtVersion=6` in `metadata.desktop`, because the Qt 5 greeter has no
blur without `qt5-graphicaleffects`, which has left the repos. And the `sddm`
user has to reach the link, which means traversing `~/.local/state`, created
`700` by whichever tool got there first; `install.sh` adds `o+x` to it, which
allows walking through it to a known name but not listing it. With that bit
missing the greeter shows the same layout on black. A change to `hyprlock.conf`
wants the same change in `Main.qml`; its header says how hyprlock's points and
centre-relative offsets convert. `sddm-greeter-qt6 --test-mode --theme <dir>`
draws it in a window, where the layout can be checked without logging out.

Every panel is also reachable by name from the launcher, for the ones whose
keybind you do not have in your fingers yet. `panels/` is a stow package of
desktop entries — one per panel, each a single
`Exec=qs ipc call <target> <function>`, which is exactly what the matching
bind runs — symlinked into `~/.local/share/applications`, where
`DesktopEntries` finds them with nothing to restart. Searching `panel` or
`quickshell` lists the lot. Icons are symbolic names from breeze-dark, with one
exception drawn in this repo and stowed into `~/.local/share/icons/hicolor`: the
reminder's finger with a string tied round it, because the picture that says
"remember this" is one no theme ships — breeze-dark has alarms, clocks and
calendars, and every one of them says something else. It is drawn for the 28px
slot it appears in and nothing larger: the hand it started as, fist and knuckles
and all, was one white blob at that size and read as a bottle with a label, so
what survived is the finger running off the bottom edge and the string tied
round it.

`toggle` is the right verb even from a launcher: the
launcher holds a `HyprlandFocusGrab` of its own while it is up, which clears the
one an open panel was holding, so the panel is always already closed by the time
the entry runs. See `panels/README.md`.

Four of those entries open no panel at all: **Lock screen**, **Suspend**,
**Restart** and **Shut down**. The machine's power policy already lives
elsewhere — `super+Escape` locks, hypridle blanks and locks on its timers, and a
closed lid is `lid.sh`'s decision — so what was missing was only a way to reach
the four deliberate ones by typing their name. Lock and suspend do exactly what
they say the moment they are picked; suspend does not lock on its way down,
because hypridle's `before_sleep_cmd` is `hyprlock` and logind runs it before
the machine goes anywhere. Restart and shut down are the two that ask: both open
the same small card, retitled "Restart?" or "Shut down?", with the action
button selected, so a second Return goes through. A launcher row is one fuzzy
match and one Return away from whatever was typed, and the card turns that into
two, with the question on screen in between and Escape to back out. Left, Right or Tab moves between
the buttons, Return presses the selected one, Escape and a click outside both
cancel. One card rather than two because the question is the same one and the
difference is only what the machine does after it has gone down.

All four route through quickshell (`qs ipc call power lock`, `… suspend`,
`… reboot`, `… shutdown`) rather than the first two being plain `Exec` lines, so
that what the launcher does about power is one file. Nothing is lost by it: the launcher
asking is quickshell, so a shell that is not running has no row to pick either
way. There is no hibernate entry. Swap on this machine is zram — RAM pretending
to be a disk, which is no use to hibernate — and the kernel has no `resume=`,
so `systemctl hibernate` fails; the entry would list, and picking it would do
nothing but log an error.

`hl.env("QS_ICON_THEME", "breeze-dark")` in `hyprland.lua` is what gives the tray its
icons — Qt has no icon theme configured on this system, and breeze-dark is the
one that ships light symbolic icons for a dark bar.

### Which sink comes back when the earbuds leave

Picking an output in the audio panel writes PipeWire's
`default.configured.audio.sink`, and WirePlumber keeps every value it has ever
been handed as a most-recently-used stack in
`~/.local/state/wireplumber/default-nodes`, head first. What it does with that
stack is the surprise. In `default-nodes/state-default-nodes.lua` a stored
device scores `priority.session + 20001 - i`, where `i` is its slot, so being
one slot fresher is worth a single point while the hardware's own priority
differs by tens. The stack order is decorative and the raw priority decides.
Put the earbuds in their case and the output does not go back to what was
playing before them; it goes to the highest-priority device ever selected on the
machine. Here that was the onboard S/PDIF at 736, which nothing is plugged into,
beating the NVidia HDMI output at 696 that had been the default for hours.

The `wireplumber` package fixes it with one added hook,
`wireplumber/.local/share/wireplumber/scripts/default-nodes/mru-default-node.lua`,
which reads the stack WirePlumber is already keeping and selects the first entry
that is currently available. That is the definition of "the last one I used",
and it names no card and no PCI address, so audio hardware can be swapped
without the fix quietly ceasing to apply. The alternative considered first was a
`monitor.alsa.rules` entry demoting this board's S/PDIF by node name, and it was
rejected for exactly that reason.

The hook is additive: nothing upstream is disabled, and it declines to choose in
the two cases where upstream is already right. If the configured device is still
present this is not a fallback at all but a normal selection, and
`find-selected-default-node` owns it. If nothing in the stack is available, a
machine whose audio hardware just changed entirely has no most-recently-used
answer to give, and `find-best-default-node`'s hardware ranking is left to
stand. Sinks, sources and cameras are all covered, because the stack is kept per
device type and the argument for outputs is the argument for inputs.

Note where the two files sit. WirePlumber finds configuration under
`XDG_CONFIG_HOME` but scripts under `XDG_DATA_HOME`, so the component
declaration is `wireplumber/.config/wireplumber/wireplumber.conf.d/50-mru-default-node.conf`
and the script it names is under `wireplumber/.local/share/wireplumber/scripts`.
Putting the script beside the declaration is the obvious guess and it fails
hard: wireplumber exits 78 with `Could not locate script`, and since the
component is declared `required`, audio stays down until the path is right.

Two ways to see it working without waiting for a bluetooth device. `wpctl status`
lists the sinks and `pw-cli info <id> | grep priority.session` prints the numbers
being compared. For the fallback itself, a throwaway sink stands in for the
earbuds:

```bash
pactl load-module module-null-sink sink_name=mru_test
wpctl set-default <mru_test id>            # it is now the head of the stack
pactl unload-module <module id>            # "unplug" it
pactl get-default-sink                     # the sink used before it, not the loudest-ranked one
```

---

## 6. Notifications

Quickshell is the notification daemon. It owns `org.freedesktop.Notifications`
outright: the popups, the bell in the bar and the history panel (`super+N`, or
click the bell) are one thing rather than three.

**mako is gone** — package, config and stow entry. Only one process can own the
bus name, so this was an either/or, and mako had no history of its own.

Removing the package is not housekeeping, it is the whole point. mako and dunst
each ship a `/usr/share/dbus-1/services/*.service` file claiming
`org.freedesktop.Notifications`, so a notification fired during login — before
quickshell has finished starting and taken the name — activates whichever of
them is installed, and it keeps the name until the session ends. That is what a
notification drawn with an icon, in someone else's palette, after a reboot and
not otherwise, actually is. `install.sh` now uninstalls both in its debloat
step; masking the systemd units is not enough, since dbus-daemon can activate
the binary from the `.service` file without them.

The popups sit in the corner with per-urgency border colours (low grey, normal
peach, critical red), critical ones stay up until they are dealt with, timeouts
apps ask for are ignored in favour of ours, and track-change notifications get
two seconds and no history entry.

A popup leads with the app's name in that urgency colour, then the summary, then
the body with its markup rendered and cut at four lines. A row in the history
panel has a line less to work with, so it puts what the notification said first
and the app's name beside the timestamp — in the same urgency colour, which is
the only thing telling a low-urgency row from an ordinary one. The message goes
underneath, flattened to one line, and a notification with nothing but a summary
is a one-line row.

Clicking a notification — or hitting enter on it in the panel — jumps to the app
that sent it, through `focus-sender.sh`. The matching is better than mako's,
because notifications say more than their app name does:

- **Web apps.** Brave stamps `desktop-entry=brave-browser` on everything and its
  own default action raises the *browser*, so a WhatsApp message used to land on
  whatever tab was last open. But Brave puts the origin on the first line of the
  body (`web.whatsapp.com`), and the generated launchers carry a matching class,
  so that is matched first and the message goes to its own window.
- **The app's own action is the fallback, not the first choice.** If the origin
  names a site with no web-app window open, the script bows out and the
  notification's default action runs instead — the browser opens the tab, which is the
  right answer there. That path needs `misc:focus_on_activate = true` in
  `hyprland.lua`.
- **herdr.** It notifies through a bare `notify-send`: no desktop entry, app
  name "notify-send", and the project in the body ("dotfiles · 1 · 1 agent").
  Matching on windows cannot work here, because herdr multiplexes every project
  into one ghostty window — the class is the same whichever project notified,
  and the title names only the workspace currently on screen, so scoring the
  notification's words against it found the terminal for the project you were
  already looking at and nothing else. So the script asks herdr instead:
  `herdr workspace list` says whether that first field names a live workspace,
  `herdr workspace focus` switches to it, and the window is matched on the label
  herdr *was* showing, read before the switch because that is what the title
  still says. Clicking "claude finished / sopezinho" now lands on sopezinho.
- **The label.** Those say **Terminal** on screen rather than `notify-send`,
  which is the name of the tool and not of a sender: herdr has no option to name
  itself, and a notify-send typed at a prompt came from a terminal too, so it is
  the one label true of both. It is only the label — the record keeps the raw
  name, because that is what has to *fail* the class pass for the passes below
  it to run at all.
- **Screenshots open in an editor.** A screenshot notification names the PNG
  `screenshot.sh` just wrote, and no window sent it — the script wrote a file and
  exited. Clicking it opens that image in **tensaku**, a GTK4 annotation editor
  (a fork of Satty): pointer, crop, brush, line, arrow, rectangle, ellipse,
  text, numbered markers, blur, highlighter and spotlight, each on a single
  left-hand key. It opens on the arrow tool, because a screenshot worth clicking
  back into is usually one with something to point at. **Enter** copies the
  edited image to the clipboard — over the raw one `screenshot.sh` already put
  there — and closes the window; `ctrl+s` saves a *new* file beside the original
  under the same `%Y-%m-%d-%H%M%S.png` name rather than overwriting it, and
  `esc` closes without copying. The colour palette is the bar's, the config is
  `tensaku/.config/tensaku/config.toml`, and the in-app preferences dialog
  (`ctrl+,`) writes back into that same stowed file, so a setting changed there
  lands in the repo. `hyprland.lua` floats and centres the window, which is
  what lets it open at the size of the image it was given.

  This is keyed on the app name (`-a "Screenshot"`), so a **screen recording is
  untouched**, and so is an audio recording: their notifications, and any other one naming a file that exists,
  opens yazi in a new terminal on the folder, with that file under the cursor
  (Enter plays it, `y` copies it to paste into a chat). There is nothing to
  annotate in an mp4.

  The same editor is the second way into an image: **`ctrl+o` on an image in the
  clipboard history** (`super+V`, or `:` in the launcher) opens it in tensaku,
  which is the `edit` subcommand of `quickshell/scripts/clipboard.sh`. It works
  on the file that listing already decoded into `~/.cache/quickshell/clipboard`
  for the thumbnail, so nothing has to be written out again to open it. Return
  there stays paste — the entry back onto the clipboard and into the window you
  came from, per section 14 — because that is what the history is opened for,
  and `ctrl+o` is the exception rather than the other way round.
- **Everything else anonymous.** A `notify-send` typed at a prompt, or a tool
  that shells out to one without naming itself (`gh-dash`, through the beeep
  library). Nothing identifies these and herdr does not claim them, so all that
  is left is the text: the script scores windows by the words their titles share
  with the notification, and gives up rather than guess when none of them do.
- **Things sent from the phone over KDE Connect** open the thing itself, since
  there is no window to go to. Shared text already arrives as KDE Connect's own
  notification (and on the clipboard); clicking it opens the link if the text
  ends in one, and otherwise opens the text in the `text/plain` editor. Received
  files are announced by nobody outside Plasma, whose job tracker KDE Connect
  reports them to, so `NotificationsState` watches the share plugin's
  `shareReceived` D-Bus signal with `dbus-monitor` and
  `scripts/kdeconnect-received.sh` sends a "File from <device>" popup per file;
  clicking it opens the file with its default app, except a picture, which
  opens in tensaku as a screenshot does. Both go through
  `scripts/open-shared.sh`, which runs a `Terminal=true` default (nvim, for text)
  inside ghostty, because `xdg-open` launched from the shell has no terminal to
  run it in. KDE Connect's own "Open in Text Editor" / "Open Link" buttons are
  hidden on these popups: the first leaves a temp file in `$HOME` per click.
  Links shared as a URL rather than as text are still opened straight away by
  KDE Connect and get no popup.

Notifications can carry action buttons, the popups use the bar's palette, and
the history is a panel with a keyboard (`j`/`k` to move, `enter` to open, `d` to
dismiss, `D` to clear).

History lives in `~/.local/state/quickshell/notifications.jsonl`, capped at 200
entries, and survives reboots.

Claude Code's own notifications go through `preferredNotifChannel: "ghostty"` in
`claude/.claude/settings.json` — ghostty's native channel, which needs no
forwarding. herdr's toasts go to the system with `[ui.toast] delivery = "system"`
in its config.

### Reminders

A reminder is a notification sent to your own future self, and that is
deliberately all it is — no calendar, no repeat, no date. The question it
answers is "not now, but in a bit", which nothing else here answered: the
calendar panel is a read-only view of the month, and a `sleep 600 && notify-send`
typed at a prompt dies with the terminal it was typed in.

`super+shift+N` opens a small card that asks two questions in one field —
the message, Return, then how many minutes, Return, and it is gone. One field
asked twice rather than a form with two boxes and a Tab between them, because
the whole point is that it takes four keystrokes and does not need looking at.
The second step echoes the message back above the box (a bare "how many
minutes?" with nothing on screen saying what for is a question you have to
remember the answer to) and offers 5m / 15m / 30m / 1h / 3h as chips for the
mouse. Escape at the second step goes back to the message rather than throwing
it away; the second Escape closes. On the notification key on purpose, and `R`
went to the screen recorder long ago — the keybind sheet doubles as a discovery
surface, and one letter meaning two things there is worse than a letter that
means neither.

When it comes due it arrives as an ordinary notification, because it *is* one:
`scripts/reminder-notify.sh` sends it with `notify-send`, quickshell receives its
own reminder over D-Bus like any other, and it lands in the history panel with
everything else. It plays one chime and it does not go away on its own —
`--hint=string:category:reminder` is what `NotificationsState.popupTimeout` reads
to give it no timeout, at normal urgency. Sending it as *critical* would have
bought the same stickiness by claiming an emergency and painted it in the colour
kept for one. The chime is `complete.oga` from `sound-theme-freedesktop` rather
than that theme's obvious-sounding `alarm-clock-elapsed.oga`, which is six
seconds of a clock ringing over and over: the popup is already sticky, so the
sound only has to say "look up", and every ring after the first is the
notification nagging about itself.

The popup carries the same five delays as snooze buttons. That is why the
notification is sent by a script and not from QML: `notify-send -A` implies
`--wait`, so the process stays alive for as long as the popup is up — which
here can be hours — and prints the chosen button's name when it goes. Rather
than keep a `Process` object alive per live notification, the script is fired
and forgotten with `Quickshell.execDetached` and comes back in through the front
door: `qs ipc call reminder snooze`, the same IPC any keybind uses. Nothing has
to be tracked on the QML side, and a shell reloaded in the meantime still hears
the snooze, because `qs ipc` finds whatever instance is running when the button
is pressed. A snooze is a new reminder carrying the same text, which is also
what puts it back in the list with a fresh countdown.

An alarm clock appears in the bar, just left of the weather, for as long as
anything is pending, and clicking it opens the same list. A glyph and nothing
else: the module being on screen at all is the whole message, where the bell
further along stays put through an empty history and needs a number to say which
state it is in. No hover tooltip either: what it would have said is a countdown,
and a countdown that vanishes the moment you look away from it is worse than
none — the panel one click away holds every one of them and keeps ticking. The
glyph is blue, otherwise unused in the bar, and turns peach in the last minute —
the same colour the list panel paints a countdown about to run out.

`super+ctrl+N` is the other half: what is still pending, with the countdown and
the clock time on each — `j`/`k` to move, `d` to drop one, `D` for the lot, `n`
to write another. Without it a reminder is invisible between being set and going
off, and something invisible that you are relying on is something you end up
setting twice.

The list is `~/.local/state/quickshell/reminders.json` and survives a reboot,
which is why nothing here is a QML timer counting down from when the shell
started: a reminder is due when the wall clock says so, and one that came due
while the machine was asleep or shut down fires on the first tick after it comes
back. Late, but a timer would have lost it silently. The clock only ticks while
something is pending, so an idle machine with no reminders set does not run it
at all.

---

## 7. Terminal Multiplexer

[herdr](https://herdr.dev) is the multiplexer (`herdr/.config/herdr/config.toml`).

**tmux is gone** — package, config, plugin list and stow entry. Anything that
integrated with it went with it:

- vim-tmux-navigator is replaced by a small herdr version of the same idea.
  Alt+hjkl is bound in herdr to `herdr/.config/herdr/navigate.sh`, which asks
  `herdr pane process-info` whether nvim owns the focused pane. If it does, the
  chord is forwarded to nvim, whose `<M-hjkl>` moves between splits and calls
  `herdr pane focus` once there is no split left that way; otherwise it is a
  plain pane move. An earlier herdr took around 100ms for `process-info` and
  this was abandoned as sluggish; on herdr 0.9.5 the whole keypress costs 5 to
  10ms. Ctrl+hjkl is mapped to nothing in nvim, to break the old habit.
  Alt+Shift+hjkl swaps the focused pane with its neighbour that way, through
  herdr's own `swap_pane_*` actions rather than navigate.sh.
- `claudecode.nvim`'s "jump to the Claude pane" binding uses
  `herdr pane focus --direction right --pane $HERDR_PANE_ID`.
- The fzf-tab completion menu renders inline. `ftb-tmux-popup` drew it in a
  floating tmux popup and hangs outside tmux rather than falling back.
- Claude Code's tmux hooks — fourteen events routed into `tmux-agent-sidebar`,
  plus two that rang the pane tty directly — are all removed. herdr tracks agent
  panes natively.

Ctrl+` toggles a terminal pane under the left pane, VS Code style, through
our [herdr-terminal](https://github.com/danilolucasmd/herdr-terminal) plugin
(see below). On the us intl layout ` is a dead key and Ctrl+` never leaves the
terminal, so ghostty binds the physical key and sends herdr the sequence it gets
on plain us.

herdr's own Claude Code integration is installed by `install.sh` with
`herdr integration install claude`. It writes
`~/.claude/hooks/herdr-agent-state.sh` and owns that file — the header says as
much, and herdr rewrites it on update — so it is deliberately not tracked here.
The `SessionStart` hook entry that calls it *is* tracked, in
`claude/.claude/settings.json`.

`herdr/.config/herdr/` is stowed with `--no-folding` for the same reason
`~/.claude` is: herdr keeps its session layout, logs, sockets and installed
plugins in there, and a folded `~/.config/herdr` symlink would write all of that
into this repo. Only `config.toml` is tracked.

Two of those plugins are ours. One is [herdr-clone-layout](https://github.com/danilolucasmd/herdr-clone-layout),
installed by `install.sh` with `herdr plugin install
danilolucasmd/herdr-clone-layout --yes` (section 12). Every new workspace or
worktree opens with the tab and pane geometry of the one it was created from. It
needs `jq`, which is in the pacman list.

The other is [herdr-terminal](https://github.com/danilolucasmd/herdr-terminal),
installed the same way with `herdr plugin install danilolucasmd/herdr-terminal
--yes`. Ctrl+` splits the top-left pane of the current tab and opens a shell
below it, in that pane's directory; the next press closes it, whichever pane has
focus. herdr cannot hide a pane, so closing really closes it and the shell goes
with it. It also needs `jq`. herdr ignores key bindings in a plugin manifest, so
the Ctrl+` bind is ours, in `config.toml`.

---

## 8. Claude Code

`claude/.claude/` is stowed with `--no-folding`, so `~/.claude` stays a real
directory. Claude Code keeps credentials, history, caches and file state in
there; folding it into a single symlink would send all of that into this repo.

Only two files are tracked: `CLAUDE.md` and `settings.json`. Deliberately not
tracked:

- `autoMode.environment`, a per-repo analysis cache Claude Code rewrites itself.
- `hooks/herdr-agent-state.sh`, which herdr owns (section 7).

`statusLine` runs `quickshell/.config/quickshell/scripts/agent-usage-statusline.sh`.
That is not cosmetic — it is the freshest of the three sources the bar's agent
module reads (section 5). Claude Code hands `.rate_limits` to every status-line
render, so the module gets near-live numbers for free, without touching the
OAuth usage endpoint (which rate-limits hard: ~20 requests in 30s earns a
multi-minute 429). Without the entry the module falls back to polling and goes
stale between sessions.

The other two sources fill the gaps that feed leaves. `~/.claude.json`'s
`cachedUsageUtilization` is Claude Code's own cache of the endpoint, which keeps
the number roughly current through a session with no status line. The endpoint
itself, fetched with the OAuth token in `~/.claude/.credentials.json`, is the
only source that still answers with no session running at all, and the only one
that enumerates the windows rather than naming two of them — which is what lets
a per-model weekly limit appear in the panel without the script being taught the
model names. It is polled slowly, skipped entirely while the status-line feed is
fresh, and sat out for fifteen minutes after a 429. The token goes to `curl`
over stdin rather than argv, so it stays out of `ps`.

`~/.claude/projects` is the "history" above, and it is where the panel's token
figures come from — 300 MB of session transcript here, which is the largest
thing in `~/.claude` by two orders of magnitude and the clearest single reason
this package is stowed unfolded.

Claude Code itself has no Arch package. `install.sh` runs the official installer,
which drops a versioned binary in `~/.local/share/claude` and links it into
`~/.local/bin` — which `.zshrc` puts on `PATH` (rather than relying on
`~/.profile`, which the installer writes and which is not in this repo).

### open-link

[claude-open-link](https://github.com/danilolucasmd/claude-open-link) is our own plugin, and adds `/open`: it reads the links in Claude's last reply and opens one with `xdg-open`, straight from the client with no model turn. One link opens at once, two to four bring up a picker, and with more it lists them numbered for `/open N`. It is the counterpart to `/copy` for links that are meant to be opened rather than pasted, and it exists because a long link drawn in the terminal is hard-wrapped at the pane width, so selecting it by hand never yields a working URL.

The repo is its own marketplace, so it is wired in exactly like caveman below: `extraKnownMarketplaces."claude-open-link"` and `enabledPlugins."open-link@claude-open-link"` in `settings.json` declare it, and `install.sh` runs `claude plugin marketplace add danilolucasmd/claude-open-link` and `claude plugin install open-link@claude-open-link --scope user` to actually clone and register it, each skipped when already done. Changes to the plugin itself happen in that repo (cloned at `~/Code/claude-open-link`); `claude plugin marketplace update claude-open-link` pulls a new release onto this machine.

### caveman

[caveman](https://github.com/JuliusBrussee/caveman) is a plugin that makes Claude answer in clipped, telegraphic prose — the same technical content in far fewer output tokens. Two keys in `settings.json` carry it: `extraKnownMarketplaces.caveman` names the GitHub repo the plugin comes from, and `enabledPlugins."caveman@caveman"` turns it on.

Those keys are declarations, not an installation. The plugin CLI still has to clone the marketplace into `~/.claude/plugins` (untracked runtime state, like everything else in there) and register the plugin, so `install.sh` runs `claude plugin marketplace add JuliusBrussee/caveman` and `claude plugin install caveman@caveman --scope user` right after stowing `claude`. Both are guarded on their own output and skip when the plugin is already there, so re-running the script costs nothing.

The ordering matters. Run those commands before the stow and the CLI writes a real `~/.claude/settings.json`, which `resolve_stow_conflicts` then moves aside as `.pre-stow`; run them after and they follow the symlink and write straight into this repo's copy — rewriting the two keys identically, leaving the tree clean.

The plugin activates itself on every session start — a `SessionStart` hook of its own, needing nothing in `settings.json.hooks` — and there is no per-session command to type. What that hook injects is the intensity level, which it resolves from `$CAVEMAN_DEFAULT_MODE`, then a `.caveman.json` checked into the repo being worked on, then `~/.config/caveman/config.json`, then its own built-in default. The `caveman` stow package is that user config, and holds one key: `defaultMode: "full"`. It matches the built-in default today, so the visible behaviour is unchanged — the point is that the level every session opens in is pinned here rather than inherited from whatever upstream currently ships. `/caveman lite|ultra|off` still switches it for the session in hand, and a project that wants its own default checks in a `.caveman.json`, which wins over this file.

The package is stowed `--no-folding`: the caveman CLI keeps its own state (login token, cavemem) in `~/.config/caveman`, and only `config.json` belongs in this repo.

To drop the plugin: `claude plugin uninstall caveman@caveman`, `claude plugin marketplace remove caveman`, then delete the `install.sh` block. The upstream repo also ships a much larger installer (`install.sh --all`) covering an MCP server, a proxy and extensions for other agents — none of that is used here, only the Claude Code plugin.

---

## 9. Btrfs Snapshots

This is how the system recovers itself. `install.sh` sets up snapper, snap-pac
and Limine so that every meaningful change to `/` leaves a restore point, and so
that those restore points are bootable — pick one from the boot menu and you are
running last Tuesday's system, with last Tuesday's kernel.

Before anything else: **a snapshot is not a backup.** All of this lives on the
same filesystem on the same disk. It survives a bad `-Syu`, a botched `/etc`
edit and an `rm` in the wrong directory, and it survives none of a dead NVMe.
Off-machine backup is a separate concern and deliberately not this repo's.

The whole section is skipped if `/` is not btrfs, so the script still works on an
ext4 install — you just get none of this. `snapper create-config` runs only when
the config does not already exist, which is what makes re-running safe.

### What takes snapshots

Three things, and between them they cover everything worth returning to.

**Every package transaction.** `snap-pac` ships alpm hooks, so it does not matter
who calls pacman: `pkg`, which shells out to pacman or yay; yay itself, since
every AUR build ends in a `pacman -U`; or pacman by hand. All of them go through
libalpm and all of them leave a pre/post pair described with the command that
caused it. Nothing in this repo wraps `pkg` — a wrapper would only produce a
second, worse-described snapshot beside the one already being taken. The one
honest gap is that a bare `pacman -Sy` installs nothing and so snapshots nothing,
which is correct rather than missing.

**A timeline on `/home`,** hourly and daily. Not on `/`: snap-pac and `snapshot`
already cover it, and an hourly snapshot of a root filesystem that did not change
still costs a boot entry and a kernel copy.

**You, before doing something destructive.** That is the `snapshot` command
below, and `CLAUDE.md` makes it a standing rule.

The ordering matters and is worth not breaking. The **pre** snapshot is created
before the transaction, so it is paired with the *old* kernel; `zz-snap-pac-post`
sorts last among the alpm hooks, after mkinitcpio has regenerated, so the
**post** snapshot is paired with the *new* one. Rolling back to a pre snapshot
boots the kernel that was running before the update.

Kernel, graphics, systemd and bootloader transactions are additionally tagged
`important=yes` in `/etc/snap-pac.ini`, which gives them their own retention
budget so a run of routine installs cannot age out last week's kernel upgrade.

### The `snapshot` command

```
snapshot "about to rewrite /etc/foo"   take a named snapshot of /
snapshot                               list what exists, and what is bootable
snapshot info                          bootable snapshots and their kernels
snapshot diff 214                      what changed since snapshot 214
snapshot restore-file 214 ~/notes.md   copy one path back out of 214
snapshot restore                       roll the system back (interactive)
```

Creating and listing need no sudo — `install.sh` sets `ALLOW_USERS` and
`SYNC_ACL` in the snapper configs for exactly that reason, because a rule that
costs a password prompt is a rule that gets skipped. The description is
mandatory: it becomes the label in the boot menu.

A first argument that is not a subcommand is taken as a description, so the
common case needs no ceremony. `snapshot create "list"` is how you name a
snapshot after a subcommand, on the day that comes up. `--home` points `list`
and `diff` at the home config instead.

### Getting back

Reach for these in order — the first one is almost always enough.

**A single file.** `snapshot restore-file <id> <path>` copies it out of the
snapshot and saves whatever was there as `<path>.before-restore` first. No
rollback, no reboot, nothing else lost. Because `SYNC_ACL` syncs the ACL onto
`/home/.snapshots`, you can also just browse `/home/.snapshots/*/snapshot/` as
yourself and copy things by hand.

**The whole system, from a running system.** `snapshot diff <id>` first to see
what would be discarded, then `snapshot restore`. It saves the current state as
its own snapshot before doing anything, so the rollback itself is undoable.

**The whole system, when it will not boot.** Pick the snapshot from the
**Snapshots** submenu in Limine. It comes up read-only with an overlayfs
writable layer — that is what the `btrfs-overlayfs` hook is for — so you can log
in and look around without committing to anything. If it is the one you want,
run `snapshot restore` from inside it and reboot. This is the upstream flow and
the one to prefer: you see the system you are about to keep before you keep it.

`snapshot restore` refuses to run without a terminal, deliberately. Snapshot
creation is passwordless so that scripts and agents can leave restore points
freely; replacing the running system is not something that should inherit that.

### Why Limine

This repo used to install `grub-btrfs`, and on an archinstall layout it never
worked — archinstall's bootloader is systemd-boot, so `grub-btrfsd` regenerated
a `grub.cfg` that nothing read. `install.sh` now removes both it and the `grub`
it dragged in.

Installing GRUB properly would have fixed the smaller half. The larger half is
that archinstall mounts the ESP at `/boot`, so the kernel and initramfs sit on
FAT32, outside every btrfs snapshot; a rollback would pair an old root subvolume
with today's kernel and an old `/usr/lib/modules` that no longer matches it.
`limine-snapper-sync` copies each snapshot's boot files onto the ESP as the
snapshot is made, deduplicated by hash. Omarchy does the same thing, which is
where the idea came from.

### What is kept out of snapshots

A snapshot pins every file it saw, so a deleted 200G download used to stay on
disk until the last home snapshot holding it aged out. `snapshots/exclude.sh`
makes the bulk, re-downloadable data into subvolumes of their own, which no
snapshot includes: `~/Downloads`, `~/Games`, `~/.cache` (AI models included),
Docker Desktop's VM disk, Steam's game files and shader cache,
`/var/lib/docker` and ollama's models. `install.sh` runs it on every pass.
Nothing there can be recovered with `restore-file`, so saves and anything
else irreplaceable stay off the list.

Converting a directory that is already full skips whatever a running program
holds open, so on a live machine log out and run it from a TTY.
`exclude.sh --purge` additionally deletes those paths from the snapshots that
already exist, which is what gives back the space they hold.

### The one number to keep an eye on

The ESP is 1 GiB on an archinstall layout and holds every snapshot's kernel, so
it — not disk space — is what limits how far back the boot menu goes. Past
`LIMIT_USAGE_PERCENT` (75, in `/etc/limine-snapper-sync.conf`) new snapshots
silently stop getting boot entries: snapper keeps working and nothing in its
output changes. `snapshot` checks after every create and says so, and
`limine-snapper-remove <id>..<id>` frees entries up.

To make 1 GiB workable, `install.sh` drops `kms` from `HOOKS` **on NVIDIA
machines only**, where the hook pulls ~107 MiB of nouveau GSP firmware into the
early CPIO for a driver that is never loaded. That takes a kernel generation
from ~157 MiB to ~43 MiB. The cost is that the console runs on the EFI
framebuffer until `nvidia_drm` loads, which is normal for the proprietary
driver. On amdgpu or Intel the hook stays.

Full write-up, including the arithmetic: `snapshots/README.md`.

### Two things that get in the way of installing this

Both are upstream problems rather than anything this repo does, and `install.sh`
works around both.

**The AUR is unreachable over IPv6 from here.** `aur.archlinux.org` publishes
both A and AAAA records, glibc prefers the IPv6 one, and every `git clone`
against it dies with `Recv failure: Connection reset by peer` — which takes the
whole AUR half of the install with it, not just Limine. Other things fail the
same way for the same reason; the AUR is only where it is loudest.

**So IPv6 is switched off on this machine, deliberately, for the whole system.**
Two earlier attempts each looked like a whole fix and were half of one:
`sysctl -w net.ipv6.conf.all.disable_ipv6=1` in front of each AUR step, which
`-w` undoes at the next boot; and an `/etc/gai.conf` precedence rule with IPv6
left up, which fixes everything that asks the resolver which family to prefer
and nothing that opens an IPv6 socket without asking. `install.sh` now does all
three, because each one is put back by the others:

- `/etc/sysctl.d/40-disable-ipv6.conf` sets `all` and `default`, applied on the
  spot to every interface that already exists — writing `all.disable_ipv6` does
  not retract an address an interface is already holding.
- `/etc/NetworkManager/conf.d/10-disable-ipv6.conf` sets `ipv6.method=disabled`
  as the default for every connection, because NetworkManager is what
  configures the interfaces after the reboot and would hand out a fresh address
  whatever sysctl says.
- `/etc/gai.conf` still prefers IPv4, for anything reached before or outside
  those two.

Loopback is the deliberate exception: `all.disable_ipv6` covers `lo` too, and
taking `::1` away breaks local daemons that bind it for no benefit here, so the
sysctl file re-enables `lo` on its last line. Order matters there — sysctl
applies a file top to bottom, so the specific key has to come after the `all`
key it overrides.

To put IPv6 back on a machine where it works, delete those three files and
reboot.

**Arch's gradle cannot build them.** Gradle 9 moved its public API into
`lib/api/` inside the distribution, and `gradle 9.7.0-1` ships no `lib/api`
directory at all, so both packages fail to configure with `Cannot find module
'gradle-public-api-legacy'`. `install.sh` downloads the official Gradle
distribution to `~/.local/share/gradle-<version>` (checksum-verified) and
rewrites the hardcoded `/usr/bin/gradle` in each PKGBUILD to point at it.
Nothing pacman owns is touched. Two details make that work and are easy to lose:
`GRADLE_HOME` has to be set explicitly, because `/etc/profile.d/gradle.sh` points
it at the broken tree and the official launcher honours it; and `--no-daemon` is
required, because a Gradle daemon already started from Arch's distribution gets
reused and fails identically.

If either package fails to build, snapshots still work and are still taken —
they are simply not bootable until it succeeds.

### What still compiles, and why the install takes as long as it does

Most of a fresh install is downloads. The exceptions, in order of how much of
the wall clock they own:

- **`limine-mkinitcpio-hook` and `limine-snapper-sync`** — the two above. Gradle
  builds a GraalVM native image for each, after downloading a JDK to do it with.
  This is the single longest thing the script does, and it is why the vendored
  Gradle apparatus exists at all.
- **`rtl8188gu-dkms-git`** — a kernel module, so DKMS compiles it against the
  running kernel and will do so again on every kernel upgrade. Unavoidable by
  construction; there is nothing to prebuild.
- **`tensaku`** (Rust), **`wifitui`** (Go) and
  **`xdg-desktop-portal-termfilechooser`** (C, a few seconds): no `-bin`
  variant exists in the AUR for any of them.

Everything else that used to compile no longer does. `ghostty`, `btop`,
`bluetui` and `wiremix` all landed in `[extra]` and moved to the pacman list —
one Zig build and two Rust builds gone. `ghostty` is not optional there: its AUR
package was deleted when the repo package appeared. The rest of the AUR list is
already `-bin`, or a repackaged upstream binary (`1password`, `1password-cli`, `docker-desktop`,
`brave-bin`, `orca-slicer-bin`), and downloads rather than builds.

### Re-running install.sh on a machine set up before this

Everything here is safe to re-run, and idempotent. What you get depends on what
that machine already boots.

**On a machine that boots systemd-boot** (archinstall's default, which is what
`archinstall.md` now specifies) `install.sh` does the full migration in place:
Limine is installed, the snapshot menu appears, and the systemd-boot EFI binary
and NVRAM entry are left behind as a fallback. This is exactly the path this
machine took.

**On a machine that genuinely boots GRUB** — which is what `archinstall.md`
specified before this change, so anything set up from these dotfiles earlier
will be one — `install.sh` deliberately stops short. It configures snapper,
snap-pac, the retention tuning and the `snapshot` command, and then leaves the
bootloader alone: replacing a working bootloader as a side effect of re-running
an installer is not something that should happen on a machine nobody is
watching, and that layout also mounts the ESP at `/boot/efi` with `/boot` inside
the root subvolume, which none of this was built against. You get everything
except the boot menu, and the script says so.

Switching such a machine over is a deliberate act:

```bash
sudo pacman -Rns grub grub-btrfs
DOTFILES_FORCE_LIMINE=1 ./install.sh
```

Do that one from a terminal you can watch, with a live USB within reach.

`grub-btrfs` is only removed on machines that are *not* booting GRUB, where it
was never doing anything. Where GRUB is real, it stays and keeps working.

---

## 10. Cedilla

`'` + `c` gives ç rather than ć on the us-intl layout. Two pieces make that happen.

The compose table is `xcompose/.XCompose`. It includes the locale's stock table and redefines the eight acute-c sequences to ç and Ç. libxkbcommon reads it in place of the system file, and so does fcitx5, which every app types through. Because it is a file in `$HOME`, no package upgrade can undo it. An earlier version of this fix used sed on `/usr/share/X11/locale/en_US.UTF-8/Compose`, and every libx11 upgrade wiped that out. fcitx5 loads the table once at startup, so after an edit run `pkill -x fcitx5; fcitx5 -d` and relaunch any app that was already open.

fcitx5's own config is the `fcitx5` package, stowed `--no-folding` because fcitx5 keeps its profile and a layout cache beside it. It carries one file, `conf/keyboard.conf`, which unbinds hint mode: a word suggestion popup that Ctrl+Alt+H otherwise switches on in whatever app has focus. fcitx5-configtool would overwrite the symlink with a plain file on save, so edit that file in the repo instead.

`install.sh` takes care of GTK apps that do their own compose handling. It adds `en` to the locales of the cedilla input module in gtk3's `immodules.cache`. gtk3 regenerates that file when it upgrades, so if the cedilla breaks in a GTK app, run `sudo sed -i 's/"az:ca:co:fr:gv:oc:pt:sq:tr:wa"/"az:ca:co:fr:gv:oc:pt:sq:tr:wa:en"/' /usr/lib/gtk-3.0/3.0.0/immodules.cache` and restart the app.

---

## 11. Manual Development Toolchains

`.zshrc` puts these on `PATH`, but nothing installs them — they are large,
versioned by project, and better managed by their own tooling:

- `~/.local/share/jdks/current` (`JAVA_HOME`)
- `~/Android/Sdk` (`ANDROID_HOME`) — platform-tools, emulator, cmdline-tools
- `~/.opencode/bin`

A missing directory on `PATH` is harmless, so a fresh install works without
them.

---

## 12. Our Own Projects

Six of the tools this setup depends on are ours. `install.sh` installs five of
them, and nvim installs its colour scheme itself, all **from GitHub over
HTTPS**, not from `~/Code`: a fresh machine has no checkouts, and the
1Password SSH agent is not signed in that early in the run. So none of them
starts out as a development install:

| Project | Installed as | Point it at a clone |
| --- | --- | --- |
| [buds-tui](https://github.com/danilolucasmd/buds-tui) | `uv tool install --python /usr/bin/python3 git+https://…` | `uv tool install --force --python /usr/bin/python3 --editable ~/Code/buds-tui` |
| [pkg](https://github.com/danilolucasmd/pkg) | its own installer, `curl … \| sh` | `cargo install --path ~/Code/pkg --root ~/.local` |
| [vtrim](https://github.com/danilolucasmd/vtrim) | `cargo install --locked --root ~/.local --git https://…` | `cargo install --path ~/Code/vtrim --root ~/.local` |
| [herdr-clone-layout](https://github.com/danilolucasmd/herdr-clone-layout) | `herdr plugin install danilolucasmd/herdr-clone-layout --yes` | `herdr plugin link ~/Code/herdr-clone-layout` |
| [herdr-terminal](https://github.com/danilolucasmd/herdr-terminal) | `herdr plugin install danilolucasmd/herdr-terminal --yes` | `herdr plugin link ~/Code/herdr-terminal` |
| [monokai-pro.nvim](https://github.com/danilolucasmd/monokai-pro.nvim) | nvim's `vim.pack`, on nvim's first start | Set its `src` in `nvim/.config/nvim/lua/config/pack.lua` to `~/Code/monokai-pro.nvim` |

Details that are easy to get wrong:

- **buds-tui's `--python` is not optional.** Without it `uv` builds the tool
  against a standalone interpreter that has no Bluetooth sockets, and `buds`
  fails the moment it reaches for the earbuds. It is a terminal command — the
  quickshell Bluetooth module used to launch it and now opens its own panel
  instead.
- **`pkg` runs with `PKG_NO_MODIFY_PATH=1`.** Its installer offers to append a
  `PATH` line to your shell startup file, and `.zshrc` is a stow symlink into
  this repo — left alone it would write into the dotfiles. `~/.local/bin` is
  already exported there.
- **`pkg` installs from a prebuilt binary.** Its installer downloads the release
  asset for this platform and builds from source only if that fails. Releases
  exist from **v0.1.2** onward — `v0.1.0` and `v0.1.1` were tagged but their
  release workflow was cancelled and published nothing, so the download 404'd
  and the cargo fallback was the only path there was.
- **The rust toolchain is for development, not for installing `pkg`.**
  `install.sh` installs `rustup` (the **Rust toolchain** step) so that
  `cargo install --path ~/Code/pkg --root ~/.local` works on a fresh machine.
  It is not there to prop up the installer's cargo fallback: that fallback
  clones from the same GitHub the download just failed to reach, so it only
  helps a target with no published asset.
- **`rust` and `rustup` conflict, and `--noconfirm` answers that question with
  no.** Arch's `rust` package owns the same paths as rustup's shims, so on a
  machine that has it `pacman -S rustup` asks whether to remove `rust` and then
  aborts on the default answer — which showed up as `pacman: rustup` and `rust
  stable toolchain` both landing in the skipped list. `install.sh` removes
  `rust` first, so both steps become no-ops instead.
- **`herdr plugin link` needs a running herdr server**; `herdr plugin install`
  does not.
- **monokai-pro.nvim is a fork we keep alive.** The Monokai Pro colours nvim
  uses came from a fork of loctvl842/monokai-pro.nvim that was deleted from
  GitHub, and upstream has drifted far enough to look different (the explorer
  most of all). The fork's history was recovered from a `/home` snapshot and
  republished; its `upstream` remote still points at loctvl842 for pulling
  fixes across.

---

## 13. Keyboard Remapping (kanata)

`kanata` remaps the **laptop's built-in keyboard only**, porting the ergonomics
of the Lily58 (`~/Code/lily58`) onto it. External keyboards -- the Lily58 over
USB or BT, anything else plugged in -- are passed through untouched; the config
grabs `AT Translated Set 2 keyboard` by name and nothing else.

What it does, mirroring the ZMK keymap:

| | |
|---|---|
| CapsLock | Ctrl on hold, Esc on tap (`&mt LCTRL ESCAPE`) |
| Shift, double-tapped | Caps Word (`TD_LSHFT_CAPS`) |
| Fn held | the Lily58's `lower_layer`: `hjkl` arrows, `1`-`5` -> `F1`-`F5`, `7 8 9 0 -` -> `[ ] { } =`, `\` -> `+`, `u`/`d` -> PgUp/PgDn, `n m , .` -> play-pause / mute / vol down / vol up |

### The BIOS step (manual, required)

The ThinkPad's real `Fn` key is consumed by the embedded controller and never
reaches the OS -- it isn't in the keyboard's reported keycode range, so no
remapper on any platform can see it held.

**Swap Fn and Ctrl in the BIOS** (Enter/F1 at boot -> Config -> Keyboard/Mouse
-> "Fn and Ctrl Key swap" -> Enabled). The key *labelled* Fn then emits
`KEY_LEFTCTRL`, which kanata picks up as the layer key -- so holding the key
marked Fn gets you the Fn layer. CapsLock covers Ctrl, so nothing is lost.

To skip the BIOS trip instead, change `lctl` to `ralt` in the two `deflayer`
blocks in `kanata/.config/kanata/kanata.kbd` and hold Right Alt. That costs you
AltGr, which the `us,intl` secondary layout uses for accented characters.

### Notes

- Group membership (`input`) only takes effect at the next login.
- `systemctl --user status kanata` to check it; `systemctl --user restart
  kanata` after editing the keymap.
- Tapping terms are the 200ms from the ZMK keymap. They live in the
  `defalias` block.

---

## 14. The Launcher

`super+SPACE` opens the launcher, `super+V` opens it already switched to the
clipboard history, and `super+shift+/` opens the keybind sheet. All three are
quickshell panels — `qs ipc call launcher toggle`, `... launcher clipboard`,
`... keybinds toggle` — and none of them is a bar module, because none of them
has anything to say while it is closed.

They replaced **walker**, and with walker went **elephant**, the provider daemon
it talked to: six AUR packages and a socket protocol whose entire job was to put
a list of `.desktop` files on a screen. Everything that stack actually did is
native to what was already running. `DesktopEntries` is a Quickshell singleton
that indexes the same files walker's `desktopapplications` provider did.
`Hyprland.toplevels` is a live window list the shell was already holding. The
clipboard is `cliphist`, which is in the official repos where elephant's
provider was an AUR build. And the calculator is `qalc`, which elephant was
shelling out to anyway.

That last one was not a lateral move. elephant's `calc` provider answered
`100 usd to brl` with `14.34121571 in·€²`; `qalc -t` answers
`BRL 514.7134299`. The currency conversion that had been quietly broken was
never qalc's fault, and dropping the layer in between fixed it.

### One window, six modes

The prefixes are walker's, character for character, deliberately — they are in
the fingers and there was nothing to gain by retraining them:

| Prefix | Mode | What it lists |
| --- | --- | --- |
| *(none)* | Apps | `.desktop` entries, most-used first |
| `:` | Clipboard | Everything copied, newest first |
| `=` | Calculator | `qalc`, including unit and currency conversion |
| `$` | Windows | Every open window, by title or class |
| `>` | Run | A shell command, with `$PATH` completion |
| `@` | Web | A search, or a URL to open |

Apps mode also answers the other two things walker had in its default provider
set. A query that is unambiguously a sum gets a result row above the app list,
and a query that matched no app at all falls through to a web search. The guard
on the first of those is strict on purpose: `qalc` reads everything as units and
will answer `firefox` with `0 B` and `hello world` with `6.5E−26 B²·h²·L³`, so
nothing short of a digit-operator-digit, a `<number> <unit> to <unit>`, or a
named function gets to be arithmetic. The `=` prefix skips the guard, which is
the way to ask when it guesses wrong.

Return activates, `shift+Return` activates and leaves the panel up, and the line
along the bottom names whatever else the current mode can do — an unlabelled
`ctrl+shift+D` that wipes a clipboard is a trap. The arrows wrap, unlike the
bar's panels: a launcher list is walked from the bottom as often as from the
top, and walker wrapped.

Ranking is a fuzzy match plus a launch history. The match is three tiers in the
order someone typing expects them — what starts with the query, what contains it
at a word boundary, then what merely spells it out in order, which is what makes
`gimp` find "GNU Image Manipulation Program". On top of that sits a frecency
score capped at 240, so the thing you always open wins a one-letter query
without a month of habit being able to outvote an exact match. `ctrl+P` pins an
app above all of it. Both live in
`~/.local/state/quickshell/launcher-usage.json`.

### The clipboard

`cliphist` is a store, not a daemon: it is fed by two `wl-paste --watch`
processes, one for text and one for images, because `wl-paste` watches a single
MIME type at a time and an image on the clipboard is not offered as text. What
they run is `scripts/clipboard.sh store`, not `cliphist store` directly, and the
difference is one note taken beside the copy: the class of the focused window.
Starting them is `scripts/clipboard.sh watch` in `hyprland.lua`, which clears
its own stale watchers first so that running it again is how `ctrl+P` resumes a
paused history — cliphist has no pause of its own, so pausing is stopping the
things that feed it.

Clipboard mode is the one mode with a second column. The card widens and a
preview pane opens to the right of the list, because a listing line is not
enough to tell two entries apart that begin the same way — and it never can be,
since cliphist folds every entry onto one line to list it and a row is 46px
besides. The pane shows an image at pane size, or the text as it was actually
copied, newlines and indentation intact. That last part costs a `decode`, so it
is fetched for the row the cursor is on rather than for the hundred it walked
past, debounced by 90ms so that holding Down does not fork per row and capped at
4KB because the pane is for recognising an entry, not reading it.

Under the preview is an information block, the same one Raycast's clipboard
history carries: the application the copy came from with its icon, the content
type, and then either the dimensions and weight of an image or the character,
word and line counts of a block of text, with the time it was copied last. It is
the half of the pane that tells three near-identical screenshots apart without
reading the picture. The counts are over the whole entry rather than over the
4KB the pane draws, which is why the `preview` subcommand decodes to a temporary
file and answers in JSON: one decode, two questions. Past 1MiB it stops counting
and says so rather than reporting the size of the part it looked at.

The application and the timestamp are the two things cliphist has no field for,
so they are kept beside it: one small JSON file per entry under
`~/.cache/quickshell/clipboard/meta/<id>.json`, written by `store` after the
copy has landed and merged back into the listing by `list`. One file per id and
not one table, because the two watchers are separate processes and a pair of
concurrent copies would interleave into a corrupt document. The window is read
just after the store rather than at the moment `ctrl+C` was pressed (there is no
such thing to ask for), so copying and immediately switching windows mislabels
the entry, and an entry copied before any of this existed has no application row
at all rather than one reading "unknown".

Everything the panel does to an entry is a subcommand of that same script,
because an entry is addressed by a cliphist id and `cliphist delete` will not
take one: it wants the whole listing line back on stdin. `list` also decodes any
image it has not seen into `~/.cache/quickshell/clipboard/<id>.<ext>` — the
bytes only come back through `decode`, and the panel cannot draw a thumbnail
without a file to point an `Image` at. Ids are never reused, so a cached file
can only ever be the entry it was named for, and the same pass drops the
thumbnail and the note of every id the listing no longer has: cliphist evicts
silently at its own `max-items`, and a cache that only ever grew would hold
every image copied since the machine was installed. `ctrl+O` opens an image in tensaku,
which is the same annotation editor a screenshot notification opens (section 6),
and it works because that decode already happened.

### The keybind sheet

`super+shift+/` lists every bind on the system, built from `hyprctl binds -j` at
open time — so it is the live bind table and never a second copy of
`hyprland.lua` that could drift. Adding a bind with a description is all it
takes to appear there. Selecting a row runs it, so the sheet doubles as a
command palette; a mouse bind has nothing to dispatch and is listed dimmed and
read-only.

Since Hyprland 0.57 the bind table names a dispatcher only as an opaque
`HL.Dispatcher(exec_cmd)`, which cannot be sent back. So the `bind()` helper in
`hyprland.lua` also files each action in a `KEYBIND_ACTIONS` global under its
description, and the sheet runs a row by dispatching
`KEYBIND_ACTIONS["<description>"]`: `hyprctl dispatch` evaluates its argument in
the same Lua state the config ran in.

`scripts/keybinds.py` still does the parsing — the modmask, the evdev keycodes a
`code:59` bind comes back as, the XF86 media keysyms — but it now prints JSON and
stops. It used to draw the sheet itself, by padding a key column to a fixed
width and piping the lot into `walker --dmenu --index`, which was the best that
could be done with a flat list of strings. The panel draws each modifier as a
keycap of its own, which is why `keys` is a list now rather than a `SUPER + T`
string. Dispatching is the panel's job for a reason: it holds a focus grab, and
a good third of what it can run is `exec` on something that wants the keyboard —
its own bind included.

### Pasting what you pick

`super+V` and `super+E` both exist to put something into the window you were
just in, so Return on an entry copies it **and** pastes it. That was true under
walker too, and the script that does it is the one piece of that era that
survived unchanged in substance:
`scripts/.config/scripts/copy-and-paste.sh`. It copies, then presses `ctrl+v`
with `wtype` over the virtual-keyboard protocol. `ctrl+v` and not
`ctrl+shift+v`, because ghostty is bound to paste on `ctrl+v` here, so one chord
covers the terminal and every GUI app and the script never has to ask what it is
pasting into.

The clipboard hands it the entry on stdin — text as text, an image as the raw
bytes of the cached PNG, so nothing in the script has to know which it is
holding. The emoji picker calls the same script with the emoji as an argument
and `--layer quickshell:emoji`, and runs it rather than a version of its own
because the wait below is the subtle part and there is no reason for two copies
of it to drift.

The paste cannot fire immediately, and the delay is not a guessed `sleep`. The
panel still holds the keyboard at the moment the command runs, so a `ctrl+v`
sent too early is typed into its own search field and lost when it closes. The
script polls `hyprctl layers` until that layer surface is gone — the one honest
signal that focus is on its way back — waits another 80ms for the compositor to
actually hand it over, and gives up after about 1.2s so a panel left open drops
the paste rather than firing it at a random moment. That wait is also why the
launcher and the emoji picker each take a layer namespace of their own,
`quickshell:launcher` and `quickshell:emoji`, instead of the `quickshell:panel`
the bar's cards share: a panel left open elsewhere must not be able to hold the
wait open.

The copy is kept as well as the paste. The thing that was chosen does belong on
the clipboard, and pasting it somewhere is not a reason for the next `ctrl+v` to
produce something else.

---

## 15. `copy` from a pipe

`copy` is the shell end of all this: a zsh function in `.zshrc` that puts stdin,
or its arguments, on the clipboard through `wl-copy --trim-newline`. It was an
alias until it grew a set of regex flags, and those exist for one command in
particular:

```bash
history | fzf | copy --hist
```

`history` prints an index in front of every line, and that index is not noise —
it is half of what fzf matches against when you are hunting for a command you
half remember. It has to survive the picker and die on the way out, which is
what `--strip` is: a PCRE deleted from what is being copied, everywhere it
matches, line by line. `--hist` is that flag with the pattern already written:
`--strip '^\s*\d+\s+(?:[\d/.-]{8,10}\s+)?'`, the index and — if `HIST_STAMPS` is
ever uncommented in `.zshrc` — the date beside it.

`--only` is the inverse and keeps just what matched, so
`copy --only 'https?://\S+'` off a wall of log output, or
`--only 'v(\d+\.\d+\.\d+)'`, where a capture group wins over the whole match so
the pattern can anchor on the `v` without copying it. A line matching nothing is
dropped rather than copied blank, several matches on a line come back one per
line, and the flags refuse to be combined, because composing them would mean
picking an order and neither order is the obvious one.

The regex engine is perl, not `sed -E`: POSIX ERE has no `\d`, no `\s` and no
non-greedy, which is most of what makes a pattern typeable at a prompt without
stopping to think. perl is nothing this repo installs on purpose — it is git's
dependency, so it is already on any machine that got this far. With no flags
nothing is in the pipe but `cat`, so an image piped in still copies as bytes.

---

## 16. General Notes

- `install.sh` is safe to re-run
- System-level dotfiles (`sddm`) are stowed with `sudo stow -t /`
- `dbus`, `gtk`, `panels`, `kanata`, `claude`, `caveman` and `herdr` are
  stowed with `--no-folding`, everything else plainly
- `webapps/` and `snapshots/` are not stow packages at all -- the first is a
  generator, the second a set of curated `/etc` files `install.sh` copies
- When an app has already written a config that stow wants to own, `install.sh`
  moves the original aside as `<name>.pre-stow` rather than failing
- All non-deterministic or GUI-based steps are documented here on purpose
- <kbd>y</kbd> in yazi also puts the yanked files on the system clipboard as
  files (`yazi/.config/yazi/copy-files.sh`), so <kbd>Ctrl</kbd>+<kbd>V</kbd> in a
  browser attaches them: a photo or document straight into WhatsApp.
- Drives in yazi: USB sticks and SD cards mount themselves when plugged in
  (`udiskie`, started by `hyprland.lua`) and appear in `~/USB` under their
  label, where <kbd>g</kbd> <kbd>m</kbd> also goes. udisks2 can only mount
  under `/run/media/$USER`, so `~/USB` is a symlink to it that
  `udiskie/.config/udiskie/usb-link` adds while a drive is mounted and removes
  when the last one is unmounted. <kbd>M</kbd> opens the mount manager
  (`mount.yazi`, pinned in `yazi/.config/yazi/package.toml`) to unmount or
  eject one before pulling it; the plugin itself is fetched by `ya pkg
  install` and not committed. <kbd>g</kbd> <kbd>p</kbd> mounts a plugged-in
  phone over MTP and goes to it (`yazi/.config/yazi/phone.sh`)
- yazi remembers the sort, linemode and hidden-files toggle per directory
  (`pref-by-location.yazi`, pinned in `package.toml`): whatever <kbd>,</kbd>,
  <kbd>m</kbd> or <kbd>.</kbd> last set in a folder comes back the next time it
  opens, and <kbd>,</kbd> <kbd>R</kbd> forgets it. A folder with nothing saved
  shows each entry's modified date (`linemode = "mtime"` in `yazi.toml`). The
  choices are saved to
  `~/.local/state/yazi/pref-by-location`, outside the repo, so re-sorting never
  leaves a diff here
- <kbd>c</kbd> <kbd>p</kbd> in yazi sends the selected files, or the hovered
  one, to the phone over KDE Connect, landing in its Downloads with no cable
  (`yazi/.config/yazi/send-phone.sh`). It goes to the first paired device that
  is reachable and reports back with a notification
- File dialogs open yazi: Brave's upload and save prompts, and those of most
  GTK and Electron apps, go through the desktop portal, which `portal/` points
  at `xdg-desktop-portal-termfilechooser`. It opens yazi in a floating ghostty
  window; <kbd>Enter</kbd> on a file picks it and <kbd>q</kbd> or <kbd>Esc</kbd> cancels. When
  saving, yazi starts with the last folder saved to highlighted:
  <kbd>Enter</kbd> on a folder saves into it, and <kbd>Enter</kbd> on a file
  saves beside it under the suggested name, never over it (`yazi-picker.sh`). Apps that draw their own dialog, like
  Steam, are unaffected
- <kbd>Super</kbd> <kbd>G</kbd> shows MangoHud (fps, frametime graph, average, 1% and 0.1% lows, CPU and GPU load) on the focused window. `MANGOHUD=1` is set for the whole session, so every Vulkan app, which includes every Proton game, carries the HUD hidden with no launch option, and the bind flips it through that process's control socket (`hypr/.config/hypr/scripts/mangohud-toggle.py`). Games under Easy Anti-Cheat's Linux v2, Fortnite among them, never answer that socket, so for those the script types MangoHud's own hotkey (right Shift+F12) into the window instead. <kbd>Super</kbd> <kbd>Shift</kbd> <kbd>G</kbd> clears the average and the lows so they count from that moment, for example once a match has started; there is no socket command for that, so it always goes through MangoHud's hotkey (right Shift+F9) and only reaches XWayland windows, which every Proton game is. OpenGL games still need `mangohud %command%` as a launch option. The config is `mangohud/.config/MangoHud/MangoHud.conf`, and an app that misbehaves with the layer goes in its `blacklist=`
- The NAS (pinas, a Raspberry Pi running OpenMediaVault) is mounted at `~/NAS`
  by a systemd automount that `install.sh` writes into `/etc/fstab`, so it is an
  ordinary folder to yazi and everything else; <kbd>g</kbd> <kbd>n</kbd> goes
  there. Nothing touches the network until the folder is opened, and a NAS that
  is off fails after five seconds instead of hanging. The password is per
  machine: `post-install.sh` runs `nas-setup`, which writes it root-only to
  `/etc/samba/credentials/pinas`. Run `nas-setup` again to change the password
- `~/Trash` is a symlink, made by `install.sh`, to `~/.local/share/Trash/files`:
  the trash that yazi's <kbd>d</kbd> and every GTK app move deleted files to,
  so it is browsable from the home folder like any other
- Video opens in mpv everywhere: `install.sh` makes it the xdg handler for
  every `video/*` type its desktop file claims, which covers anything that
  xdg-opens a video, and
  yazi's `play` opener calls it directly so a multi-file selection becomes a
  playlist. `mpv-mpris` puts it in the bar's media module. Its settings are the
  `mpv` stow package, empty for now; to keep a tweak made in a running window, quit it with
  <kbd>Shift</kbd>+<kbd>Q</kbd> and copy the properties from the file that
  lands in `~/.local/state/mpv/watch_later/`
- Brave is the default browser, for every link opened outside a browser
  (terminals and herdr included) and for images and XML files, and runs the
  web apps (`webapps/`). Enter on an image in yazi opens it in
  tensaku instead, ready to mark up (the default app is the second choice in its
  open-with menu). PDFs open in zathura instead, with vim keys
  and the browser's colours around the page (`zathura/`); pages stay white,
  and <kbd>Ctrl</kbd>+<kbd>R</kbd> redraws one dark.

### Idle suspend

hypridle locks at 15 minutes, blanks the screen at 15.5 and suspends at 20, on battery and on the adapter alike, laptop and desktop the same. For a while the suspend was battery-only, which on the desktop meant never, because idling there usually means the KVM has switched to the other computer, and coming back from that suspend went wrong in two ways. Either the machine did not wake when the KVM switched back, or it woke and the monitor found no signal. Each is now fixed where it happens.

Not waking was USB. The kernel leaves wakeup off on hubs and on any keyboard that is not a boot-protocol one, and the Lily58 is not, so a keypress could not wake it. Switching the KVM back could not either: the KVM unplugs its whole hub from the root port and plugs it back in, and xhci only arms wake-on-connect for a root hub that is itself allowed to wake. `install.sh` writes `/etc/udev/rules.d/90-usb-wakeup.rules`, which enables wakeup on every hub (root hubs included) and on every device with a HID interface. A bumped mouse wakes the machine too, which is what a desktop is expected to do.

Waking to no picture had two causes. One was the GPU: nvidia-utils ships `nvidia-suspend`, `nvidia-resume` and `nvidia-hibernate` but leaves them disabled, and without them the driver uses its in-kernel save and restore, which NVIDIA documents as not covering UVM. `nvidia_uvm` is loaded here for Sunshine and Docker, and some resumes from that path never came back at all. `install.sh` enables the three units on any machine that has them. The other was hypridle: its `dpms on` fired only on input, and a wake is not input, so the panel stayed off after a resume and the monitor, newly reconnected through the KVM, saw nothing and went back to sleep. `after_sleep_cmd` now turns it on as soon as the machine is up.

The first real test then found a third failure: the machine woke through the KVM and hyprlock died under the lock, leaving Hyprland's "lockscreen app died" screen, which is only recoverable from a tty. The cause was a `pkill -USR2 hyprlock` in `after_sleep_cmd`: the hyprlock that `before_sleep_cmd` starts only gets to run after the wake, and a USR2 that reaches it before it installs its handler kills it. That line is gone. As a net for whatever kills it next, everything that locks goes through `hypr/.config/hypr/scripts/lock.sh`, which relaunches hyprlock until it exits from a real unlock, and `misc.allow_session_lock_restore` lets the relaunched one take over the orphaned lock. hyprlock's output goes to the journal under `hyprlock`.

The move to a B550M AORUS ELITE added a failure of the opposite kind: `systemctl suspend` entered S3 and woke in the same second, with nothing touched. The board's AMD GPP root ports (GPP0 holds the NVMe, GPP8 the GPU) raise a wake as it goes down, a known Gigabyte firmware bug. `install.sh` writes `/etc/udev/rules.d/90-pci-gpp-wakeup.rules`, which disables wakeup on those ports by PCI ID. Nothing legitimate wakes the machine through them, and USB wake lives on its own controllers, so the keyboard and the KVM still bring it back. `cat /proc/acpi/wakeup` shows the result: GPP0 and GPP8 `disabled`, XHC0 and PTXH `enabled`.

The lid is separate and still `lid.sh`'s call: with no external monitor it locks, then suspends on battery and stays up on the adapter.

### Leftovers worth removing

Superseded packages that may still be installed from earlier runs. Nothing
depends on them and `install.sh` no longer pulls them in:

```bash
sudo pacman -Rns rofi rofi-calc anyrun cliphist pcmanfm tmux waybar chromium-widevine qutebrowser
```

`chromium-widevine` was the qutebrowser web apps' DRM copy; on Brave they use
Brave's own. qutebrowser itself went because Google refuses to sign in from its
embedded Chromium; its config is gone from the repo, and what it left in
`~/.config`, `~/.local/share` and `~/.cache` under `qutebrowser/` can be
deleted with it.

`mako` and `dunst` belong on that list too, but `install.sh` removes them itself
-- they would otherwise steal the notification bus name from quickshell at
login, see section 6. `grub-btrfs` and `grub` are the same case, removed by
`install.sh` -- see section 9 for why they were never doing anything.

Fingerprint unlock was here and is gone: it made fresh installs fail in ways the
reader was never worth. A machine that ran the old `install.sh` still has the
stack on it, and nothing left in this repo talks to it -- `hyprlock.conf` is back
to a commented-out `auth:fingerprint` block:

```bash
sudo pacman -Rns fprintd
yay -Rns fprintd-clients-git open-fprintd python-validity   # only if it was a Validity 009x
```

If something breaks after a system update, this file is the single source of
truth for restoring expected behavior.
