# `nix run .#google-login`: one-time Google sign-in for the depth wallpaper's agenda and to-do widgets.
# It prints the token JSON to keep in cartography-private's secrets/google.yaml; the script lives there too.
{
  config,
  inputs,
  lib,
  ...
}: {
  perSystem = {pkgs, ...}:
    lib.mkIf (!config.flake.lib.noPrivate) {
      packages.google-login = pkgs.writeShellApplication {
        name = "google-login";
        runtimeInputs = [pkgs.python3 pkgs.xdg-utils];
        text = "exec python3 ${inputs.private + "/depth-wallpaper/google_login.py"}";
      };
    };
}
