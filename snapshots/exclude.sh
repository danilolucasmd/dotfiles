#!/usr/bin/env bash
#
# exclude.sh: keep bulk, re-downloadable data out of every snapshot.
#
# A snapshot holds every file that existed when it was taken, so deleting a
# 200G game dump frees nothing until the last snapshot that saw it ages out:
# up to four weeks on /home. btrfs never descends into a nested subvolume when
# it snapshots the parent, so each path below is made a subvolume of its own
# and simply stops being part of any snapshot. The cost is that a mistaken
# `rm` there cannot be undone, which is why nothing irreplaceable belongs on
# this list. Steam's compatdata (Proton saves) is left out deliberately.
#
# The two halves differ because the two snapshot configs recover differently.
# /home has no rollback, only `snapshot restore-file`, so a nested subvolume
# is fine there. / is rolled back by replacing @ wholesale, and a subvolume
# nested inside @ would be left behind in the old one; root paths therefore get
# a flat top-level subvolume beside @, mounted through fstab like @log and @pkg.
#
# Run as your user, not root: the home half needs no privileges and the root
# half calls sudo. It is idempotent, and install.sh runs it on every pass.
#
# usage: exclude.sh            make each path its own subvolume
#        exclude.sh --purge    then also delete those paths from every existing
#                              snapshot, which is what actually frees the space

set -euo pipefail

HOME_PATHS=(
  Downloads
  Games
  .cache
  .docker/desktop/vms
  .local/share/Steam/steamapps/common
  .local/share/Steam/steamapps/shadercache
  .local/share/Steam/steamapps/downloading
)

# path|top-level subvolume|units to stop while the data moves
ROOT_PATHS=(
  "/var/lib/docker|@docker|docker.socket docker.service"
  "/usr/share/ollama/.ollama/models|@ollama|ollama.service"
)

die() { printf 'exclude: %s\n' "$*" >&2; exit 1; }
FAILED=0

(( EUID != 0 )) || die "run it as your user; it calls sudo for the root half"
[[ $(findmnt -no FSTYPE /) == btrfs ]] || exit 0

# Inode 256 is reserved for the root directory of a btrfs subvolume.
is_subvol() { [[ $(${2:-} stat -c %i "$1" 2>/dev/null) == 256 ]]; }

# Moving a directory out from under a running program splits its files across
# the old and new copies, so a path something holds open is skipped instead.
in_use() {
  local p=$1 sudo=${2:-}
  [[ -n $($sudo find /proc/[0-9]*/fd /proc/[0-9]*/cwd -maxdepth 1 \
    \( -lname "$p" -o -lname "$p/*" \) -print -quit 2>/dev/null) ]]
}

# The reflink copy shares extents with the original, so it is instant and costs
# no space; removing the original afterwards leaves the data in one place.
move_into() {
  local old=$1 new=$2 sudo=${3:-}
  $sudo chmod --reference="$old" "$new"
  $sudo chown --reference="$old" "$new"
  $sudo cp -a --reflink=always "$old/." "$new/" ||
    die "copying into $new failed; the original is intact at $old"
  # A tool once run with sudo (Raspberry Pi Imager, in ~/.cache) leaves
  # root-owned files the user cannot delete; the copy already holds them.
  $sudo rm -rf "$old" 2>/dev/null || sudo rm -rf "$old"
}

exclude_home() {
  local p=$HOME/$1 old
  is_subvol "$p" && return 0
  if [[ ! -e $p ]]; then
    mkdir -p "$(dirname "$p")"
    btrfs subvolume create "$p" >/dev/null
    echo "==> $p: created as a subvolume"
    return 0
  fi
  if in_use "$p"; then
    echo "!! $p is open in a running program; close it (or log out) and re-run"
    FAILED=1
    return 0
  fi
  old=$p.exclude-old
  [[ ! -e $old ]] || die "$old is left from an interrupted run; finish it by hand"
  mv "$p" "$old"
  btrfs subvolume create "$p" >/dev/null
  move_into "$old" "$p"
  echo "==> $p: moved into its own subvolume"
}

