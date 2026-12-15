# How Nix itself behaves on every host: flakes, the registry, caching, garbage collection.
{
  lib,
  inputs,
  ...
}: {
  flake.modules = {
    nixos.nixos = {
      config,
      pkgs,
      ...
    }: {
      environment.systemPackages = [pkgs.git];

      programs.nh = {
        enable = true;
        clean = {
          enable = true;
          extraArgs = "--keep 5 --keep-since 0s";
        };
      };

      nix = let
        # Without self, the build depends only on the files, not the commit, so nixos-commit can match a merged PR to the booted system.
        flakeInputs = lib.filterAttrs (n: v: n != "self" && lib.isType "flake" v) inputs;
      in {
        # make `nix run nixpkgs#nixpkgs` use the same nixpkgs as the one used by this flake.
        registry = lib.mapAttrs (_: v: {flake = v;}) flakeInputs;
        nixPath = lib.mapAttrsToList (key: _: "${key}=flake:${key}") config.nix.registry;
        channel.enable = false; # remove nix-channel related tools & configs, we use flakes instead.

        settings = {
          # Security
          accept-flake-config = lib.mkForce false;
          trusted-users = ["@wheel"];

          # Build performance
          cores = 0;
          max-jobs = "auto";
          builders-use-substitutes = true;

          # Disk and garbage collection
          min-free = 5 * 1024 * 1024 * 1024; # 5 GiB
          max-free = 20 * 1024 * 1024 * 1024; # 20 GiB
          auto-optimise-store = true;
          keep-derivations = lib.mkDefault false;
          keep-outputs = lib.mkDefault false;

          # Downloads and failures
          connect-timeout = 0;
          fallback = true;

          # Output
          log-lines = lib.mkDefault 25;
          warn-dirty = false;

          # Home folder paths
          use-xdg-base-directories = true;

          # Experimental features
          experimental-features = [
            "nix-command"
            "flakes"
            "auto-allocate-uids"
            "configurable-impure-env"
            "pipe-operators"
          ];
          impure-env = ["NIXPKGS_ALLOW_UNFREE"];
        };
      };

      nixpkgs.config.allowUnfree = true;
    };

    homeManager.homeManager.home.sessionVariables.NIXPKGS_ALLOW_UNFREE = "1";
  };
}
