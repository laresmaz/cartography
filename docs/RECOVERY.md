# 🚑 When kilimanjaro will not boot 🗻

The steps for the worst day. I wrote them after a stray `mkswap` destroyed a LUKS header and nobody noticed for
36 hours. **Read "Before you need this" today.** It is the part that keeps the rest of this page reachable when the
laptop is the thing that is broken.

The installer has its own guide: [ISO.md](ISO.md).

---

## 🎒 Before you need this

**You cannot run `pass-cli` on a machine that will not boot.** The LUKS passphrase, the header backups and the age
key all live in Proton Pass, and every one of them is fetched from a working computer. So the recovery kit is three
things, and you need all three:

| Bring                                                | Why                                                                |
| ---------------------------------------------------- | ------------------------------------------------------------------ |
| **A second device with Proton Pass** (phone, tablet) | To read the passphrase and download the header; the phone app can  |
| **A NixOS live USB**                                 | A shell with `cryptsetup` on the broken machine                    |
| **Proton's recovery phrase and 2FA codes, on paper** | Signing in on the second device is its own single point of failure |

**Test the kit on a quiet day.** Open Proton Pass on your phone, find `kilimanjaro — LUKS header — data`, and check
you can download the file and share it. Finding out a 16 MiB attachment will not come through a hotspot is a Tuesday
job, not a recovery job.

**What each Proton Pass item unlocks:**

| Item                                   | Unlocks                                                | Without it                                                            |
| -------------------------------------- | ------------------------------------------------------ | --------------------------------------------------------------------- |
| **LUKS passphrase**                    | `nixos-data` and `nixos-swap` at every boot            | The data partition is unreadable, permanently; there is no reset      |
| **`kilimanjaro` age key**              | sops secrets, so the real account passwords            | Activation cannot decrypt; you boot on the bootstrap password instead |
| **`kilimanjaro — LUKS header — data`** | Repairing a corrupted header on `nixos-data`           | A corrupted header is unrecoverable, _even with the right passphrase_ |
| **`kilimanjaro — LUKS header — swap`** | The same, for `nixos-swap`                             | Encrypted swap breaks; the system still boots                         |
| **Bootstrap password** (also on paper) | The initrd emergency shell, and login when sops failed | No way into a half-broken boot                                        |

**The header and the passphrase are different things, and neither replaces the other.** The passphrase opens a
keyslot in the header, and the header holds the master key that actually encrypts your data. Destroy the header and
the right passphrase decrypts nothing. That is why the header backups exist.

**I keep the headers in Proton Pass on purpose, and it is a trade.** One vault compromise now gives away the header _and_
the passphrase. Header corruption has already happened on this machine; a vault compromise has not, and a backup you
cannot reach in an emergency is not a backup. If that trade ever stops being acceptable, move the headers to a
separate vault, not back onto the laptop.

---

## 🔍 Work out what actually broke

**Read the failed boot's own journal first, from the live USB.** Different failures look alike on screen and need
completely different fixes, and the disk is readable even when the system on it will not start:

```bash
sudo mount /dev/disk/by-partlabel/nixos-root /mnt
sudo journalctl -D /mnt/var/log/journal -b -1 -p err --no-pager | tail -40
```

**Then match the message to the stage:**

| It says                                                     | Stage | It is about                                                 |
| ----------------------------------------------------------- | ----- | ----------------------------------------------------------- |
| `waiting for device …`, `Can't lookup blockdev`             | 1     | device paths in `disko.nix`: the device does not exist      |
| `Failed to load LUKS superblock … Invalid argument`         | 1     | **a corrupted header: go to "Restoring a LUKS header"**     |
| `No key available with this passphrase`                     | 1     | the wrong passphrase, _or_ a header from a different format |
| `Cannot open access to console, the root account is locked` | 2     | mounts or activation, not disks                             |
| `Timed out waiting for /dev/mapper/data`                    | 1     | the container did not open: header or passphrase            |

**Try an older generation in the boot menu before anything invasive.** systemd-boot keeps the last ten. A
generation that boots is worth more than a clever fix.

---

## 🩹 Restoring a LUKS header

**`luksHeaderRestore` overwrites, and there is no undo unless you make one.** Do these in order and do not skip step 2.

**1. Get the header out of Proton Pass, on your phone or another machine, not the broken one.** Open
`kilimanjaro — LUKS header — data` and download its attachment as `data-header.img`. Copy it to a USB stick, then into the live session, and check it before
going near the disk:

```bash
sha256sum data-header.img        # compare with the checksum in the Proton Pass item's note
sudo cryptsetup luksDump --header data-header.img | head -20
```

You want `Version: 2` and a list of keyslots. If `luksDump` cannot read the file, it is damaged, and restoring it
would make things **worse**.

**2. Back up the broken header first.** A wrong diagnosis is only recoverable if you did this.
`luksHeaderBackup` may fail on a badly damaged header, so fall back to `dd`; a LUKS2 header is the first 16 MiB:

```bash
sudo cryptsetup luksHeaderBackup /dev/disk/by-partlabel/nixos-data \
  --header-backup-file /tmp/broken-header.img \
  || sudo dd if=/dev/disk/by-partlabel/nixos-data of=/tmp/broken-header.img bs=1M count=16

# /tmp is RAM on the live USB, so copy it off before rebooting
cp /tmp/broken-header.img /run/media/*/           # or scp it somewhere
```

