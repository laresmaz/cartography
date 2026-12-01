# Samantha's account: Hyprland at the login screen, her picture cropped square, and her SSH key.
{config, ...}: {
  flake = {
    meta.users.samantha.name = "Samantha";

    modules.nixos."users/samantha" = {
      lib,
      pkgs,
      ...
    }: let
      avatar = pkgs.runCommand "samantha-avatar.png" {} ''
        ${pkgs.imagemagick}/bin/magick ${config.flake.lib.private "/media/avatars/samantha.jpg" (config.flake.lib.fallbacks pkgs).avatar} \
          -resize 512x512^ -gravity north -extent 512x512 $out
      '';
    in {
      # Merged rather than imported: an import cannot depend on pkgs, which the avatar needs.
      config = lib.mkMerge [
        (config.flake.lib.mkAccount {
          name = "samantha";
          description = "Samantha";
          session = "hyprland";
          inherit avatar;
          extraGroups = [
            "wheel"
            "input"
            "networkmanager"
            "shared"
          ];
        })
        {
          users.users.samantha.openssh.authorizedKeys.keys = [
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMgDIm+NLtD3mCPwfPCxVHdPpYL6odNm7IEk7plHwOLC 59017437+laresmaz@users.noreply.github.com"
          ];
        }
      ];
    };
  };
}
