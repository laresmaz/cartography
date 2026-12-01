# frn, frnphoto and namecheck keep ~/Documents and ~/Photos named YYYY-MM-DD_descriptor.
# Real .sh files beside this one, frn and frnphoto built with naming.sh in front; scripts/test-scripts.sh tests them.
{lib, ...}: let
  # Each script with the tools it calls.
  scripts = pkgs:
    lib.mapAttrs (name: runtimeInputs:
      pkgs.writeShellApplication {
        inherit name runtimeInputs;
        # namecheck moves nothing, so it needs none of the helpers.
        text = lib.optionalString (name != "namecheck") (builtins.readFile ./scripts/naming.sh) + builtins.readFile ./scripts/${name}.sh;
      }) {
      frn = [pkgs.coreutils pkgs.gnused];
      frnphoto = [pkgs.coreutils pkgs.gnused pkgs.exiftool];
      namecheck = [pkgs.coreutils pkgs.findutils pkgs.libnotify];
    };
in {
  flake.modules.homeManager.files = {pkgs, ...}: let
    inherit (scripts pkgs) namecheck;
  in {
    home.packages = builtins.attrValues (scripts pkgs);

    systemd.user.services.namecheck = {
      Unit.Description = "Check Documents/Photos naming convention and stale Downloads";
      Service = {
        Type = "oneshot";
        ExecStart = "${namecheck}/bin/namecheck --notify";
      };
    };

    systemd.user.timers.namecheck = {
      Unit.Description = "Weekly namecheck run";
      Timer = {
        OnCalendar = "weekly";
        # Catches up a run missed while the machine was off, instead of skipping that week.
        Persistent = true;
      };
      Install.WantedBy = ["timers.target"];
    };
  };

  perSystem = {pkgs, ...}: let
    tests = pkgs.writeShellApplication {
      name = "file-scripts-tests";
      runtimeInputs = builtins.attrValues (scripts pkgs) ++ [pkgs.coreutils pkgs.gawk pkgs.exiftool pkgs.imagemagick];
      text = builtins.readFile ./scripts/test-scripts.sh;
    };
  in {
    checks.file-scripts = pkgs.runCommand "file-scripts-tests" {} "${pkgs.lib.getExe tests} && touch $out";
  };
}
