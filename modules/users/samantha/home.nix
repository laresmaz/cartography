# Samantha desktop theme config
{
  config,
  inputs,
  ...
}: let
  inherit (config.flake.lib) private fallbacks;
in {
  flake.modules.homeManager."users/samantha" = {
    config,
    pkgs,
    ...
  }: {
    imports = [inputs.stylix.homeModules.stylix];

    home.packages = with pkgs; [
      gnomeExtensions.dash-to-panel
      gnomeExtensions.vitals
      gnomeExtensions.user-themes
    ];

    stylix = {
      enable = true;
      polarity = "dark";
      base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-mocha.yaml";
      image = private "/media/wallpapers/samantha.jpg" (fallbacks pkgs).wallpaper;

      cursor = {
        package = pkgs.catppuccin-cursors.mochaMauve;
        name = "catppuccin-mocha-mauve-cursors";
        size = 24;
      };

      fonts.monospace = {
        package = pkgs.maple-mono.NF;
        name = "Maple Mono NF";
      };

      targets = {
        neovim.enable = false;
        ghostty.enable = false;
        zen-browser.enable = false;
      };
      overlays.enable = false;
    };

    gtk.enable = true;

    # English folder names: the Spanish locale would otherwise create Descargas, Documentos and so on.
    xdg.userDirs = {
      enable = true;
      createDirectories = true;
      # Apps read ~/.config/user-dirs.dirs; the XDG_*_DIR variables are only the old default.
      setSessionVariables = false;
      pictures = "${config.home.homeDirectory}/Photos";
    };

    dconf.settings = {
      "org/gnome/desktop/wm/preferences".button-layout = ":minimize,maximize,close";
    };
  };
}