**3. Test the passphrase against the backup, without touching the disk.** This tells you whether the restore will
work before it becomes irreversible. `--header` reads the backup file while the partition supplies the data, and
`--test-passphrase` creates no mapping:

```bash
sudo cryptsetup open --test-passphrase \
  --header data-header.img \
  /dev/disk/by-partlabel/nixos-data \
  && echo "HEADER GOOD — the restore will work" \
  || echo "STOP — this header does not match this partition or this passphrase"
```

If it fails, **do not restore.** The file is for the other partition, or it predates a `luksFormat`, and restoring
it would overwrite a header that might still have been repairable.

**4. Restore, onto the matching partition.** `data-header.img` on `nixos-swap` locks you out of swap, and the other
way round.

```bash
sudo cryptsetup luksHeaderRestore /dev/disk/by-partlabel/nixos-data \
  --header-backup-file data-header.img
```

**5. Check it opens, and only then reboot.**

```bash
sudo cryptsetup open /dev/disk/by-partlabel/nixos-data data
sudo mount /dev/mapper/data /mnt
ls /mnt                                  # expect @samantha @eluney @shared @snapshots
sudo umount /mnt && sudo cryptsetup close data
```

**A restore quietly brings back old keyslots.** It puts them back exactly as they were when the backup was taken:
a passphrase you added or changed since **stops working**, and one you revoked since **works again**. So whenever you
change the LUKS passphrase, take fresh header backups the same day.

---

## 📸 Taking fresh header backups

**After any passphrase change or `luksFormat`, back up both headers and replace the copies in Proton Pass.**

```bash
cd "$(mktemp -d)"
sudo cryptsetup luksHeaderBackup /dev/disk/by-partlabel/nixos-data \
  --header-backup-file data-header.img
sudo cryptsetup luksHeaderBackup /dev/disk/by-partlabel/nixos-swap \
  --header-backup-file swap-header.img
sudo chown "$USER" ./*.img && chmod 600 ./*.img
sha256sum ./*.img                         # record these in the Proton Pass items

# Attach each file to its item in the Proton Pass app, replacing the old one, then answer y.
printf 'Both headers uploaded to Proton Pass? [y/N] ' && read -r uploaded
[ "$uploaded" = y ] && shred -u ./*.img   # do not leave them on the unencrypted /
```

**Treat the files as secrets.** A header holds the encrypted master key, so with the passphrase it is full access.
`/` is unencrypted by design, which is why the files go straight to Proton Pass and are shredded locally. The app does the upload because
`pass-cli` can download attachments but not add them.

---

## 🚪 Other ways back in

**The initrd emergency shell takes the bootstrap password.** `modules/base/security/emergency-access.nix` sets it,
console only, since the initrd has no network. A build without cartography-private turns it off.

**Root is locked in stage 2, and `passwd` will not fix that.** `users.mutableUsers = false` regenerates
`/etc/shadow` from the config on every boot, so a `passwd root` through `nixos-enter` does not survive. A stage-2 way
in has to be `users.users.root.hashedPassword` in the config.

**A missing or wrong age key is not an emergency.** sops cannot decrypt, activation warns, and both accounts fall
back to the bootstrap password. Put the key back, mode `0400`, owner root:

```bash
sudo systemd-ask-password --echo=no "kilimanjaro age key" \
  | sudo install -D -m 0400 -o root -g root /dev/stdin /var/lib/sops-nix/key.txt
sudo age-keygen -y /var/lib/sops-nix/key.txt     # public half only, safe on screen
```

**Never `cat >` the key:** the terminal echoes it, and a screen photographed while troubleshooting is exactly where
it must not appear. If it ever was, rotate it.

**NixOS missing from the firmware menu means NVRAM lost its entry.** From the live USB, check the ESP is partition
1 (`lsblk -o NAME,PARTLABEL` shows `nixos-esp`), then:

```bash
efibootmgr -c -d /dev/nvme0n1 -p 1 -L "Linux Boot Manager" \
  -l '\EFI\systemd\systemd-bootx64.efi'
```

**Rebuilding a container from scratch is for when the data is already gone.** Match `disko.nix` exactly, or the
next boot will not find it:

```bash
# data
sudo cryptsetup luksFormat --type luks2 /dev/disk/by-partlabel/nixos-data
sudo cryptsetup open /dev/disk/by-partlabel/nixos-data data
sudo mkfs.btrfs -L data /dev/mapper/data
sudo mount /dev/mapper/data /mnt
for s in @samantha @eluney @shared @snapshots; do sudo btrfs subvolume create "/mnt/$s"; done
sudo umount /mnt

# swap
sudo cryptsetup luksFormat --type luks2 /dev/disk/by-partlabel/nixos-swap
sudo cryptsetup open /dev/disk/by-partlabel/nixos-swap swap
sudo mkswap -L swap /dev/mapper/swap
```

**Then take fresh header backups straight away.** The ones in Proton Pass describe containers that no longer exist.

---

## 📌 The five lines to remember

1. **A second device, a live USB and the recovery phrase.** `pass-cli` does not run on a machine that will not boot.
2. Read the old journal first: `journalctl -D /mnt/var/log/journal -b -1 -p err`.
3. Try an older generation before anything invasive.
4. Never `luksHeaderRestore` without backing up the broken header and running `--test-passphrase` against the file.
5. New LUKS passphrase means **new header backups, the same day**.
