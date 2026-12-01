# sops-nix: decrypts the private repo's secrets with the machine's age key, and gives each person their password.
{
  config,
  inputs,
  lib,
  ...
}: let
  inherit (config.flake.lib) noPrivate;
  # Without cartography-private there is nothing to decrypt, so the bootstrap password (base/system/users.nix) stands.
  passwordFromSops = name: {config, ...}: {
    config = lib.mkIf (!noPrivate) {
      sops.secrets."${name}-password".neededForUsers = true;
      users.users.${name}.hashedPasswordFile = config.sops.secrets."${name}-password".path;
    };
  };
in {
  flake.modules.nixos = {
    nixos = {
      imports = [inputs.sops-nix.nixosModules.sops];

      sops = {
        defaultSopsFile = lib.mkIf (!noPrivate) (inputs.private + "/secrets/passwords.yaml");
        age = {
          keyFile = "/var/lib/sops-nix/key.txt";
          sshKeyPaths = [];
        };
        gnupg.sshKeyPaths = [];
      };
    };

    "users/samantha" = passwordFromSops "samantha";
    "users/eluney" = passwordFromSops "eluney";
  };
}
