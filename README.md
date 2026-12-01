# Cartography

A map of one laptop, drawn in Nix. Every package, setting and wallpaper on it comes from this flake, so the machine
can be wiped and redrawn from scratch, and occasionally is.

It is built with [flake-parts](https://flake.parts) and [import-tree](https://github.com/vic/import-tree) in the
**dendritic pattern**: files are organised by topic, not by machine, and nothing keeps a list of them.

```console
nixos-rebuild switch --flake '.#kilimanjaro'
```

---

## The territory

Machines are named after **peaks**, and throwaway things after **camps**. So far there is one peak.

| Host          | Machine                                                         | Setup                                                       |
| ------------- | --------------------------------------------------------------- | ----------------------------------------------------------- |
| `kilimanjaro` | HP Victus: Ryzen 7 6800H, Radeon 680M, RTX 3050 (PRIME offload) | systemd-boot, ext4 root, LUKS-encrypted swap and btrfs data |

Two people share it, each with their own desktop:

- **Samantha:** Hyprland with a boxed Waybar, an animated depth wallpaper with desktop widgets, Ghostty, tmux,
  Neovim and Claude Code.
- **Eluney:** GNOME dressed up as macOS (WhiteSur, a dock, blur).

A Mac (nix-darwin) and a Windows machine (NixOS-WSL) are next on the map.

---

## The private half

This repo has a sibling, **`cartography-private`**, read as the flake input `private`. Anything that is not mine to
publish, or not safe to, lives there:

- **Secrets:** sops-encrypted passwords, the rclone token for Google Drive, the Google token for the calendar widget,
  and the bootstrap password hash.
- **Faces and places:** avatars and personal photos used as wallpapers.
- **Things with a licence:** a paid pixel-cat sprite pack and a personal-use font. Both are fine to use here, and
  not fine to redistribute.
- **Big renders:** the depth wallpaper's video loops, rendered once by `nix run .#build-wallpaper`.
- **Persona prompts:** the full Claude Code agent prompts; [`modules/features/claude/agents/`](modules/features/claude/agents/)
  has public stand-ins.

Even encrypted, secrets stay out of a public history: an encryption mistake in a public repo is forever, while in a
private one it is a bad afternoon. Everything else is here, in the open.

### Building without it

You can build this flake without access to the private repo (you are not me, you are offline, or GitHub is having a
day). Point the input at the empty stand-in that ships with the repo:

```console
nix build '.#nixosConfigurations.kilimanjaro.config.system.build.toplevel' --override-input private ./private-fallback
```

`modules/flake/lib.nix` notices the secrets are missing and falls back one value at a time: the stock NixOS
wallpaper and snowflake avatar, no depth wallpaper or job-search agent, and no secrets at all.
[`private-fallback/README.md`](private-fallback/README.md) has the full list.

> [!WARNING]
> **A fallback build locks every account.** With no bootstrap password there is nothing safe to log in with, so
> each account gets `"!"` and the initrd emergency shell is off. Before installing from a fallback build, search the
> tree for `CHANGE ME` (it is in [`modules/base/system/users.nix`](modules/base/system/users.nix)) and put in your
> own password hash, or plan to log in by SSH key.

---

## How it fits together

Every `.nix` file under `modules/` is a flake-parts module, loaded by `import-tree`. Creating a file wires it in;
directory names mean nothing to the evaluator, and files starting with `_` are skipped.

Each file publishes into `flake.modules.<class>.<tag>`, where the class is `nixos` (the system) or `homeManager` (a
person), and the tag is a label a host can ask for, like `shell` or `hyprland`. Many files can write to the same tag,
and one topic that needs a system half and a home half keeps both in one file.

| Path                                    | Meaning                                                |
| --------------------------------------- | ------------------------------------------------------ |
| `flake.modules.nixos.nixos`             | the base system; every host gets it                    |
| `flake.modules.homeManager.homeManager` | the base home; every person gets it                    |
| `flake.modules.<class>.<feature>`       | an opt-in feature                                      |
| `flake.modules.<class>."users/<name>"`  | one person's account (`nixos`) or home (`homeManager`) |
| `flake.modules.<class>."hosts/<name>"`  | one machine                                            |

A host names its tags once. `loadHost` in [`modules/flake/lib.nix`](modules/flake/lib.nix) adds each tag's system
half once and its home half to every person, plus each person's own tags; a typo fails at evaluation:

```nix
modules = ["shell" "programming" "claude" "browsers" "media" "office" "plymouth" "connectivity" "shared-home"];
users = {
  samantha = ["hyprland" "passwords" "files" "gaming" "job-search"];
  eluney = ["desktop"];
};
```

The price is indirection: no single file describes a machine, so you read the tag list and grep for the tags. Home
Manager runs as a NixOS module, so there is no separate `home-manager switch`.

### The house rules

- **One topic per file,** and every file opens with a line or two saying what it is for.
- **Private files go through one helper,** `private "/path" fallback`, so the build degrades instead of breaking.
- **Config changes go through `nixos-commit`,** which tests the system before it commits and switches after.
- **Settings live where they are used.** There is no global preferences file to keep in step.
- **New files need `git add`** before Nix can see them; an untracked module simply does not exist.

---

## Layout

```
flake.nix              inputs; the outputs come from import-tree
private-fallback/      the empty stand-in for cartography-private
scripts/               install.sh (ships on the ISO), the test VM, the git hooks, publish.sh
docs/                  the installer and recovery guides, and the Google app's privacy policy
modules/
├── flake/             plumbing: lib.nix (mkSystems, loadHost, private), palettes, treefmt
├── base/              every host: Nix itself, boot, locale, networking, accounts, sops, Home Manager
├── features/          opt-in tags: shell, programming, claude, hyprland, desktop, gaming, media, …
├── images/            the installer ISO
├── hosts/             kilimanjaro: its tags, bootloader, disk layout and hardware
└── users/             samantha and eluney: accounts, homes, and what is personal to each
```

---

## Working on it

```console
nix flake check                                  # evaluate everything, run the tests and the formatter check
nixos-rebuild build --flake '.#kilimanjaro'      # build, don't activate
nixos-rebuild test  --flake '.#kilimanjaro'      # activate, don't add a boot entry
nix fmt                                          # alejandra, deadnix, statix, prettier
```

**Commit through the hook**, enabled once per clone:

```console
git config core.hooksPath scripts/hooks
nixos-commit '.#kilimanjaro' 'message'           # test, commit, then switch
```

The hook rejects a configuration that was never activated, blocks secrets, checks every private file exists in the
pinned private commit, and asks for `nixos-commit --force` on boot, disk and login changes.

### Adding things

- **On every machine:** a file under `modules/base/` writing to `flake.modules.nixos.nixos`.
- **An opt-in feature:** `modules/features/<area>/<name>.nix` writing to `flake.modules.{nixos,homeManager}.<tag>`,
  then add the tag to the host's `modules`, or to one person's list under `users`.
- **A person:** `modules/users/<name>/default.nix` calling `flake.lib.mkAccount`, optionally a `home.nix`, then add
  them to the host's `users`.

### Adding a host

`modules/hosts/<name>/default.nix` calling `flake.lib.mkSystems.linux` and `loadHost`, plus its
`hardware-configuration.nix` wrapped in `flake.modules.nixos."hosts/<name>"`, the way kilimanjaro does it. Name it
after a peak.

---

## What Nix does not redraw

A reinstall rebuilds everything above, but a few things live outside the flake on purpose:

- **The keys:** the sops age key and the LUKS passphrase live in 1Password, and go onto the machine by hand.
- **The LUKS header backups,** also in 1Password; [RECOVERY.md](docs/RECOVERY.md) says when to retake them.
- **Monitor layout:** `nwg-displays` writes `~/.config/hypr/monitors.conf`, seeded empty on first switch.
- **The notes sync:** the SecoundBrain vault needs one manual `rclone bisync --resync` before its timer works (the
  command is in `modules/users/samantha/cloud.nix`).
- **The calendar widget:** `nix run .#google-login` once, then the token goes into cartography-private.
- **SSH keys for git:** served by the 1Password agent, not stored on disk.

---

## When it goes sideways

**`sudo nixos-rebuild` fails fetching `private`.** The input is fetched over SSH, and root's agent is not yours.
Use `nixos-commit` or `nixos-rebuild switch --sudo`, which evaluate as you and only activate as root.

**A new module does nothing.** It is not tracked yet: `git add` it. Nix builds from the git tree.

**`nix flake check path:$PWD` fails the formatter check.** The `path:` form copies `.git` along with its hooks
setting; use `nix flake check .` instead.

**Locked out after a fallback install.** That is the `CHANGE ME` above doing its job. Boot the ISO, put a password
hash in `modules/base/system/users.nix`, and reinstall, or log in by SSH key and fix it from there.

**The laptop will not boot at all.** [RECOVERY.md](docs/RECOVERY.md), starting with the part to read before you need
it. The installer has its own guide in [ISO.md](docs/ISO.md).

---

## License

[MIT](LICENSE), for everything in this repo. The contents of `cartography-private` are not covered: they are private
for a reason, and some of them (the sprite pack, the font) are not mine to license.
