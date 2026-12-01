# Hyprland's system half: the compositor, its portals, and the tools the bar and key bindings call.
{
  flake.modules.nixos.hyprland = {pkgs, ...}: {
    programs.hyprland = {
      enable = true;
      xwayland.enable = true;
    };

    xdg.portal = {
      enable = true;
      extraPortals = [pkgs.xdg-desktop-portal-gtk];

      config = {
        common.default = ["gtk"];
        hyprland.default = ["hyprland" "gtk"];
      };
    };

    environment.systemPackages = with pkgs; [
      wlogout # the power menu behind the bar's leftmost button
      swaynotificationcenter # provides swaync + swaync-client for the bar
      pavucontrol # right-click target on the volume module
      hyprlock # screen locker
      wl-clipboard # wl-copy / wl-paste
      wl-clip-persist # Wayland drops the clipboard when the source app exits
      cliphist # clipboard history, queried through rofi
      brightnessctl # the volume/brightness modules shell out to these
      playerctl
      libnotify
    ];

    security.polkit.enable = true;
    services.displayManager.gdm.enable = true;
    services.gnome.gnome-keyring.enable = true;
  };
}
