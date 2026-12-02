# 🗻 Cartography ❄️

A map of the systems I run, drawn in Nix. Every package, setting and wallpaper
on it comes from this flake, so the machine can be wiped and redrawn from scratch,
and occasionally is.

It is built with [flake-parts](https://flake.parts) and
[import-tree](https://github.com/vic/import-tree) in the **dendritic pattern**:
files are organised by topic.

![A tour of the desktop: the animated depth wallpaper, fastfetch, Neovim, spotify_player in tmux, Rofi and tiling](docs/tour.gif)

---

## 🗺️ Terrain

Machines are named after **peaks**, and throwaway things after **camps**.
So far there is one peak.

| Host          | Machine                                                         | Setup                                                       |
| ------------- | --------------------------------------------------------------- | ----------------------------------------------------------- |
| `kilimanjaro` | HP Victus: Ryzen 7 6800H, Radeon 680M, RTX 3050 (PRIME offload) | systemd-boot, ext4 root, LUKS-encrypted swap and btrfs data |

I share this with my wife, so multiple desktop setups are supported.

- **Samantha:** Hyprland with a boxed Waybar.
- **Eluney:** GNOME dressed up as macOS (WhiteSur, a dock, blur).

A Mac (nix-darwin) and a Windows machine (NixOS-WSL) are next on the map.

---

## 🔒 The private side

This repo has a sibling, **`cartography-private`**, read as the flake input
`private`. Anything that is not mine to publish, or not safe to, lives there:

- Secrets (sops-encrypted)
- Things with a licence
- Big renders
- Persona prompts

### ⛑️ Building without it

You can build this flake without access to the private repo.
Point the input at the empty stand-in that ships with the repo:

```console
nix build '.#nixosConfigurations.kilimanjaro.config.system.build.toplevel' --override-input private ./private-fallback
```

`modules/flake/lib.nix` notices the secrets are missing and falls back to stock
values, one at a time: the NixOS wallpaper and snowflake avatar, and no secrets.
[`private-fallback/README.md`](private-fallback/README.md) has the full list.

> [!WARNING]
> **A fallback build locks every account.** With no bootstrap password there is
> nothing safe to log in with, so each account gets `"!"` and the initrd emergency
> shell is off. Before installing from a fallback build, search the tree for `CHANGE ME` (it is in [`modules/base/system/users.nix`](modules/base/system/users.nix)) and put in your
> own password hash, or plan to log in by SSH key.

---

## 🧩 How it fits together

I find the dendritic pattern gives a config repo an amazing structure, but I found
it hard to understand at first (or now for that matter).
Here are some basic notes in case they help.

Every `.nix` file under `modules/` is a flake-parts module,
loaded by `import-tree` (files starting with `_` are skipped).

Each file publishes into `flake.modules.<class>.<tag>`, where the class
is `nixos` (the system) or `homeManager` (a person),
and the tag is a label a host can ask for, like `shell` or `hyprland`.
Many files can write to the same tag,
and one topic that needs a system half and a home half keeps both in one file.

| Path                                    | Meaning                                                |
| --------------------------------------- | ------------------------------------------------------ |
| `flake.modules.nixos.nixos`             | the base system; every host gets it                    |
| `flake.modules.homeManager.homeManager` | the base home; every person gets it                    |
| `flake.modules.<class>.<feature>`       | an opt-in feature                                      |
| `flake.modules.<class>."users/<name>"`  | one person's account (`nixos`) or home (`homeManager`) |
| `flake.modules.<class>."hosts/<name>"`  | one machine                                            |

A host just lists the tags it wants; [`loadHost`](modules/flake/lib.nix) gives
every person the home half of each one:

```nix
modules = ["shell" "programming" "claude" "browsers" "media" "office" "plymouth" "connectivity" "shared-home"];
users = {
  samantha = ["hyprland" "passwords" "files" "gaming" "job-search"];
  eluney = ["desktop"];
};
```

Home Manager runs as a NixOS module, so there is no separate `home-manager switch`.

### 📚 Conventions

- **One topic per file,** and every file opens with a line or two saying what it is for.
- **Private files go through one helper,** `private "/path" fallback`, so the build degrades instead of breaking.
- **Config changes go through `nixos-commit`,** which tests the system before it commits and switches after.
- **Settings live where they are used.** There is no global preferences file to keep in step.
- **New files need `git add`** before Nix can see them; an untracked module simply does not exist.

---

## 📜 Layout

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

## 🚑 When it breaks

If the laptop will not boot, start with [RECOVERY.md](docs/RECOVERY.md); the
installer has its own guide in [ISO.md](docs/ISO.md).

---

## 🍓 Credit and resources

- [Vimjoyer](https://www.youtube.com/@vimjoyer)
- [MrSom3body/dotfiles](https://github.com/MrSom3body/dotfiles) (shamelessly copied most of the Nix stuff from him)
- [AlexNabokikh/nix-config](https://github.com/AlexNabokikh/nix-config)
- [LibrePhoenix](https://www.youtube.com/@librephoenix)
- [Toffeecraft](https://toffeecraft.itch.io/) (amazing pixel art animations)
- [Amora Bettany](https://amora.ink/Drawing/MerMay+2025) (Celeste's artist, for the non-pixel-art graphics)

---

## 🤝 Contributing

Although this is my personal configuration, I'm more than happy to take any advice and suggestions, so feel free to open an issue or PR.

---

## License

[MIT](LICENSE), for everything in this repo. The contents of `cartography-private` are not covered: they are private
for a reason, and some of them (the sprite pack, the font) are not mine to license.
