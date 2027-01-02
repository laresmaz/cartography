# Proton Pass serving the SSH keys for git and ssh.
{
  flake.modules.nixos.passwords = {
    # gnome-keyring's agent would claim SSH_AUTH_SOCK instead of Proton Pass. This is machine-wide, fine while Eluney has no SSH keys.
    services.gnome.gcr-ssh-agent.enable = false;
  };

  flake.modules.homeManager.passwords = {
    lib,
    pkgs,
    ...
  }: let
    # The default kernel keyring belongs to the login session, so the service can't read it; gnome-keyring it can, and it survives reboots.
    keyring = "dbus";
    socket = "\${XDG_RUNTIME_DIR}/proton-pass-agent.sock";
  in {
    systemd.user.services.proton-pass-ssh-agent = {
      Unit = {
        Description = "Proton Pass SSH agent";
        # After the keyring unlocks, where pass-cli keeps its login.
        After = ["graphical-session.target"];
        PartOf = ["graphical-session.target"];
        # Keep retrying: it fails until pass-cli is logged in, and systemd would otherwise give up after five quick tries.
        StartLimitIntervalSec = 0;
      };
      Service = {
        ExecStart = "${lib.getExe pkgs.proton-pass-cli} ssh-agent start --socket-path %t/proton-pass-agent.sock";
        Environment = ["PROTON_PASS_LINUX_KEYRING=${keyring}"];
        Restart = "on-failure";
        RestartSec = 10;
      };
      Install.WantedBy = ["graphical-session.target"];
    };
    home.sessionVariables = {
      SSH_AUTH_SOCK = socket;
      PROTON_PASS_LINUX_KEYRING = keyring;
    };
    # GDM starts Hyprland without the variables above, so rofi-launched apps need it here; Hyprland then exports it to systemd and D-Bus.
    wayland.windowManager.hyprland.settings.env = ["SSH_AUTH_SOCK,$XDG_RUNTIME_DIR/proton-pass-agent.sock"];
  };
}
