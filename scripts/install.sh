#!/usr/bin/env bash
# Installs kilimanjaro from the Cartography ISO onto a whole disk, erasing everything on it.
# The layout comes from modules/hosts/kilimanjaro/disko.nix; see --help.
set -euo pipefail

# Settings, then the options parse_arguments fills in.
HOST="kilimanjaro"
SRC="/etc/cartography"
WORK="/tmp/config"
# Must match `passwordFile` in disko.nix; /tmp is RAM on the ISO, so the passphrase never reaches a disk.
LUKS_KEY="/tmp/luks.key"
# The layout needs 101 GB before data, so a smaller disk is almost certainly the wrong one, such as the USB stick.
MIN_DISK_BYTES=120000000000
# The ISO turns on nix-command and flakes in its nix.conf (modules/images/iso.nix), so no command here passes them.
# The same disko release disko-install was fetched from; it is not on the ISO.
DISKO="github:nix-community/disko/latest"
DISK=""
AGE_KEY=""; NO_KEY=0; DRY_RUN=0; CACHE=""

main() {
  parse_arguments "$@"
  start_log
  check_environment
  check_target_disk
  check_age_key
  check_cache
  prepare_work
  check_disk_matches_layout
  read_luks_passphrase
  confirm_erase
  install_system

  if [ "$DRY_RUN" -eq 1 ]; then
    say "Dry run only — nothing was written. Re-run without --dry-run."
    return
  fi

  shred -u "$LUKS_KEY" 2>/dev/null || rm -f "$LUKS_KEY"
  show_done
}

# ─── Shared helpers ─────────────────────────────────────────────────────────

# Step headings, warnings and fatal errors, coloured so they stand out in the install log.
say() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
warn() { printf '\n\033[1;33mWARNING: %s\033[0m\n' "$*" >&2; }
die() { printf '\n\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

# Prints the help text and exits with $1.
usage() {
  cat <<'EOF'
Install the kilimanjaro configuration onto a whole disk.

    sudo cartography-install --key /run/key.txt --cache /run/cache /dev/nvme0n1
    sudo cartography-install --key /run/key.txt --cache /run/cache --dry-run /dev/nvme0n1

DESTRUCTIVE: every partition on the disk is erased. The new
layout (ESP, root, encrypted swap, encrypted data) comes from
modules/hosts/kilimanjaro/disko.nix, and partitions are found by name, so the
installed system needs no machine-specific IDs.

  DISK        the whole disk to erase, named explicitly; there is no default
  --key FILE  the sops age key, copied to /var/lib/sops-nix/key.txt
  --no-key    install without it; the real passwords will not decrypt
  --cache DIR a local package cache exported from the old system before wiping,
              so unfree packages (NVIDIA, the patched kernel, Steam) are copied, not
              rebuilt; a corrupt or missing file falls back to download or build
  --dry-run   list what would be downloaded and built, and write nothing to disks

The system is built straight onto DISK after it is formatted, so no swap drive
is needed. All output is also written to install.log beside the --cache folder
(or /tmp).

FORCE=1 skips the ERASE prompt. Background: docs/ISO.md.
EOF
  exit "${1:-0}"
}

# ─── Checks before anything is written ──────────────────────────────────────

# Fills the options above from the command line.
parse_arguments() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --key)  AGE_KEY="${2:?--key needs a file}"; shift ;;
      --no-key) NO_KEY=1 ;;
      --cache) CACHE="${2:?--cache needs a folder}"; shift ;;
      --dry-run) DRY_RUN=1 ;;
      -h|--help) usage 0 ;;
      -*) die "unknown option: $1 (try --help)" ;;
      *)  [ -n "$DISK" ] && die "two disks given: $DISK and $1"; DISK="$1" ;;
    esac
    shift
  done
}

# Copies all output to install.log beside the cache, or /tmp without one, so a crash leaves a record.
start_log() {
  local dir=/tmp
  [ -z "$CACHE" ] || dir="$(dirname "$(realpath -m "$CACHE")")"
  LOG="$dir/install.log"
  exec > >(tee -a "$LOG") 2>&1
  say "Logging to $LOG ($(date))"
}

