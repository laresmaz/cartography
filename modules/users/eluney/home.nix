# Eluney desktop theme config
{config, ...}: {
  flake.modules.homeManager."users/eluney" = {pkgs, ...}: let
    gtkTheme = pkgs.whitesur-gtk-theme.override {
      altVariants = ["normal"]; # the variant with the coloured window buttons
      colorVariants = ["dark"];
      themeVariants = ["yellow"];
    };
    gtkThemeName = "WhiteSur-Dark-yellow";

    iconTheme = pkgs.whitesur-icon-theme;
    iconThemeName = "WhiteSur-dark";

    cursorTheme = pkgs.whitesur-cursors;
    cursorThemeName = "WhiteSur-cursors";

    wallpaper = config.flake.lib.private "/media/wallpapers/eluney.jpg" (config.flake.lib.fallbacks pkgs).wallpaper;

    extensions = with pkgs.gnomeExtensions; [
      dash-to-dock
      blur-my-shell
      user-themes
    ];
  in {
    home = {
      packages = extensions;

      pointerCursor = {
        package = cursorTheme;
        name = cursorThemeName;
        size = 24;
        gtk.enable = true;
      };

      file.".themes".source = "${gtkTheme}/share/themes";
    };

    gtk = {
      enable = true;
      theme = {
        name = gtkThemeName;
        package = gtkTheme;
      };
      iconTheme = {
        name = iconThemeName;
        package = iconTheme;
      };
      font = {
        # Inter is the closest freely-licensed stand-in for SF Pro.
        name = "Inter";
        size = 11;
        package = pkgs.inter;
      };

      gtk4.theme = null;
    };

    dconf.settings = {
      "org/gnome/desktop/background" = {
        picture-uri = "file://${wallpaper}";
        picture-uri-dark = "file://${wallpaper}";
        picture-options = "zoom";
      };

      "org/gnome/desktop/screensaver" = {
        picture-uri = "file://${wallpaper}";
        picture-options = "zoom";
      };

      "org/gnome/desktop/interface" = {
        color-scheme = "prefer-dark";
        accent-color = "yellow";
        font-name = "Inter 11";
        document-font-name = "Inter 11";
      };

      # macOS puts the traffic lights on the left.
      "org/gnome/desktop/wm/preferences".button-layout = "close,minimize,maximize:";

      "org/gnome/shell" = {
        disable-user-extensions = false;
        enabled-extensions = map (e: e.extensionUuid) extensions;
      };

      "org/gnome/shell/extensions/user-theme".name = gtkThemeName;

      "org/gnome/shell/extensions/dash-to-dock" = {
        dock-position = "BOTTOM";
        extend-height = false;
        dock-fixed = false;
        autohide = true;
        intellihide = false;
        require-pressure-to-show = false;
        show-delay = 0.1;
        hide-delay = 0.2;
        animation-time = 0.2;
        show-apps-at-top = false;
        show-mounts = false;
        show-trash = false;
        custom-theme-shrink = true;
        transparency-mode = "DYNAMIC";
        running-indicator-style = "DOTS";
        click-action = "minimize-or-previews";
        dash-max-icon-size = 48;
      };
    };
  };
}
