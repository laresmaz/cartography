# private-fallback

A stand-in for `cartography-private`, the repo that holds this flake's secrets and personal media. Build against
it when that repo is out of reach (you are not me, you are offline, or GitHub is down):

```console
nix build '.#nixosConfigurations.kilimanjaro.config.system.build.toplevel' --override-input private ./private-fallback
```

It is empty on purpose. `modules/flake/lib.nix` notices that `secrets/passwords.yaml` is missing and switches to
fallbacks, one value at a time:

- **Wallpapers and avatars:** the stock NixOS dark-grey wallpaper and snowflake.
- **The depth wallpaper and the job-search agent:** left out, since every piece of them is private.
- **Secrets** (sops passwords, rclone, the Google token): not declared, so nothing tries to decrypt them.
- **Passwords:** every account is **locked**, and the initrd emergency shell is off. Search the tree for
  `CHANGE ME` and put in your own password hash before installing from a fallback build.
