# Samantha's Hyprland session: look, input, startup programs and key bindings.
{config, ...}: let
  c = config.flake.lib.palettes.catppuccinMocha;
in {
  flake.modules.homeManager.hyprland = {
    lib,
    pkgs,
    ...
  }: let
    # Layouts SUPER+TAB cycles through
    layouts = ["dwindle" "master"];
    cycleLayout = pkgs.writeShellApplication {
      name = "hypr-cycle-layout";
      runtimeInputs = [pkgs.jq pkgs.hyprland];
      text = ''
        layouts=(${lib.escapeShellArgs layouts})
        current=$(hyprctl getoption general:layout -j | jq -r '.str // empty')

        next=''${layouts[0]}
        for i in "''${!layouts[@]}"; do
          if [[ ''${layouts[$i]} == "$current" ]]; then
            next=''${layouts[$(((i + 1) % ''${#layouts[@]}))]}
            break
          fi
        done

        hyprctl keyword general:layout "$next"
      '';
    };
  in {
    stylix.targets.hyprpaper.enable = lib.mkForce false;
    # Stylix's Hyprland target starts hyprpaper on its own; the wallpaper is mpvpaper's job (depth-wallpaper/).
    stylix.targets.hyprland.hyprpaper.enable = false;
    programs.ghostty.settings.window-decoration = lib.mkForce false;

    wayland.windowManager.hyprland = {
      enable = true;
      systemd.enable = true;
      configType = "hyprlang";

      settings = {
        "$mod" = "SUPER";
        "$terminal" = "ghostty";
        "$menu" = "rofi -show drun";

        monitor = ",preferred,auto,1";

        env = [
          "XDG_CURRENT_DESKTOP,Hyprland"
          "XDG_SESSION_TYPE,wayland"
          "XDG_SESSION_DESKTOP,Hyprland"
          "NIXOS_OZONE_WL,1"
          "GDK_BACKEND,wayland,x11"
          "QT_QPA_PLATFORM,wayland;xcb"
          # GNOME (desktop/base.nix) turns on IBus system-wide, but nothing starts it here, so Compose
          # keys went nowhere; apps handle Compose themselves instead.
          "GTK_IM_MODULE,simple"
          "QT_IM_MODULE,compose"
          "XMODIFIERS,@im=none"
          "MOZ_ENABLE_WAYLAND,1"
          "SDL_VIDEODRIVER,wayland"
          "CLUTTER_BACKEND,wayland"
        ];

        exec-once = [
          "dbus-update-activation-environment --systemd --all"
          "swaync"
          "wl-clip-persist --clipboard regular"
          "wl-paste --type text --watch cliphist store"
          "wl-paste --type image --watch cliphist store"
        ];

        general = {
          gaps_in = 5;
          gaps_out = "0,10,10,10"; # top, right, bottom, left: windows sit right under Waybar
          border_size = 2;
          "col.active_border" = lib.mkForce "rgb(${builtins.substring 1 6 c.mauve}) rgb(${builtins.substring 1 6 c.blue}) 45deg";
          "col.inactive_border" = lib.mkForce "rgb(${builtins.substring 1 6 c.surface0})";
          resize_on_border = true;
          layout = builtins.head layouts;
        };

        decoration = {
          rounding = 12;
          active_opacity = 0.85;
          inactive_opacity = 0.65;
          blur = {
            enabled = true;
            size = 8;
            passes = 3;
            new_optimizations = true;
          };
          shadow = {
            enabled = true;
            range = 20;
            render_power = 3;
          };
        };

        animations = {
          enabled = true;
          bezier = ["smooth, 0.25, 0.1, 0.25, 1.0"];
          animation = [
            "windows, 1, 4, smooth"
            "fade, 1, 6, smooth"
            "workspaces, 1, 5, smooth, slide"
          ];
        };

        input = {
          kb_layout = "es";
          kb_variant = "nodeadkeys";
          # Shift+AltGr is Compose (Compose, ´, a gives á); AltGr alone still types @ # €, and nodeadkeys keeps ` ^ ~ instant for code.
          kb_options = "lv3:ralt_switch_multikey";
          follow_mouse = 1;
          touchpad.natural_scroll = true;
        };

        bind =
          [
            "$mod, Return, exec, $terminal"
            "$mod, Space, exec, $menu"
            "$mod, Q, killactive"
            "$mod, E, exec, nautilus"
            "$mod, V, togglefloating"
            "$mod, F, fullscreen"
            "$mod SHIFT, E, exit"
            "$mod, L, exec, hyprlock"
            "$mod SHIFT, V, exec, cliphist list | rofi -dmenu | cliphist decode | wl-copy"

            # Cycle the tiling layout
            "$mod, Tab, exec, ${lib.getExe cycleLayout}"

            # Promote the focused window to master's full-height column
            "$mod SHIFT, Return, layoutmsg, swapwithmaster master"

            "$mod, left, movefocus, l"
            "$mod, right, movefocus, r"
            "$mod, up, movefocus, u"
            "$mod, down, movefocus, d"

            # Cycle through monitors
            "$mod CTRL, right, workspace, m+1"
            "$mod CTRL, left, workspace, m-1"
            "$mod CTRL SHIFT, right, movetoworkspace, m+1"
            "$mod CTRL SHIFT, left, movetoworkspace, m-1"
          ]
          # Switching to workspaces 1-9, and moving the focused window there.
          ++ builtins.concatLists (builtins.genList (i: let
              ws = builtins.toString (i + 1);
            in [
              "$mod, ${ws}, workspace, ${ws}"
              "$mod SHIFT, ${ws}, movetoworkspace, ${ws}"
            ])
            9);

        # Resizing the focused window, 80 px a step, with the arrows or hjkl.
        binde = [
          "$mod SHIFT, left, resizeactive, -80 0"
          "$mod SHIFT, H, resizeactive, -80 0"
          "$mod SHIFT, right, resizeactive, 80 0"
          "$mod SHIFT, L, resizeactive, 80 0"
          "$mod SHIFT, up, resizeactive, 0 -80"
          "$mod SHIFT, K, resizeactive, 0 -80"
          "$mod SHIFT, down, resizeactive, 0 80"
          "$mod SHIFT, J, resizeactive, 0 80"
        ];

        bindel = [
          ",XF86AudioRaiseVolume, exec, wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"
          ",XF86AudioLowerVolume, exec, wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"
          ",XF86AudioMute, exec, wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"
          ",XF86MonBrightnessUp, exec, brightnessctl s 5%+"
          ",XF86MonBrightnessDown, exec, brightnessctl s 5%-"
        ];
      };
    };
  };
}
