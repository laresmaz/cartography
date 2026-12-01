# Spotify TUI
{inputs, ...}: {
  flake.modules.homeManager.media = {pkgs, ...}: {
    home.packages = [
      inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.spotify-player
    ];
  };
}
