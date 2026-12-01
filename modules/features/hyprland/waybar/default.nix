# Status bar
{config, ...}: let
  c = config.flake.lib.palettes.catppuccinMocha;

  # Each module's icon and text colour; the boxes behind them share one dark fill and border.
  colours = {
    power = c.red;
    mpris = c.mauve;
    volume = c.red;
    network = c.lavender;
    bluetooth = c.sky;
    battery = c.yellow;
    battery_warning = c.peach;
    battery_critical = c.red;

    # Workspace dots: the active one stretches into a pill.
    ws_active = c.peach;
    ws_busy = c.text;
    ws_empty = c.overlay0;

    box = c.base;
    border = c.surface0;
    inherit (c) text;
  };
in {
  flake.modules.homeManager.hyprland = {lib, ...}: {
    programs.waybar = {
      enable = true;
      # Started by systemd instead of Hyprland's exec-once, so a crash (seen with the mpris module) restarts the bar.
      systemd.enable = true;

      settings.mainBar = {
        layer = "top";
        position = "top";
        height = 33;
        spacing = 4;

        modules-left = [
          "custom/power"
          "hyprland/workspaces"
          "mpris"
          "hyprland/window"
        ];

        modules-center = ["clock"];

        modules-right = [
          "pulseaudio"
          "network"
          "bluetooth"
          "battery"
          "tray"
          "custom/notification"
        ];

        # Left

        "custom/power" = {
          format = "🍓";
          tooltip = false;
          on-click = "wlogout";
        };

        "hyprland/workspaces" = {
          all-outputs = false;
          format = ""; # dots drawn by style.css
          sort-by = "number";
          persistent-workspaces."*" = 4;
        };

        "hyprland/window" = {
          format = " {class}";
          # Short name: com.mitchellh.ghostty becomes ghostty.
          rewrite."(\\S+ )(?:.*\\.)?(.+)" = "$1$2";
          max-length = 30;
          separate-outputs = true;
        };

        # Centre

        clock = {
          format = "{:%H:%M}";
          tooltip-format = "<tt><small>{calendar}</small></tt>";
          calendar = {
            mode = "month";
            on-scroll = 1;
            format = {
              months = "<span color='${c.mauve}'><b>{}</b></span>";
              days = "<span color='${c.text}'>{}</span>";
              weekdays = "<span color='${c.peach}'><b>{}</b></span>";
              today = "<span color='${c.red}'><b><u>{}</u></b></span>";
            };
          };
          actions = {
            on-click-right = "mode";
            on-scroll-up = "shift_up";
            on-scroll-down = "shift_down";
          };
        };

        # Right

        pulseaudio = {
          format = "{icon} {volume}%";
          format-muted = "󰝟";
          format-bluetooth = "󰂰 {volume}%";
          format-icons = {
            headphone = "󰋋";
            headset = "󰋎";
            hands-free = "󰋎";
            phone = "";
            portable = "";
            car = "";
            default = ["󰕿" "󰖀" "󰕾"];
          };
          on-click = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
          on-click-right = "pavucontrol";
        };

        mpris = {
          format = "󰎆 {artist} - {title}";
          max-length = 35;
          tooltip-format = "{title} — {artist}";
        };

        network = {
          format-wifi = "󰖩";
          format-ethernet = "󰈀";
          format-disconnected = "󰤭";
          tooltip-format = "{ifname}  {ipaddr}";
          tooltip-format-wifi = "{essid}  {signalStrength}%  {ipaddr}";
          on-click = "networkmanager_dmenu";
          on-click-right = "nm-connection-editor";
        };

        bluetooth = {
          format = "󰂯";
          format-off = "󰂲";
          format-disabled = "󰂲";
          format-connected = "󰂱";
          tooltip-format = "{controller_alias}\n{status}";
          tooltip-format-connected = "{controller_alias}\n{device_enumerate}";
          tooltip-format-enumerate-connected = "{device_alias}";
          on-click = "rofi-bluetooth";
          on-click-right = "blueman-manager";
        };

        battery = {
          states = {
            warning = 30;
            critical = 15;
          };
          format = "{icon} {capacity}%";
          format-charging = "󰚥 {capacity}%";
          format-plugged = "󰚥 {capacity}%";
          format-icons = ["󰁺" "󰁼" "󰁾" "󰂀" "󰂂"];
        };

        tray = {
          icon-size = 16;
          spacing = 8;
        };

        "custom/notification" = {
          format = "{icon}";
          format-icons = {
            notification = "󱅫";
            none = "󰂚";
            dnd-notification = "󰂛";
            dnd-none = "󰂛";
            inhibited-notification = "󱅫";
            inhibited-none = "󰂚";
            dnd-inhibited-notification = "󰂛";
            dnd-inhibited-none = "󰂛";
          };
          return-type = "json";
          exec = "swaync-client -swb";
          on-click = "swaync-client -t -sw";
          on-click-right = "swaync-client -d -sw";
          escape = true;
          tooltip = false;
        };
      };

      style =
        lib.concatLines (lib.mapAttrsToList (name: hex: "@define-color bar_${name} ${hex};") colours)
        + builtins.readFile ./style.css;
    };
  };
}
