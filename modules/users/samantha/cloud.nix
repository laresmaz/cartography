# ~/Cloud — Google Drive, mounted.
# SecoundBrain is the exception: a local copy at ~/Notes/SecoundBrain, two-way synced, since Obsidian lagged on the mount.
# Both halves need the token from cartography-private, so neither exists without it.
{
  config,
  inputs,
  lib,
  ...
}: let
  inherit (config.flake.lib) noPrivate;
in {
  flake.modules = {
    nixos."users/samantha".sops.secrets = lib.mkIf (!noPrivate) {
      "rclone-gdrive-token" = {
        sopsFile = inputs.private + "/secrets/rclone.yaml";
        key = "gdrive/token";
        owner = "samantha";
        mode = "0400";
      };
    };

    # The remote and the mount
    homeManager."users/samantha" = {
      config,
      lib,
      osConfig,
      ...
    }: let
      vault = "${config.home.homeDirectory}/Notes/SecoundBrain";
    in
      lib.mkIf (!noPrivate) {
        programs.rclone = {
          enable = true;

          remotes.gdrive = {
            config = {
              type = "drive";
              scope = "drive";
            };

            secrets.token = osConfig.sops.secrets."rclone-gdrive-token".path;

            mounts."" = {
              enable = true;
              autoMount = true;
              mountPoint = "${config.home.homeDirectory}/Cloud";
            };
          };
        };

        systemd.user = {
          # Unsent files in the cache upload before the mount reports ready, which can outlast the default 90 s.
          services."rclone-mount:@gdrive".Service.TimeoutStartSec = "infinity";

          # The vault sync
          # Needs one manual first run, until then each run fails without touching files:
          # mkdir -p ~/Notes/SecoundBrain && rclone bisync gdrive:SecoundBrain ~/Notes/SecoundBrain --resync --create-empty-src-dirs
          services.second-brain-sync = {
            Unit = {
              Description = "Two-way sync of ${vault} with gdrive:SecoundBrain";
              After = ["rclone-config.service"];
            };
            Service = {
              Type = "oneshot";
              # newer wins a conflict; the losing version is kept as a renamed copy, so nothing is lost.
              ExecStart = "${lib.getExe config.programs.rclone.package} bisync gdrive:SecoundBrain ${vault} --resilient --recover --conflict-resolve newer --max-lock 2m --create-empty-src-dirs";
            };
          };
          timers.second-brain-sync = {
            Unit.Description = "Sync the SecoundBrain vault every 5 minutes";
            Timer = {
              OnBootSec = "1m";
              OnUnitActiveSec = "5m";
            };
            Install.WantedBy = ["timers.target"];
          };
        };
      };
  };
}
