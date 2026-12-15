# Home laptop entry point
{config, ...}: let
  flakeConfig = config;
  host = "kilimanjaro";
in {
  flake = {
    nixosConfigurations.${host} = flakeConfig.flake.lib.mkSystems.linux host;

    modules.nixos."hosts/${host}" = {pkgs, ...}: {
      imports = flakeConfig.flake.lib.loadHost flakeConfig {
        inherit host;
        modules = [
          "shell"
          "trusted"
          "programming"
          "claude"
          "browsers"
          "media"
          "office"
          "plymouth"
          "connectivity"
          "shared-home"
        ];

        users = {
          samantha = ["hyprland" "passwords" "files" "gaming" "job-search"];
          eluney = ["desktop"];
        };
      };
      stylix.image = flakeConfig.flake.lib.private "/media/wallpapers/kilimanjaro.jpg" (flakeConfig.flake.lib.fallbacks pkgs).wallpaper;

      programs.nh.flake = "/home/samantha/Github/cartography";
      # Compressed swap in RAM, for everyday memory pressure
      zramSwap.enable = true;

      services.openssh = {
        enable = true;
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "no";
        };
      };

      boot.initrd.kernelModules = ["amdgpu"];
    };
  };
}
