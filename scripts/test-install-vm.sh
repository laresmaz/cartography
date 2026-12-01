#!/usr/bin/env bash
# Runs a throwaway QEMU VM shaped like kilimanjaro (UEFI, NVMe target), to test the installer ISO before a real reinstall.
# QEMU and the UEFI firmware come from this flake's pinned nixpkgs, so nothing needs installing; see docs/ISO.md Step 2.
set -euo pipefail

# Settings; each can be overridden from the environment.
REPO="$(cd "$(dirname "$0")/.." && pwd)"
VM_DIR="${VM_DIR:-$HOME/vm/kili-test}"
ISO="${ISO:-$REPO/result/iso}"
MEMORY="${MEMORY:-8G}"
CPUS="${CPUS:-4}"
# install.sh refuses a target under 120 GB; qcow2 only takes the space that is written.
TARGET_SIZE=160G
SCRATCH_SIZE=60G
SSH_PORT=2224
QEMU_DISPLAY="${QEMU_DISPLAY:-gtk}"

main() {
  case "${1:-}" in
    create) create_vm ;;
    boot-iso) boot_vm iso ;;
    boot-disk) boot_vm disk ;;
    destroy) destroy_vm ;;
    -h|--help) usage 0 ;;
    *) usage 2 ;;
  esac
}

# Step headings and fatal errors, coloured so they stand out.
say() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
die() { printf '\n\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

# Prints the help text and exits with $1.
usage() {
  cat <<EOF
Test the Cartography installer in a VM before reinstalling the laptop.

    scripts/test-install-vm.sh create      make the disks in $VM_DIR
    scripts/test-install-vm.sh boot-iso    boot the installer ISO
    scripts/test-install-vm.sh boot-disk   boot the installed disk, as after a real install
    scripts/test-install-vm.sh destroy     delete the VM, including any age key in it

In the VM the target is /dev/nvme0n1 and a spare scratch disk is
/dev/sda, as on the laptop. Files put in $VM_DIR/share appear read-only in the VM:
  sudo mkdir -p /run/share && sudo mount -t 9p -o trans=virtio share /run/share
SSH to the live ISO, after passwd and starting sshd: ssh -p $SSH_PORT nixos@127.0.0.1

Overrides: VM_DIR, ISO (file or folder), MEMORY, CPUS, QEMU_DISPLAY (gtk, none).
EOF
  exit "$1"
}

# Builds QEMU and the UEFI firmware from the pinned nixpkgs; cached after the first run.
resolve_tools() {
  local pkgs="$REPO#nixosConfigurations.kilimanjaro.pkgs"
  qemu="$(nix build --no-link --print-out-paths "$pkgs.qemu_kvm^out")"
  ovmf="$(nix build --no-link --print-out-paths "$pkgs.OVMF.fd")"
}

# ─── create ─────────────────────────────────────────────────────────────────

# Makes the target and scratch disks, the shared folder, and a writable copy of the UEFI variables.
create_vm() {
  [ ! -e "$VM_DIR" ] || die "$VM_DIR already exists. Run destroy first, or set VM_DIR."
  resolve_tools
  say "Creating the VM in $VM_DIR"
  # Private to you: the share and the installed disk will hold the age key.
  umask 077
  mkdir -p "$VM_DIR/share"
  # On btrfs, copy-on-write fragments disk images badly; harmless elsewhere.
  chattr +C "$VM_DIR" 2>/dev/null || true
  "$qemu/bin/qemu-img" create -q -f qcow2 "$VM_DIR/target.qcow2" "$TARGET_SIZE"
  "$qemu/bin/qemu-img" create -q -f qcow2 "$VM_DIR/scratch.qcow2" "$SCRATCH_SIZE"
  # The installer writes a boot entry here; a writable copy keeps it across reboots, as NVRAM does.
  install -m 644 "$ovmf/FV/OVMF_VARS.fd" "$VM_DIR/OVMF_VARS.fd"
  say "Done. Next: scripts/test-install-vm.sh boot-iso"
}

# ─── boot ───────────────────────────────────────────────────────────────────

# Starts the VM from the ISO or from the installed disk.
boot_vm() {
  [ -f "$VM_DIR/target.qcow2" ] || die "no VM in $VM_DIR. Run create first."
  resolve_tools
  # QEMU options are comma-separated by design.
  # shellcheck disable=SC2054
  local args=(
    -enable-kvm -machine q35 -cpu host -smp "$CPUS" -m "$MEMORY"
    -drive "if=pflash,format=raw,readonly=on,file=$ovmf/FV/OVMF_CODE.fd"
    -drive "if=pflash,format=raw,file=$VM_DIR/OVMF_VARS.fd"
    -drive "if=none,id=target,format=qcow2,discard=unmap,file=$VM_DIR/target.qcow2"
    -device "nvme,serial=kilitest,drive=target"
    -device ahci,id=ahci
    -drive "if=none,id=scratch,format=qcow2,discard=unmap,file=$VM_DIR/scratch.qcow2"
    -device "ide-hd,drive=scratch,bus=ahci.0"
    -nic "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:$SSH_PORT-:22"
    -virtfs "local,path=$VM_DIR/share,mount_tag=share,security_model=none,readonly=on"
    -device virtio-vga -display "$QEMU_DISPLAY"
    -monitor "unix:$VM_DIR/monitor.sock,server,nowait"
  )
  if [ "$1" = iso ]; then
    # bootindex=0 puts the ISO ahead of the boot entry a previous install left in the UEFI variables.
    args+=(-drive "if=none,id=cd,media=cdrom,format=raw,readonly=on,file=$(iso_file)"
      -device "ide-cd,drive=cd,bus=ahci.1,bootindex=0")
  fi
  say "Booting from the $1 (close the window or run poweroff in the VM to stop)"
  # An inherited LD_LIBRARY_PATH can load libraries built against another glibc, and QEMU then fails to start.
  exec env -u LD_LIBRARY_PATH "$qemu/bin/qemu-system-x86_64" "${args[@]}"
}

# Prints the ISO path, accepting either the file or the folder nix build leaves.
iso_file() {
  if [ -f "$ISO" ]; then
    echo "$ISO"
    return
  fi
  local found=("$ISO"/*.iso)
  [ -f "${found[0]}" ] || die "no ISO at $ISO. Build one: nix build .#iso"
  echo "${found[0]}"
}

# ─── destroy ────────────────────────────────────────────────────────────────

# Deletes the VM folder, refusing anything that does not look like one.
destroy_vm() {
  [ -f "$VM_DIR/target.qcow2" ] || die "$VM_DIR does not look like a test VM, so I am not deleting it."
  # Only the key is secret; shredding the 8 GB package cache too would take many minutes for nothing.
  shred -u "$VM_DIR/share/key.txt" 2>/dev/null || true
  rm -rf -- "$VM_DIR"
  say "Deleted $VM_DIR"
}

main "$@"
