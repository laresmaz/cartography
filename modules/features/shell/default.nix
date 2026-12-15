# The shell: zsh, zoxide, direnv, fzf, tmux and Ghostty, coloured from the Catppuccin palette.
{
  config,
  inputs,
  ...
}: let
  c = config.flake.lib.palettes.catppuccinMocha;
in {
  flake.modules = {
    nixos.shell = {pkgs, ...}: {
      programs.zsh.enable = true;
      users.defaultUserShell = pkgs.zsh;
      environment.shells = [pkgs.zsh];

      fonts.packages = with pkgs; [
        maple-mono.NF
        noto-fonts-color-emoji
      ];
    };

    homeManager.shell = {pkgs, ...}: {
      home.packages = [
        inputs.pyroclear.packages.${pkgs.stdenv.hostPlatform.system}.pyroclear
      ];

      programs = {
        zsh = {
          enable = true;
          enableCompletion = true;
          autosuggestion.enable = true;
          syntaxHighlighting.enable = true;

          # Ctrl+Space takes the grey suggestion; Right arrow and End also do by default.
          initContent = ''
            bindkey '^ ' autosuggest-accept
          '';

          shellAliases = {
            cd = "z";
            rebuild-flake = "sudo nixos-rebuild switch --flake";
            nshell = "nix-shell --run $SHELL";
            clear = ''pyroclear --from "${c.red}" --to "${c.lavender}" --no-save'';
          };
        };

        zoxide = {
          enable = true;
          enableZshIntegration = true;
        };

        # Loads a project's .env when entering it, through the project's .envrc.
        direnv = {
          enable = true;
          enableZshIntegration = true;
        };

        fzf = {
          enable = true;
          enableZshIntegration = true;
        };

        # Terminal multiplexer: vim keys to scroll and copy scrollback (Ghostty has no copy mode), and splits.
        tmux = {
          enable = true;
          prefix = "C-Space"; # pressing it twice sends Ctrl+Space through, for zsh's suggestion accept and Neovim's completion
          keyMode = "vi";
          mouse = true;
          baseIndex = 1;
          escapeTime = 0; # no delay after Esc, which Neovim would otherwise feel
          historyLimit = 50000;
          focusEvents = true; # lets Neovim notice files changed outside it
          terminal = "tmux-256color";
          customPaneNavigationAndResize = true; # prefix + hjkl moves between panes, HJKL resizes them

          # Sessions survive a reboot: resurrect saves and restores them, continuum saves every 15 minutes and restores when tmux starts.
          # Continuum must load last, because it hooks its autosave into status-right.
          plugins = with pkgs.tmuxPlugins; [
            resurrect
            {
              plugin = continuum;
              extraConfig = ''
                set -g @continuum-restore 'on'
                set -g @continuum-save-interval '15'
                # No text bottom right; set here so continuum, loading right after, still adds its invisible autosave hook.
                set -g status-right ""
              '';
            }
          ];

          extraConfig = ''
            # | splits side by side and - stacked, like the shape they draw; new panes and windows open in the current folder.
            unbind '"'
            unbind %
            bind | split-window -h -c "#{pane_current_path}"
            bind - split-window -v -c "#{pane_current_path}"
            bind c new-window -c "#{pane_current_path}"

            # Copy mode (prefix + [) like vim's visual mode: v selects, Ctrl+v selects a block, y copies to the Wayland clipboard.
            bind -T copy-mode-vi v send -X begin-selection
            bind -T copy-mode-vi C-v send -X rectangle-toggle
            bind -T copy-mode-vi y send -X copy-pipe-and-cancel "wl-copy"

            set -g renumber-windows on

            # prefix + & on a window shared by several sessions (dev's tangent) only removes it from this one; in the
            # tangent session itself that would empty and close the session, so it refuses there.
            bind & if -F '#{==:#{session_name},tangent}' 'display "tangent is shared by every repo; close it from a repo session"' { if -F '#{window_linked}' unlink-window 'confirm-before -p "kill-window #W? (y/n)" kill-window' }
            set -ag terminal-overrides ",xterm-ghostty:RGB"
            bind r source-file ~/.config/tmux/tmux.conf \; display "tmux config reloaded"
          '';
        };

        ghostty = {
          enable = true;
          enableZshIntegration = true;
          settings = {
            font-family = "Maple Mono NF";
            font-size = 12;
            background-opacity = 1.0;

            background = c.base;
            foreground = c.text;
            cursor-color = c.rosewater;
            selection-background = c.surface2;
            selection-foreground = c.text;
            palette = [
              "0=${c.surface1}"
              "1=${c.red}"
              "2=${c.green}"
              "3=${c.yellow}"
              "4=${c.blue}"
              "5=${c.pink}"
              "6=${c.teal}"
              "7=${c.subtext1}"
              "8=${c.surface2}"
              "9=${c.red}"
              "10=${c.green}"
              "11=${c.yellow}"
              "12=${c.blue}"
              "13=${c.pink}"
              "14=${c.teal}"
              "15=${c.subtext0}"
            ];

            window-decoration = true;
            confirm-close-surface = false;

            # Cursor trail, three times faster than upstream.
            custom-shader = "${pkgs.runCommand "cursor_smear.glsl" {} ''
              substitute ${pkgs.fetchurl {
                url = "https://raw.githubusercontent.com/KroneCorylus/ghostty-shader-playground/7295ebf717f236f114912ec5de0d8ce91661448f/public/shaders/cursor_smear.glsl";
                hash = "sha256-bae6vHLHpVQWUjYiXRx5wwNTVYDcprEQP0TOjXjYuAE=";
              }} $out --replace-fail "const float DURATION = 0.3;" "const float DURATION = 0.1;"
            ''}";
          };
        };
      };
    };
  };
}
