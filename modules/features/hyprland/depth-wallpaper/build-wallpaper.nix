# `nix run .#build-wallpaper -- <stage> ...`: builds the depth wallpaper's assets from the still wallpaper.
# The scripts and the renders are in cartography-private, so nothing here runs during nixos-rebuild, nor without that repo.
{
  config,
  inputs,
  lib,
  ...
}: {
  perSystem = {pkgs, ...}: let
    python = pkgs.python3.withPackages (ps: [ps.rembg ps.opencv4 ps.scipy ps.pillow ps.numpy]);

    # rembg downloads its model on first use; pinned here so the script runs offline and gives the same cutout every time.
    rembgModels = pkgs.linkFarm "rembg-models" [
      {
        name = "isnet-anime.onnx";
        path = pkgs.fetchurl {
          url = "https://github.com/danielgatis/rembg/releases/download/v0.0.0/isnet-anime.onnx";
          hash = "sha256-8VYi2FPoJgFygStlcFNGDiCAbwS54FFH1Jr3vtMabpk=";
        };
      }
    ];

    source = inputs.private + "/depth-wallpaper";
  in
    lib.mkIf (!config.flake.lib.noPrivate) {
      packages.build-wallpaper = pkgs.writeShellApplication {
        name = "build-wallpaper";
        runtimeInputs = [python pkgs.ffmpeg];
        text = ''
          export U2NET_HOME=${rembgModels}
          exec python3 ${source}/build_wallpaper.py "$@"
        '';
      };

      # pixel_cat.py imports GTK, so the tests need PyGObject and GTK's typelibs, though they never open a window.
      checks.build-wallpaper =
        pkgs.runCommand "build-wallpaper-tests" {
          nativeBuildInputs = [
            (pkgs.python3.withPackages (ps: [ps.opencv4 ps.scipy ps.pillow ps.numpy ps.pytest ps.pygobject3 ps.pycairo]))
            pkgs.gobject-introspection
          ];
          buildInputs = [pkgs.gtk4];
        } ''
          export XDG_CACHE_HOME=$TMPDIR # quiets fontconfig, which GTK loads on import
          cd ${source}
          python3 -m pytest -q -p no:cacheprovider
          touch $out
        '';
    };
}
