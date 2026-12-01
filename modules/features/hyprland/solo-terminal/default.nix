# A terminal alone on a workspace sits small and centred; see solo-terminal.sh.
{
  flake.modules.homeManager.hyprland = {
    lib,
    pkgs,
    ...
  }: let
    soloTerminal = pkgs.writeShellApplication {
      name = "solo-terminal";
      runtimeInputs = [pkgs.hyprland pkgs.jq pkgs.socat];
      text = builtins.readFile ./solo-terminal.sh;
    };
  in {
    systemd.user.services.solo-terminal = {
      Unit = {
        Description = "Small, centred terminal when it is alone on a workspace";
        PartOf = ["graphical-session.target"];
        After = ["graphical-session.target"];
      };
      Service = {
        ExecStart = lib.getExe soloTerminal;
        Restart = "on-failure";
      };
      Install.WantedBy = ["graphical-session.target"];
    };
  };
}
