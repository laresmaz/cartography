# Depth wallpaper: the clock sits between the background and the character, like the iOS depth effect.
# mpvpaper plays the animated sky in the background layer; depth-wallpaper.py draws the clock and, above it, the
# animated character in the layer just over it. Both are user services that follow the Hyprland session.
{
  config,
  inputs,
  lib,
  ...
}: let
  c = config.flake.lib.palettes.catppuccinMocha;
in {
  flake.modules.homeManager.hyprland = {
    pkgs,
    osConfig,
    ...
  }: let
    # Rendered by `nix run .#build-wallpaper` and committed to the private repo, so rebuilding never re-renders them.
    loops = inputs.private + "/media/wallpapers/samantha-depth";
    character = builtins.fromJSON (builtins.readFile (loops + "/character.json"));
    # A paid sprite pack (the classical cat's cute loops), so it lives in the private repo too.
    catSprites = inputs.private + "/media/sprites/cat";

    # Personal-use licence, so the file lives in the private repo rather than this public one.
    dechorRothen = pkgs.runCommand "dechor-rothen" {} ''
      install -Dm644 "${inputs.private + "/media/fonts/DECHOR ROTHEN.otf"}" $out/share/fonts/opentype/dechor-rothen.otf
    '';

    # Clock typography and placement: change these to restyle the numbers. A new font also needs its package here.
    clock = {
      font = {
        package = dechorRothen;
        family = "DECHOR ROTHEN"; # the name inside the font file, from fc-scan
        weight = 400; # the font only has Regular; heavier weights would be faked
        size = 220; # px
      };
      color = c.pink;
      top = 80; # px from the top of the screen
      dateSize = 28; # px, the date line above the numbers
    };

    # Desktop widgets: text, small headings, and the meters' bars.
    widgets = {
      inherit (c) text;
      heading = c.subtext0;
      bar = c.pink;
      size = 13; # px
      opacity = 0.65;
      lineHeight = 1.6;
    };

    # Freeze the sky and the character on battery once the charge drops below pauseBelowPercent (the clock keeps
    # running); on AC they always move. pauseOnBattery = false keeps them moving on battery too.
    pauseOnBattery = true;
    pauseBelowPercent = 60;
    # Freeze them too while a fullscreen window hides the wallpaper.
    pauseWhenFullscreen = true;
    # mpv's control socket for the sky, in the user's runtime dir (%t); the depth window pauses it through here.
    skySocket = "%t/depth-wallpaper-sky.sock";

    css = pkgs.writeText "depth-wallpaper.css" ''
      window { background: transparent; }
      .time { margin-top: ${toString clock.top}px; }
      .clock {
        font-family: "${clock.font.family}";
        font-weight: ${toString clock.font.weight};
        font-size: ${toString clock.font.size}px;
        color: ${clock.color};
        line-height: 0.85; /* trims the font's tall line box, which left a wide gap under the date */
      }
      .date { font-size: ${toString clock.dateSize}px; color: ${clock.color}; }
      .widget { color: ${widgets.text}; opacity: ${toString widgets.opacity}; font-size: ${toString widgets.size}px; margin-bottom: 36px; }
      .widget, .date { text-shadow: 0 1px 3px alpha(black, 0.6); }
      .heading {
        color: ${widgets.heading};
        font-size: ${toString (widgets.size - 3)}px;
        font-weight: bold;
        letter-spacing: 2px;
        border-bottom: 1px solid alpha(${widgets.heading}, 0.3);
        padding-bottom: 4px;
        margin-bottom: 4px;
      }
      .weather-temp { font-size: ${toString (widgets.size * 3)}px; font-weight: bold; }
      .dim { opacity: 0.7; }
      .widget grid label { line-height: ${toString widgets.lineHeight}; }
      .widget progressbar trough { min-height: 6px; border-radius: 3px; background: alpha(${widgets.text}, 0.15); }
      .widget progressbar progress { min-height: 6px; border-radius: 3px; background: ${widgets.bar}; }
    '';

    depthWallpaper = pkgs.stdenv.mkDerivation {
      pname = "depth-wallpaper";
      version = "0.1";
      src = pkgs.lib.fileset.toSource {
        root = ./.;
        fileset = pkgs.lib.fileset.unions [./depth-wallpaper.py ./desktop_data.py ./pixel_cat.py];
      };
      nativeBuildInputs = [pkgs.wrapGAppsHook4 pkgs.gobject-introspection];
      buildInputs = with pkgs; [
        (python3.withPackages (ps: [ps.pygobject3 ps.pycairo]))
        gtk4
        gtk4-layer-shell
        # GTK plays the character video through GStreamer; bad has the decoder for VP9 with transparency.
        gst_all_1.gst-plugins-base
        gst_all_1.gst-plugins-good
        gst_all_1.gst-plugins-bad
      ];
      installPhase = ''
        install -Dm755 depth-wallpaper.py $out/bin/depth-wallpaper
        install -Dm644 -t $out/lib desktop_data.py pixel_cat.py
      '';
      # gtk4-layer-shell must load before libwayland-client, which Python can only guarantee through LD_PRELOAD.
      preFixup = ''
        gappsWrapperArgs+=(--set LD_PRELOAD ${pkgs.gtk4-layer-shell}/lib/libgtk4-layer-shell.so --prefix PYTHONPATH : $out/lib)
      '';
      meta.mainProgram = "depth-wallpaper";
    };
    # Every asset is private (renders, font, sprites), so without cartography-private there is no depth wallpaper.
  in
    lib.mkIf (!config.flake.lib.noPrivate) {
      home.packages = [clock.font.package depthWallpaper];

      systemd.user.services = {
        depth-wallpaper = {
          Unit = {
            Description = "Clock behind the wallpaper's character";
            PartOf = ["graphical-session.target"];
            After = ["graphical-session.target"];
          };
          Service = {
            ExecStart = builtins.concatStringsSep " " [
              "${pkgs.lib.getExe depthWallpaper} --css ${css}"
              "--character ${loops}/fg-loop.webm"
              "--character-x ${toString character.x} --character-y ${toString character.y}"
              "--cat ${catSprites}"
              # The agenda appears once the Google token is in sops; see modules/users/samantha/google.nix.
              (pkgs.lib.optionalString (osConfig.sops.secrets ? google-token) "--google-token ${osConfig.sops.secrets.google-token.path}")
              (pkgs.lib.optionalString pauseOnBattery "--pause-on-battery --pause-below ${toString pauseBelowPercent}")
              (pkgs.lib.optionalString pauseWhenFullscreen "--pause-when-fullscreen")
              "--sky-socket ${skySocket}"
            ];
            # Measured with the character playing: Vulkan (GTK's default) 36% of a core, OpenGL 29%, cairo 61%.
            Environment = "GSK_RENDERER=gl";
            Restart = "on-failure";
          };
          Install.WantedBy = ["graphical-session.target"];
        };

        animated-wallpaper = {
          Unit = {
            Description = "Animated sky behind the depth wallpaper";
            PartOf = ["graphical-session.target"];
            After = ["graphical-session.target"];
          };
          Service = {
            # The depth window pauses this through the socket (battery, fullscreen); mpvpaper's own --auto-pause did nothing
            # on Hyprland. The loop is 30 fps, so mpv never draws faster than that, and hwdec decodes on the GPU.
            ExecStart = ''${pkgs.mpvpaper}/bin/mpvpaper --mpv-options "no-audio loop-file=inf hwdec=auto input-ipc-server=${skySocket}" "*" ${loops}/bg-loop.mp4'';
            Restart = "on-failure";
          };
          Install.WantedBy = ["graphical-session.target"];
        };
      };
    };
}
