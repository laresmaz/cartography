# Everything that is not Steam
{
  flake.modules.homeManager.gaming = {pkgs, ...}: {
    home.packages = with pkgs; [
      heroic
      lutris
      bottles
      winetricks
      protonplus
    ];
  };
}
