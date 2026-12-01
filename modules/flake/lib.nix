# Helpers that build a host: mkSystems for the system, loadHost for its tags and users.
{
  lib,
  config,
  inputs,
  ...
}: let
  mkNixos = system: name:
    lib.nixosSystem {
      inherit system;
      modules = [
        config.flake.modules.nixos.nixos
        config.flake.modules.nixos."hosts/${name}"
        {
          networking.hostName = lib.mkDefault name;
          nixpkgs.hostPlatform = lib.mkDefault system;
          system.stateVersion = "24.05";
        }
      ];
    };
in {
  flake.lib = {
    # A host's nixosConfiguration, by platform.
    mkSystems.linux = mkNixos "x86_64-linux";

    # True when built with `--override-input private ./private-fallback`, which holds no secrets (see its README).
    noPrivate = !(builtins.pathExists (inputs.private + "/secrets/passwords.yaml"));

    # A file from cartography-private, or the fallback without it; with the real repo a missing file still fails.
    private = path: fallback:
      if config.flake.lib.noPrivate
      then fallback
      else inputs.private + path;

    # What stands in for cartography-private's pictures without it.
    fallbacks = pkgs: {
      avatar = "${pkgs.nixos-icons}/share/icons/hicolor/256x256/apps/nix-snowflake.png";
      # Fetched by URL, not from pkgs: the login theme's overlay reads stylix.image, and pkgs needs the overlays first.
      wallpaper = builtins.fetchurl {
        url = "https://raw.githubusercontent.com/NixOS/nixos-artwork/766f10e0c93cb1236a85925a089d861b52ed2905/wallpapers/nix-wallpaper-simple-dark-gray.png";
        sha256 = "sha256-JaLHdBxwrphKVherDVe5fgh+3zqUtpcwuNbjwrBlAok=";
      };
    };

    # The modules a host needs: each tag's NixOS half once, its home half for every user, plus each user's own tags.
    loadHost = flakeCfg: {
      host,
      modules ? [],
      users ? {},
    }: let
      userNames = builtins.attrNames users;

      # Every tag anyone on this host needs, host-wide ones included.
      allTags = lib.unique (modules ++ lib.concatLists (lib.attrValues users));

      checks =
        map (
          tag:
            lib.throwIf (
              !(builtins.hasAttr tag flakeCfg.flake.modules.nixos)
              && !(builtins.hasAttr tag flakeCfg.flake.modules.homeManager)
            ) "loadHost: module '${tag}' has neither a NixOS nor a Home Manager module"
            true
        )
        allTags
        ++ map (
          user:
            lib.throwIf (!(builtins.hasAttr "users/${user}" flakeCfg.flake.modules.nixos)) "loadHost: user '${user}' has no 'users/${user}' NixOS module (expected in modules/users/${user}/)"
            true
        )
        userNames;

      # Base home profile, then host-wide tags, then this user's own tags, then
      # what is personal to them, then what belongs to this host.
      homeFor = user: tags:
        [flakeCfg.flake.modules.homeManager.homeManager]
        ++ map (tag: flakeCfg.flake.modules.homeManager.${tag} or {}) (modules ++ tags)
        ++ [
          (flakeCfg.flake.modules.homeManager."users/${user}" or {})
          (flakeCfg.flake.modules.homeManager."hosts/${host}" or {})
        ];
    in
      builtins.deepSeq checks (
        map (tag: flakeCfg.flake.modules.nixos.${tag} or {}) allTags
        ++ map (user: flakeCfg.flake.modules.nixos."users/${user}") userNames
        ++ [
          {
            imports = [inputs.home-manager.nixosModules.home-manager];

            home-manager.users =
              lib.mapAttrs (user: tags: {imports = homeFor user tags;}) users;
          }
        ]
      );
  };
}
