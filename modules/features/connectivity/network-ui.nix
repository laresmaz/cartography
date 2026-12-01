# A GUI for NetworkManager.
{
  flake.modules.nixos.connectivity = {pkgs, ...}: {
    environment.systemPackages = [
      pkgs.networkmanagerapplet
    ];
  };
}
