# GNOME desktop for eluney
{
  flake.modules.nixos.desktop = {
    lib,
    pkgs,
    ...
  }: {
    services = {
      displayManager.gdm.enable = lib.mkForce true;
      desktopManager.gnome.enable = lib.mkForce true;
    };
    environment = {
      gnome.excludePackages = with pkgs; [
        cheese
        gedit
        epiphany
        geary
        tali
        iagno
        hitori
        atomix
        yelp
      ];
      # Themes are per-user and live in modules/users/<name>/home.nix.
      systemPackages = [pkgs.gnome-tweaks];
    };
    programs.dconf.enable = true;
  };
}
