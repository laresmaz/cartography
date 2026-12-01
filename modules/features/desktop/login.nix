# The GDM login screen: Stylix colours, and the wallpaper and rounded rows injected into GNOME Shell's theme.
{inputs, ...}: {
  flake.modules.nixos.desktop = {
    config,
    lib,
    pkgs,
    ...
  }: {
    imports = [inputs.stylix.nixosModules.stylix];

    stylix = {
      enable = true;
      polarity = "dark";
      base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-mocha.yaml";
      overlays.enable = true;
      targets.plymouth.enable = false;

      homeManagerIntegration = {
        autoImport = false;
        followSystem = false;
      };

      cursor = {
        package = pkgs.catppuccin-cursors.mochaMauve;
        name = "catppuccin-mocha-mauve-cursors";
        size = 24;
      };

      fonts.monospace = {
        package = pkgs.maple-mono.NF;
        name = "Maple Mono NF";
      };
    };

    # The login background
    nixpkgs.overlays = lib.mkAfter (
      lib.optionals (config.stylix.image != null) [
        (_final: prev: {
          gnome-shell = prev.gnome-shell.overrideAttrs (old: let
            c = config.lib.stylix.colors;
            rgba = hex: alpha: let
              part = o: toString (lib.fromHexString (lib.substring o 2 hex));
            in "rgba(${part 0}, ${part 2}, ${part 4}, ${alpha})";

            greeterCss = prev.writeText "gdm-greeter.css" ''

              /* Injected by modules/features/desktop/login.nix */

              #lockDialogGroup {
                background: url("file://${config.stylix.image}");
                background-size: cover;
                background-repeat: no-repeat;
              }

              /* The user rows. Translucent over the wallpaper, with a blue
                 rim that brightens on hover and goes solid on focus. */
              .login-dialog-user-list-view .login-dialog-user-list .login-dialog-user-list-item {
                color: ${c.withHashtag.base05};
                padding: 8px;
                border-radius: 16px;
                border: 1px solid ${rgba c.base0D "0.22"};
                background-color: ${rgba c.base00 "0.55"};
              }

              .login-dialog-user-list-view .login-dialog-user-list .login-dialog-user-list-item:hover {
                background-color: ${rgba c.base02 "0.72"};
                border: 1px solid ${rgba c.base0D "0.45"};
              }

              .login-dialog-user-list-view .login-dialog-user-list .login-dialog-user-list-item:focus,
              .login-dialog-user-list-view .login-dialog-user-list .login-dialog-user-list-item:selected {
                background-color: ${rgba c.base03 "0.85"};
                border: 1px solid ${c.withHashtag.base0D};
                color: ${c.withHashtag.base07};
              }

              /* Ring the avatars so they read as deliberate rather than as
                 images floating on a slab. */
              .login-dialog-user-list-view .login-dialog-user-list .login-dialog-user-list-item .user-icon {
                border: 2px solid ${rgba c.base0D "0.55"};
                border-radius: 99px;
              }

              .login-dialog-user-list-view .login-dialog-user-list .login-dialog-user-list-item:focus .user-icon {
                border: 2px solid ${c.withHashtag.base0D};
              }

              /* "¿No está en la lista?" — one nesting level, so a bare
                 selector is enough here. */
              .login-dialog-not-listed-label {
                color: ${c.withHashtag.base04};
              }

              .login-dialog-not-listed-button:focus .login-dialog-not-listed-label,
              .login-dialog-not-listed-button:hover .login-dialog-not-listed-label {
                color: ${c.withHashtag.base0D};
              }

              /* The password field, for when a name has been picked. */
              .login-dialog .login-dialog-prompt-entry {
                color: ${c.withHashtag.base05};
                border-radius: 12px;
                border: 1px solid ${rgba c.base0D "0.35"};
                background-color: ${rgba c.base00 "0.65"};
              }

              .login-dialog .login-dialog-prompt-entry:focus {
                border: 1px solid ${c.withHashtag.base0D};
              }
            '';
          in {
            nativeBuildInputs =
              (old.nativeBuildInputs or [])
              ++ [prev.glib.bin prev.glib.dev];

            postFixup =
              (old.postFixup or "")
              + ''
                gres="$out/share/gnome-shell/gnome-shell-theme.gresource"
                work="$(mktemp -d)"
                prefix="/org/gnome/shell/theme"

                # Unpack whatever the previous overlay left behind — Stylix's
                # recoloured bundle when it ran, the stock one otherwise.
                gresource list "$gres" | while IFS= read -r res; do
                  rel="''${res#$prefix/}"
                  mkdir -p "$work/$(dirname "$rel")"
                  gresource extract "$gres" "$res" > "$work/$rel"
                done

                found=0
                for css in "$work"/gnome-shell-*.css; do
                  [ -e "$css" ] || continue
                  cat ${greeterCss} >> "$css"
                  found=1
                done
                [ "$found" = 1 ] || {
                  echo "login.nix: no gnome-shell-*.css in the theme bundle" >&2
                  echo "found instead:" >&2
                  ls -1 "$work" >&2
                  exit 1
                }

                # Rebuild the manifest from what is actually on disk rather than
                # from a hardcoded list, so a GNOME update that adds files to
                # the bundle does not silently drop them here.
                {
                  echo "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
                  echo "<gresources><gresource prefix=\"$prefix\">"
                  (cd "$work" && find . -type f ! -name "*.gresource.xml" \
                    | sed -e "s|^\./||" -e "s|.*|<file>&</file>|")
                  echo "</gresource></gresources>"
                } > "$work/theme.gresource.xml"

                glib-compile-resources \
                  --sourcedir="$work" \
                  --target="$gres" \
                  "$work/theme.gresource.xml"
              '';
          });
        })
      ]
    );
  };
}
