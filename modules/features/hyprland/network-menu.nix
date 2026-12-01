# Wi-Fi and Bluetooth pickers in Rofi, plus a chooser in front of both on $mod+N
{
  flake.modules.homeManager.hyprland = {
    config,
    lib,
    pkgs,
    ...
  }: let
    connectMenu = pkgs.writeShellApplication {
      name = "connect-menu";
      runtimeInputs = [config.programs.rofi.package pkgs.networkmanager_dmenu pkgs.rofi-bluetooth];
      text = ''
        # Escape closes the chooser without opening either picker.
        choice=$(printf '󰤨  Wi-Fi\n󰂯  Bluetooth\n' | rofi -dmenu -i -p Connect) || exit 0
        case "$choice" in
          *Wi-Fi) exec networkmanager_dmenu ;;
          *Bluetooth) exec rofi-bluetooth ;;
        esac
      '';
    };
  in {
    # networkmanager_dmenu only lists Bluetooth network links, not headphones, so devices get their own picker.
    home.packages = [pkgs.networkmanager_dmenu pkgs.rofi-bluetooth connectMenu];

    wayland.windowManager.hyprland.settings.bind = ["$mod, N, exec, ${lib.getExe connectMenu}"];

    # Launcher entries for $mod+Space: rofi-bluetooth ships none, and networkmanager_dmenu's own is renamed by
    # reusing its file name; the built profile keeps this entry over the package's (checked: Name=Wi-Fi).
    xdg.desktopEntries = {
      rofi-bluetooth = {
        name = "Bluetooth";
        exec = "rofi-bluetooth";
        icon = "bluetooth";
        categories = ["Settings"];
      };
      networkmanager_dmenu = {
        name = "Wi-Fi";
        exec = "networkmanager_dmenu";
        icon = "nm-device-wireless";
        categories = ["Settings"];
      };
    };

    xdg.configFile."networkmanager-dmenu/config.ini".text = ''
      [dmenu]
      # Matches the `rofi -dmenu` invocation the cliphist keybind uses in
      # home.nix. `-i` for case-insensitive matching, since SSIDs are typed
      # from memory.
      dmenu_command = rofi -dmenu -i
      prompt = Networks

      # Rofi-native highlighting of the connected network, rather than the
      # `==` markers the dmenu fallback uses.
      highlight = True
      active_chars =

      # One line per network instead of a padded table — the padding assumes a
      # monospace menu, and Rofi here is themed with a proportional font.
      compact = True
      wifi_icons = 󰤯󰤟󰤢󰤥󰤨

      # Saved-but-out-of-range connections in the list too, so reconnecting to
      # a known network does not depend on it being visible this second.
      list_saved = True

      [editor]
      # "Edit connections" from inside the picker. The GUI comes from
      # networkmanagerapplet in the connectivity tag; the terminal fallback is
      # this session's own terminal rather than the xterm default, which is not
      # installed on this machine.
      gui = nm-connection-editor
      terminal = ghostty -e
    '';
  };
}
