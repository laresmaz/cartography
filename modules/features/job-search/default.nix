# Job search — the daily job-search assistant for Samantha.
{
  config,
  inputs,
  ...
}: let
  inherit (config.flake.lib) noPrivate;
in {
  flake.modules.homeManager."job-search" = {
    config,
    lib,
    pkgs,
    ...
  }: let
    # Scripts kept as real files beside this one, like the shell feature's scripts.
    jobTracker = pkgs.writers.writePython3Bin "job-tracker" {
      libraries = [pkgs.python3Packages.openpyxl];
      flakeIgnore = ["E501"];
    } (builtins.readFile ./job-tracker.py);

    # Full path to the claude feature's wrapper: a systemd unit has no profile PATH.
    claudeJob = pkgs.writeShellApplication {
      name = "claude-job";
      runtimeInputs = [pkgs.coreutils];
      text =
        ''
          claude=${config.home.profileDirectory}/bin/claude
        ''
        + builtins.readFile ./claude-job.sh;
    };

    # Persistent=true catches up a missed run at the next login, which may be a
    # weekend or before 08:00; this skips those (a skip, not a failure).
    weekdayAfterEight = pkgs.writeShellScript "claude-job-when" ''
      [ "$(${pkgs.coreutils}/bin/date +%u)" -le 5 ] && [ "$(${pkgs.coreutils}/bin/date +%H)" -ge 8 ]
    '';
  in {
    home.packages = [jobTracker claudeJob];

    systemd.user.services.claude-job = {
      Unit = {
        Description = "Daily job-search session, answerable from the phone";
        After = ["graphical-session.target"];
        PartOf = ["graphical-session.target"];
      };
      Service = {
        ExecCondition = "${weekdayAfterEight}";
        ExecStart = "${lib.getExe config.programs.ghostty.package} -e ${lib.getExe claudeJob} \"daily search\"";
      };
    };

    # Wanted by the graphical session, not timers.target: a catch-up run fired at
    # boot, before Hyprland is up, would have no display and be lost.
    systemd.user.timers.claude-job = {
      Unit = {
        Description = "Weekdays at 08:00: daily job-search session";
        PartOf = ["graphical-session.target"];
      };
      Timer = {
        OnCalendar = "Mon..Fri 08:00";
        Persistent = true;
      };
      Install.WantedBy = ["graphical-session.target"];
    };

    assertions = [
      {
        # .claude/statusline.sh is mapped only by the claude feature.
        assertion = config.home.file ? ".claude/statusline.sh";
        message = "job-search needs the `claude` feature on the same host.";
      }
    ];

    # The agent's prompt is private; without it the job-search agent is simply missing.
    home.file.".claude/agents/job-search.md" = lib.mkIf (!noPrivate) {source = inputs.private + "/claude/agents/job-search.md";};
  };
}
