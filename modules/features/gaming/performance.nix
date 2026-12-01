# Performance optimization while a game is running.
{
  flake.modules.nixos.gaming = {
    programs.gamemode.enable = true;

    programs.gamescope = {
      enable = true;
      capSysNice = true;
    };

    security.polkit.extraConfig = ''
      polkit.addRule(function (action, subject) {
        if (
          action.id.indexOf("com.feralinteractive.GameMode.") == 0 &&
          subject.local &&
          subject.active &&
          subject.isInGroup("wheel")
        ) {
          return polkit.Result.YES;
        }
      });
    '';
  };
}
