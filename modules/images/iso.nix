# The installer ISO: a live system carrying this flake, the private repo and cartography-install.
{
  self,
  lib,
  config,
  inputs,
  ...
}: let
  flakeConfig = config;

  mkInstaller = system:
    (lib.nixosSystem {
      inherit system;
      modules = [
        "${inputs.nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
        flakeConfig.flake.modules.nixos.iso

        ({
          config,
          pkgs,
          ...
        }: {
          isoImage.volumeID = "CARTOGRAPHY";
          nixpkgs.hostPlatform = lib.mkDefault system;
          boot.zfs.forceImportRoot = false;

          image.baseName = lib.mkForce "cartography-installer-${config.system.nixos.label}-${system}";

          environment.etc = {
            cartography.source = self.outPath;
            "cartography-private".source = inputs.private;
          };

          environment.systemPackages = with pkgs; [
            git
            vim
            parted
            gptfdisk
            rsync

            (writeShellScriptBin "cartography-install"
              (builtins.readFile ../../scripts/install.sh))
          ];

          nix.settings.experimental-features = ["nix-command" "flakes"];
        })
      ];
    })
    .config
    .system
    .build
    .isoImage;
in {
  flake.images.iso = mkInstaller "x86_64-linux";

  perSystem = {system, ...}: {
    packages.iso = mkInstaller system;
  };
}
