# Arranging monitors
{
  flake.modules.homeManager.hyprland = {
    pkgs,
    lib,
    config,
    ...
  }: let
    hyprDir = "${config.xdg.configHome}/hypr";
    workspacesByMonitor = [
      "desc:BOE 0x0AAD" # eDP-1,    laptop    → 1 4 7
      "desc:LG Electronics MP59G 0x000B0C07" # HDMI-A-1, left LG   → 2 5 8
      "desc:LG Electronics MP59G 0x000B0C21" # DP-11,    right LG  → 3 6 9
    ];
  in {
    home.packages = [pkgs.nwg-displays];

    wayland.windowManager.hyprland.settings.workspace = lib.concatLists (lib.genList (
        row:
          lib.imap0 (
            i: monitor: let
              n = row * 3 + i + 1;
            in
              "${toString n}, monitor:${monitor}, persistent:true"
              + lib.optionalString (row == 0) ", default:true"
          )
          workspacesByMonitor
      )
      3);

    wayland.windowManager.hyprland.extraConfig = ''
      source = ${hyprDir}/monitors.conf
      source = ${hyprDir}/workspaces.conf
    '';

    home.activation.seedHyprDisplayConfig = lib.hm.dag.entryAfter ["writeBoundary"] ''
      for f in monitors.conf workspaces.conf; do
        if [ ! -e "${hyprDir}/$f" ]; then
          run install -Dm644 /dev/null "${hyprDir}/$f"
        fi
      done
    '';
  };
}
