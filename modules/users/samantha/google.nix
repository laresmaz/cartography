# Samantha's Google token from `nix run .#google-login`, read by the depth wallpaper's agenda and to-do widgets.
# Declared only once secrets/google.yaml exists in the private repo, so the system builds before the first sign-in.
{inputs, ...}: let
  sopsFile = inputs.private + "/secrets/google.yaml";
in {
  flake.modules.nixos."users/samantha" = {lib, ...}: {
    sops.secrets = lib.mkIf (builtins.pathExists sopsFile) {
      "google-token" = {
        inherit sopsFile;
        key = "token";
        owner = "samantha";
        mode = "0400";
      };
    };
  };
}
