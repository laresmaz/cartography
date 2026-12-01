# Home Manager as a NixOS module, and the base every user's home starts from.
{
  flake.modules = {
    nixos.nixos = {
      home-manager = {
        backupFileExtension = "backup";
        useGlobalPkgs = true;
        useUserPackages = true;
      };
    };

    homeManager.homeManager = {osConfig, ...}: {
      home.stateVersion = osConfig.system.stateVersion;

      programs.home-manager.enable = true;
    };
  };
}