# Refuses to run without root, outside the ISO, from inside /mnt, or on a BIOS boot.
check_environment() {
  [ "$(id -u)" -eq 0 ] || die "run me with sudo"

  [ -d "$SRC" ] || die "$SRC not found — this is not the Cartography installer ISO.
Running this on an installed system would erase it, so I am stopping."

  case "$(realpath "$0")" in
    /mnt/*) die "this script is running from $(realpath "$0"), inside the install
target. /mnt gets unmounted and overwritten. Mount your share somewhere else,
e.g. /run/share, and run it from there." ;;
  esac

  [ -d /sys/firmware/efi ] || die "this machine booted in BIOS/legacy mode, and the
config uses systemd-boot, which needs UEFI. Check the firmware setting."
}

# Requires a named, whole, large-enough disk with nothing mounted from it outside /mnt.
check_target_disk() {
  [ -n "$DISK" ] || die "name the disk to erase, e.g. sudo cartography-install --key /run/key.txt /dev/nvme0n1"
  [ -b "$DISK" ] || die "$DISK is not a block device"
  [ "$(lsblk -ndo TYPE "$DISK")" = "disk" ] || die "$DISK is not a whole disk. Pass the disk, e.g. /dev/nvme0n1, not a partition."

  local bytes
  bytes="$(lsblk -ndbo SIZE "$DISK")"
  [ "$bytes" -ge "$MIN_DISK_BYTES" ] || die "$DISK is only $((bytes / 1000000000)) GB. The layout needs at
least 120 GB, so this is probably the wrong disk, such as the USB stick."

  # Leftovers from an earlier attempt live under /mnt; anything else mounted, like the ISO stick, means the wrong disk.
  local target source
  while read -r target source; do
    case "$source" in
      "$DISK"*)
        case "$target" in
          /mnt|/mnt/*) umount -R "$target" 2>/dev/null || true ;;
          *) die "$source is mounted at $target, so $DISK is in use. Is this the ISO stick?" ;;
        esac ;;
    esac
  done < <(findmnt -rno TARGET,SOURCE | sort -r)

  # Active swap or an unlocked LUKS container would make wipefs fail halfway, with the disk half erased.
  if lsblk -nrpo TYPE,MOUNTPOINTS "$DISK" | grep -qE '^crypt |\[SWAP\]'; then
    die "$DISK has active swap or an unlocked LUKS container, and wiping would stop
halfway. Release them first, then re-run:
  sudo swapoff -a; sudo cryptsetup close swap; sudo cryptsetup close data"
  fi
}

# Requires the age key, because without it activation stops before creating users.
check_age_key() {
  if [ "$NO_KEY" -eq 1 ]; then
    warn "--no-key given. The first activation will fail to decrypt, and both
accounts will fall back to the public bootstrap password at best."
  else
    [ -n "$AGE_KEY" ] || die "no --key given. sops-nix needs the age key on the
machine *before* the first activation, or it cannot decrypt the real passwords
and activation stops before creating users. Pass --key FILE, or --no-key if you
genuinely mean to install without secrets."
    [ -f "$AGE_KEY" ] || die "--key $AGE_KEY does not exist. Copy the age key there first; see
docs/ISO.md, \"Place the age key\"."
  fi
}

# Requires --cache to be a Nix package cache, and warns without one, since unfree packages then come from their vendors or a build.
check_cache() {
  if [ -n "$CACHE" ]; then
    [ -f "$CACHE/nix-cache-info" ] || die "$CACHE is not a Nix package cache. Make one on the old system
before wiping: nix copy --to file:///path/to/cache /run/current-system"
  else
    warn "no --cache. Unfree packages (NVIDIA, the patched kernel, Steam) are not on
cache.nixos.org, so they are downloaded from their vendors or built from source;
an old version a vendor has removed fails to download. See docs/ISO.md,
\"Prepare the cache drive, before wiping\"."
  fi
}

# ─── Preparing the install ──────────────────────────────────────────────────

# Copies the read-only flake to $WORK and points the private input at the copy carried in the ISO.
prepare_work() {
  say "Copying the flake somewhere writable ($SRC is a read-only store path)"
  rm -rf "$WORK"
  mkdir -p "$WORK"
  # The trailing /. copies what the $SRC symlink points to, not the symlink, which would stay read-only.
  cp -r "$SRC/." "$WORK/"
  # `result` links to a 1.4 GB ISO, and /tmp here is RAM.
  rm -f "$WORK/result"
  chmod -R u+w "$WORK"

  # The ISO has no SSH key for the git+ssh input, and flake.lock alone still needs a fetch.
  if [ -e /etc/cartography-private ]; then
    # readlink -f, because a path: input copies a symlink as-is and fails an hour later in the sandbox.
    local private_tree
    private_tree="$(readlink -f /etc/cartography-private)"
    say "Repointing the 'private' input at $private_tree"
    sed -i \
      "s|url = \"git+ssh://git@github.com/[^\"]*cartography-private[^\"]*\"|url = \"path:$private_tree\"|" \
      "$WORK/flake.nix"
    grep -q "path:$private_tree" "$WORK/flake.nix" ||
      die "failed to rewrite the 'private' input in $WORK/flake.nix.
Check the url= line there by hand: evaluation will fail on SSH without it."
    # The URL changed, so re-lock only that input; it is local, so no network is needed.
    nix flake update private --flake "$WORK"
  else
    warn "/etc/cartography-private is not in this image, so the 'private' input
will be fetched over SSH — which a live ISO cannot do. If evaluation fails with
'Permission denied (publickey)', rebuild the ISO from a checkout whose iso.nix
carries it."
  fi
}

# Requires DISK to be the disk disko.nix names, since disko formats that one, not the argument.
check_disk_matches_layout() {
  local layout_disk
  layout_disk="$(nix eval --raw "$WORK#nixosConfigurations.$HOST.config.disko.devices.disk.main.device")"
  [ "$(realpath "$DISK")" = "$(realpath "$layout_disk")" ] || die "you named $DISK, but
modules/hosts/kilimanjaro/disko.nix formats $layout_disk. Name that disk, or change disko.nix."
}

# Asks once for the LUKS passphrase shared by swap and data, unless $LUKS_KEY already holds it.
read_luks_passphrase() {
  if [ ! -f "$LUKS_KEY" ]; then
    say "LUKS passphrase — used for both the swap and data containers"
    printf 'Passphrase: '; read -rs pass1; echo
    printf 'Again: ';      read -rs pass2; echo
    [ "$pass1" = "$pass2" ] || die "passphrases do not match"
    [ -n "$pass1" ] || die "empty passphrase"
    ( umask 077; printf '%s' "$pass1" > "$LUKS_KEY" )
    unset pass1 pass2
    warn "Forgetting this passphrase is unrecoverable. It should already be in
Proton Pass, with Proton's recovery phrase on paper."
  else
    say "Using the passphrase already at $LUKS_KEY"
  fi
}

# Shows the disk and asks for ERASE, unless FORCE=1 or this is a dry run.
confirm_erase() {
  say "Target disk: $DISK   Host: $HOST"
  lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,PARTLABEL "$DISK"

  if [ "$DRY_RUN" -eq 0 ] && [ "${FORCE:-0}" != "1" ]; then
    printf '\nEverything on %s will be destroyed.\nType ERASE to continue: ' "$DISK"
    read -r reply
    [ "$reply" = "ERASE" ] || die "aborted"
  fi
}

# ─── Writing the disk ───────────────────────────────────────────────────────

# Formats and mounts DISK, then builds the system straight into its store; the wipe is the first step that writes.
install_system() {
  # A corrupt or missing cache file is downloaded or built instead of stopping the install.
  local opts=(--option fallback true)
  # The cache is unsigned; signature checks are off for this one install, whose only added source is your own drive.
  [ -z "$CACHE" ] || opts+=(--option extra-substituters "file://$(realpath "$CACHE")" --option require-sigs false)

  if [ "$DRY_RUN" -eq 1 ]; then
    say "What the install would download and build (dry run, writes nothing)"
    nix build --dry-run "${opts[@]}" \
      "$WORK#nixosConfigurations.$HOST.config.system.build.toplevel"
    say "Building the disko format script (dry run, does not run it)"
    nix run "$DISKO" -- --dry-run --mode format,mount --flake "$WORK#$HOST"
    return
  fi

  wipe_disk
  say "Formatting and mounting $DISK at /mnt"
  nix run "$DISKO" -- --mode format,mount --flake "$WORK#$HOST"

  # sops-nix needs the key before nixos-install's first activation, or users are not created.
  [ "$NO_KEY" -eq 1 ] || install -D -m 0400 "$AGE_KEY" /mnt/var/lib/sops-nix/key.txt

  # Building into /mnt keeps the 22 GB system out of the RAM-backed live store (postmortem D4).
  say "Installing onto $DISK; the system is built and copied into /mnt, not RAM"
  nixos-install --root /mnt --flake "$WORK#$HOST" --no-root-passwd --no-channel-copy "${opts[@]}"
}

# Removes old LUKS headers and filesystems, since disko reuses them and a re-run then fails on the passphrase two hours in.
wipe_disk() {
  local dev type
  while read -r dev type; do
    [ "$type" = "part" ] || continue
    say "Wiping signatures on $dev"
    wipefs -a "$dev"
  done < <(lsblk -lnpo NAME,TYPE "$DISK")
  say "Wiping the partition table on $DISK"
  wipefs -a "$DISK"
}

# Prints what to check on the first boot.
show_done() {
  say "Done. Remove the USB stick, then: reboot

Check on the first boot:
  1. you are asked for the LUKS passphrase once, before the login screen
  2. the *real* password logs you in; the public bootstrap one should never work
  3. the firmware boots straight into systemd-boot, with no Windows entry"
}

main "$@"
