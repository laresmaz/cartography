# An app store for the GNOME desktop: Flatpak with GNOME Software, installing from Flathub into the user's own account.
# Per-user installs need no admin rights, so a standard account can add apps without touching the system.
{
  flake.modules = {
    nixos.desktop = {pkgs, ...}: {
      services.flatpak.enable = true;
      environment.systemPackages = [pkgs.gnome-software];
    };

    # Flathub as this user's own source; the repo file is pinned, so activation needs no network.
    homeManager.desktop = {
      lib,
      pkgs,
      ...
    }: let
      flathub = pkgs.fetchurl {
        url = "https://dl.flathub.org/repo/flathub.flatpakrepo";
        hash = "sha256-M3HdJQ5h2eFjNjAHP+/aFTzUQm9y9K+gwzc64uj+oDo=";
      };
    in {
      home.activation.flathub = lib.hm.dag.entryAfter ["writeBoundary"] ''
        run ${pkgs.flatpak}/bin/flatpak remote-add --user --if-not-exists flathub ${flathub}
      '';
    };
  };
}
