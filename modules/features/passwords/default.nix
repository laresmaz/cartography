# 1password CLI and GUI
{config, ...}: {
  flake.modules.nixos.passwords = {
    programs._1password.enable = true;
    programs._1password-gui = {
      enable = true;
      polkitPolicyOwners = builtins.attrNames config.flake.meta.users;
    };
  };
}
