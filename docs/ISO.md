# 💿 Reinstalling kilimanjaro from a USB stick 🗻

This is how I redraw the laptop from nothing: a live NixOS image with this whole configuration inside it. Boot it,
run one command, and the machine is rebuilt from the flake without cloning anything. If the laptop will not boot at
all, start with [RECOVERY.md](RECOVERY.md) instead.

**What is on the stick, on top of the stock installer:** the Spanish keyboard and locale, this flake at
`/etc/cartography`, a copy of cartography-private at `/etc/cartography-private`, and `cartography-install`.

| File                              | Role                                                       |
| --------------------------------- | ---------------------------------------------------------- |
| `modules/images/iso.nix`          | builds the image, from its own `iso` tag                   |
| `scripts/install.sh`              | the installer, shipped as `cartography-install`            |
| `modules/base/system/locale.nix`  | Spanish locale, written to both the `nixos` and `iso` tags |
| `modules/base/system/console.nix` | Spanish keyboard, likewise                                 |

---

## 🔨 1. Build the ISO

**On the laptop, or any Linux machine with Nix and flakes:**

```bash
cd ~/Github/cartography
nix build .#iso --max-jobs 2 --cores 2
ls -lh result/iso/        # cartography-installer-26.05.<date>-x86_64-linux.iso, about 1.4 GB
```

**Check `df -h /` first.** The build needs several GB free, and `--max-jobs 2 --cores 2` keeps it from eating all
the RAM.

**The ISO is a snapshot.** The flake is copied in at build time, so change the config and rebuild the ISO to carry
the change.

---

## 🧪 2. Test it in a VM first

**The installer erases a whole disk, so prove every new ISO in a throwaway VM before the laptop.**
`scripts/test-install-vm.sh` makes one shaped like the laptop: UEFI, the target as `/dev/nvme0n1` (160 GB) and a
spare disk as `/dev/sda` (60 GB). QEMU comes from the flake's pinned nixpkgs, so nothing gets installed.

```bash
scripts/test-install-vm.sh create      # disks in ~/vm/kili-test, private to you
scripts/test-install-vm.sh boot-iso    # boots result/iso from step 1
```

**Export the package cache into the VM's shared folder first,** from the same commit as the ISO (step 4 says why):

```bash
top=$(nix build --no-link --print-out-paths .#nixosConfigurations.kilimanjaro.config.system.build.toplevel)
nix copy --to "file://$HOME/vm/kili-test/share/cache?compression=zstd" "$top"
```

Then follow steps 5 to 7 in the VM window, with `--cache /run/share/cache`. Three things differ from the laptop:

- **Memory is 8 GB** (`MEMORY=` overrides it). Do not go lower: below that, the live store runs out of inodes while
  unpacking nixpkgs, even with plenty of space.
- **The age key comes in through the shared folder,** not a USB stick (see "Place the age key").
- **The keyboard is Spanish,** so `-` and `/` are where the Spanish layout puts them.

**After the install, boot what it installed and run step 7's checks there:**

```bash
scripts/test-install-vm.sh boot-disk
```

Then run `boot-iso` and install **again** over the first install. The second run proves the wipe clears old LUKS
containers, which is the state the laptop's disk will be in. Finally:

```bash
scripts/test-install-vm.sh destroy     # deletes the disks, which hold the age key
```

