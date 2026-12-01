# fastfetch, the system summary, laid out and coloured to match the Catppuccin palette.
{
  config,
  lib,
  ...
}: let
  c = config.flake.lib.palettes.catppuccinMocha;

  # fastfetch takes raw SGR colour codes, so #rrggbb becomes 38;2;r;g;b.
  ansi = colour: let
    h = lib.removePrefix "#" colour;
    part = o: toString (lib.fromHexString (lib.substring o 2 h));
  in "38;2;${part 0};${part 2};${part 4}";

  italic = colour: "3;${ansi colour}";
  keyC = ansi c.mauve;
  titleC = ansi c.pink;

  glyphs = builtins.fromJSON ''
    {
      "os":        "",
      "kernel":    "",
      "uptime":    "",
      "packages":  "",
      "shell":     "",
      "wm":        "",
      "terminal":  "",
      "cpu":       "",
      "gpu":       "",
      "memory":    "",
      "disk":      "",
      "battery":   "",
      "network":   ""
    }
  '';
  entry = name: label: type: {
    inherit type;
    key = " ${glyphs.${name}}  ${label}";
    keyColor = keyC;
  };
in {
  flake.modules.homeManager.shell = {
    programs.fastfetch = {
      enable = true;

      settings = {
        logo = {
          type = "builtin";
          source = "nixos";
          color = {
            "1" = ansi c.pink;
            "2" = ansi c.sky;
            "3" = ansi c.text;
            "4" = ansi c.pink;
            "5" = ansi c.sky;
            "6" = ansi c.text;
          };
        };

        display = {
          separator = "  ";
          color.output = italic c.text;
        };

        modules = [
          {
            type = "title";
            color = {
              user = titleC;
              host = titleC;
            };
          }
          "separator"

          (entry "os" "OS" "os")
          (entry "kernel" "Kernel" "kernel")
          (entry "uptime" "Uptime" "uptime")
          (entry "packages" "Packages" "packages")
          (entry "shell" "Shell" "shell")
          (entry "wm" "WM" "wm")
          (entry "terminal" "Terminal" "terminal")

          "break"

          (entry "cpu" "CPU" "cpu")
          (entry "gpu" "GPU" "gpu")
          (entry "memory" "Memory" "memory")
          (entry "disk" "Disk" "disk")
          (entry "battery" "Battery" "battery")
          (entry "network" "Network" "localip")

          "break"
          "colors"
        ];
      };
    };
  };
}
