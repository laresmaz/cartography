# App launcher
{config, ...}: let
  c = config.flake.lib.palettes.catppuccinMocha;
in {
  flake.modules.homeManager.hyprland = {pkgs, ...}: {
    stylix.opacity.popups = 0.82;

    programs.rofi = {
      enable = true;
      terminal = "${pkgs.ghostty}/bin/ghostty";

      extraConfig = {
        modi = "drun,run,window";
        show-icons = true;
        drun-display-format = "{name}";
        display-drun = " Apps";
        display-run = " Run";
        display-window = " Windows";
      };

      theme = let
        mkLiteral = v: {
          _type = "literal";
          value = v;
        };
      in {
        window = {
          width = mkLiteral "38%";
          border = mkLiteral "2px";
          border-color = mkLiteral c.mauve;
          border-radius = mkLiteral "16px";
          padding = mkLiteral "16px";
        };

        inputbar = {
          padding = mkLiteral "10px 14px";
          border-radius = mkLiteral "12px";
          spacing = mkLiteral "10px";
        };

        listview = {
          lines = mkLiteral "8";
          spacing = mkLiteral "4px";
          padding = mkLiteral "12px 0 0 0";
        };

        element = {
          padding = mkLiteral "8px 12px";
          border-radius = mkLiteral "10px";
        };

        element-icon.size = mkLiteral "22px";
      };
    };
  };
}