exclude_root() {
  local path=$1 name=$2 units=$3 uuid opts top old unit stopped=()
  sudo test -d "$(dirname "$path")" || return 0
  is_subvol "$path" sudo && return 0

  uuid=$(findmnt -no UUID /)
  top=$(mktemp -d)
  sudo mount -o subvolid=5 "UUID=$uuid" "$top"
  sudo test -d "$top/$name" || sudo btrfs subvolume create "$top/$name" >/dev/null
  sudo umount "$top"
  rmdir "$top"

  if [[ -z $(awk -v p="$path" '$1 !~ /^#/ && $2 == p' /etc/fstab) ]]; then
    opts=$(findmnt --fstab -no OPTIONS / | sed -E 's/(^|,)subvol(id)?=[^,]*//g; s/^,//')
    printf 'UUID=%s\t%s\tbtrfs\t%s,subvol=/%s\t0 0\n' "$uuid" "$path" "$opts" "$name" |
      sudo tee -a /etc/fstab >/dev/null
    sudo systemctl daemon-reload
  fi

  for unit in $units; do
    if systemctl is-active -q "$unit"; then
      sudo systemctl stop "$unit"
      stopped+=("$unit")
    fi
  done

  if sudo test -d "$path" && [[ -n $(sudo ls -A "$path") ]]; then
    if in_use "$path" sudo; then
      echo "!! $path is still open after stopping $units; skipped"
      FAILED=1
    else
      old=$path.exclude-old
      sudo test ! -e "$old" || die "$old is left from an interrupted run; finish it by hand"
      sudo mv "$path" "$old"
      sudo mkdir "$path"
      sudo mount "$path"
      move_into "$old" "$path" sudo
      echo "==> $path: moved into $name"
    fi
  else
    sudo mkdir -p "$path"
    sudo mount "$path"
    echo "==> $path: mounted from $name"
  fi

  for unit in "${stopped[@]}"; do sudo systemctl start "$unit"; done
}

# Snapshots are read-only, so each one is unlocked just long enough to delete
# the paths and locked again even when the delete fails.
purge_snapshot() {
  local snap=$1 rel t targets=()
  shift
  for rel in "$@"; do
    t=$snap/$rel
    sudo test -e "$t" || continue
    [[ -n $(sudo ls -A "$t" 2>/dev/null) ]] || continue
    targets+=("$t")
  done
  (( ${#targets[@]} )) || return 0
  sudo btrfs property set -ts "$snap" ro false
  sudo rm -rf "${targets[@]}" || FAILED=1
  sudo btrfs property set -ts "$snap" ro true
  echo "==> purged ${#targets[@]} path(s) from $snap"
}

purge() {
  local n rel entry home_rels=() root_rels=()
  for rel in "${HOME_PATHS[@]}"; do home_rels+=("${HOME#/home/}/$rel"); done
  for entry in "${ROOT_PATHS[@]}"; do
    entry=${entry%%|*}
    root_rels+=("${entry#/}")
  done
  for n in $(sudo ls /home/.snapshots 2>/dev/null); do
    [[ $n =~ ^[0-9]+$ ]] && purge_snapshot "/home/.snapshots/$n/snapshot" "${home_rels[@]}"
  done
  for n in $(sudo ls /.snapshots 2>/dev/null); do
    [[ $n =~ ^[0-9]+$ ]] && purge_snapshot "/.snapshots/$n/snapshot" "${root_rels[@]}"
  done
  echo "==> btrfs frees the space in the background over the next minute or so"
}

for rel in "${HOME_PATHS[@]}"; do exclude_home "$rel"; done

pending=()
for entry in "${ROOT_PATHS[@]}"; do
  IFS='|' read -r path name units <<<"$entry"
  sudo test -d "$(dirname "$path")" && ! is_subvol "$path" sudo && pending+=("$entry")
done
if (( ${#pending[@]} )); then
  # The root half edits fstab and moves service data, so it gets a restore
  # point first, per CLAUDE.md. Absent on a fresh install before stow has run.
  command -v snapshot >/dev/null && snapshot "move docker and ollama data to their own subvolumes"
  for entry in "${pending[@]}"; do
    IFS='|' read -r path name units <<<"$entry"
    exclude_root "$path" "$name" "$units"
  done
fi

[[ ${1:-} == --purge ]] && purge
exit "$FAILED"