Hyprland may not start in the VM, which has no real GPU. Use a TTY for the checks (`Ctrl+Alt+F2`, after
`Ctrl+Alt+G` if QEMU's window has the keyboard). A desktop is a bonus, not part of the test.

---

## 💾 3. Write it to a USB stick

**This erases the stick completely, and naming the wrong device destroys whatever is on it.** Find the stick by size
with `lsblk` (a 16 GB stick shows as about 14.9G), and use the **whole disk**, like `/dev/sdb`, not a partition like
`/dev/sdb1`:

```bash
lsblk
sudo dd if=result/iso/*.iso of=/dev/sdb bs=4M status=progress conv=fsync
```

---

## 📦 4. Prepare the cache drive, before wiping

**Bring a second USB drive of 16 GB or more, prepared on the old system while it still runs.** It carries a package
cache of that system. NVIDIA, the patched kernel, Steam and other unfree packages are not on `cache.nixos.org`, so
without it they are downloaded from their vendors or built from source, and a vendor that has removed an old
version makes the download fail. No swap is needed: the system is built straight onto the target disk.

**Commit and switch first,** so the running system is the one you are about to install; the cache only helps for
packages that match. Then, with the drive as `/dev/sdX` (**this erases it**):

```bash
sudo parted /dev/sdX -- mklabel gpt mkpart install-cache ext4 1MiB 100%
sudo mkfs.ext4 /dev/disk/by-partlabel/install-cache
sudo mkdir -p /run/cache && sudo mount /dev/disk/by-partlabel/install-cache /run/cache
sudo nix copy --to "file:///run/cache/cache?compression=zstd" /run/current-system
sudo umount /run/cache
```

The cache is about 8 GB. The steps use partition names rather than `/dev/sdX`, because drive letters change between
boots.

**A corrupt file in the cache is harmless.** Nix checks every package's hash, rejects a bad one and downloads or
builds it instead. To check the drive itself, unplug and replug it first: reading back straight after writing returns
the copy still in RAM, and that is how I caught a drive that silently corrupted writes.

---

## 🥾 5. Boot it

**Insert the stick, power on, press `F9` for the HP's boot menu, and pick the USB.** You land in a shell as `nixos`,
with no password.

**Get the network up.** `flake.lock` pins _which_ versions get built, not whether they have to be downloaded, and
`disko` itself is fetched at install time.

```bash
ping -c3 nixos.org      # wired usually works already
nmtui                   # Wi-Fi, if not
```

**Mount the cache drive** (in the VM, skip this; the cache is already in the share):

```bash
sudo mkdir -p /run/cache && sudo mount /dev/disk/by-partlabel/install-cache /run/cache
```

### Place the age key

**Copy the sops age key from Proton Pass onto the live system, into RAM:**

```bash
sudo install -m 600 /path/to/key.txt /run/key.txt
```

In the VM, put the key in `~/vm/kili-test/share/` on the host first; that folder appears read-only inside:

```bash
sudo mkdir -p /run/share
sudo mount -t 9p -o trans=virtio share /run/share
sudo install -m 600 /run/share/key.txt /run/key.txt
```

---

## 🏗️ 6. Install

**Read the plan first, then run it for real:**

```bash
sudo cartography-install --key /run/key.txt --cache /run/cache/cache --dry-run /dev/nvme0n1   # read the plan
sudo cartography-install --key /run/key.txt --cache /run/cache/cache /dev/nvme0n1
```

In the VM, use `--cache /run/share/cache`. `--dry-run` lists what would be downloaded and built, without building.
Everything is also logged to `install.log` beside the cache folder.

**Everything on the disk is erased, and the disk must be named; there is no default.** Before it writes anything,
the installer:

1. Refuses unless it is running from this ISO, as root, booted in UEFI mode, and not from inside `/mnt`.
2. Refuses a partition, a disk under 120 GB, a disk with anything mounted outside `/mnt` (such as the ISO stick), or
   active swap or unlocked LUKS on the disk.
3. Requires `--key`, because without the age key activation stops before users are created. `--no-key` overrides it.
4. Checks `--cache` is a package cache, and warns without one.
5. Copies the flake to `/tmp/config` and points the `private` input at the copy on the ISO, since the live system has
   no SSH key. Refuses a disk other than the one `modules/hosts/kilimanjaro/disko.nix` names.
6. Asks once for the LUKS passphrase, shared by swap and data.
7. Shows the disk and asks you to type `ERASE` (`FORCE=1` skips this).

Then it wipes every signature on the disk, so no old LUKS header is reused, runs `disko` to partition, format and
mount it at `/mnt`, copies the age key in, and runs `nixos-install`, which builds the system straight into `/mnt`
rather than the RAM-backed live store. When it is done:

```bash
sudo reboot
```

Remove the USB stick as it restarts.

---

## 🌅 7. After the first boot

**Check, in order:**

1. you are asked for the LUKS passphrase once, before the login screen;
2. the _real_ password logs you in, and the bootstrap one never should;
3. the firmware boots straight into systemd-boot, with no Windows entry.

**Then get a working copy of the config:**

```bash
git clone git@github.com:laresmaz/cartography.git ~/Github/cartography
cd ~/Github/cartography && git config core.hooksPath scripts/hooks
```

Nothing machine-specific needs copying back: partitions are found by name, and the committed
`hardware-configuration.nix` already describes this laptop. From here on, the normal workflow is `nixos-commit`.

---

## 💡 Good to know

**The stick carries private files.** It holds a copy of cartography-private, personal photos included, readable by
anyone who boots it. Keep it in a drawer, not in a bag.

**An ISO built without cartography-private installs locked accounts.** `nix build .#iso --override-input private
./private-fallback` works, but every account is locked (search the tree for `CHANGE ME`). The real passwords only
come from sops once the age key and the private repo are in place.

**Eluney and I share one bootstrap password** from cartography-private, used only when the real, sops-encrypted
one cannot be decrypted. An ISO on its own carries no age key, so a key-less install has the bootstrap passwords and
nothing else.

**`cartography-install` only knows kilimanjaro.** A second machine needs its own host under `modules/hosts/`, built
the way kilimanjaro's is, and a hand-run install with `#<newname>`.

**`flake.lock` names the private repo.** Its name and a revision are public; nothing else leaks.
