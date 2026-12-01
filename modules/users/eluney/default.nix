# Eluney's account: GNOME at the login screen, and her picture.
{config, ...}: {
  flake = {
    meta.users.eluney.name = "Eluney";

    modules.nixos."users/eluney" = {pkgs, ...}:
      config.flake.lib.mkAccount {
        name = "eluney";
        description = "Eluney";
        session = "gnome";
        avatar = config.flake.lib.private "/media/avatars/eluney.jpg" (config.flake.lib.fallbacks pkgs).avatar;
        # A standard account: no wheel (sudo, and Nix's trusted users) and no input (raw access to every keyboard).
        extraGroups = [
          "shared" # see modules/features/home/shared.nix
        ];
      };
  };
}
