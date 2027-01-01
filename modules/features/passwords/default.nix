# Password managers: 1Password, and Proton Pass serving the SSH keys for git and ssh.
{config, ...}: {
  flake.modules.nixos.passwords = {
    programs._1password.enable = true;
    programs._1password-gui = {
      enable = true;
      polkitPolicyOwners = builtins.attrNames config.flake.meta.users;
    };
    # gnome-keyring's agent would claim SSH_AUTH_SOCK instead of Proton Pass.
    services.gnome.gcr-ssh-agent.enable = false;
  };

  flake.modules.homeManager.passwords = {
    lib,
    pkgs,
    ...
  }: let
    # The default kernel keyring belongs to the login session, so the service can't read it; gnome-keyring it can, and it survives reboots.
    keyring = "dbus";
  in {
    systemd.user.services.proton-pass-ssh-agent = {
      Unit = {
        Description = "Proton Pass SSH agent";
        # After the keyring unlocks, where pass-cli keeps its login.
        After = ["graphical-session.target"];
        PartOf = ["graphical-session.target"];
      };
      Service = {
        ExecStart = "${lib.getExe pkgs.proton-pass-cli} ssh-agent start --socket-path %t/proton-pass-agent.sock";
        Environment = ["PROTON_PASS_LINUX_KEYRING=${keyring}"];
        Restart = "on-failure";
      };
      Install.WantedBy = ["graphical-session.target"];
    };
    home.sessionVariables = {
      SSH_AUTH_SOCK = "$XDG_RUNTIME_DIR/proton-pass-agent.sock";
      PROTON_PASS_LINUX_KEYRING = keyring;
    };
  };
}
