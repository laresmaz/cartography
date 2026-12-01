# Account policy, and mkAccount: what every person's account has, used by modules/users/<name>/default.nix.
{
  config,
  inputs,
  lib,
  ...
}: {
  flake.modules.nixos.nixos.users.mutableUsers = false;

  # A normal user on the bootstrap password, with its login-screen session and picture.
  flake.lib.mkAccount = {
    name,
    description,
    session,
    avatar,
    extraGroups,
  }: {
    users.users.${name} = {
      isNormalUser = true;
      inherit description extraGroups;
      # The fallback when sops cannot decrypt; the sops hash from base/security/sops.nix wins otherwise.
      # CHANGE ME: without cartography-private the account is locked ("!"); put your own hash here, or log in by SSH key.
      hashedPassword =
        if config.flake.lib.noPrivate
        then "!"
        else lib.fileContents (inputs.private + "/secrets/bootstrap-password.hash");
    };

    # GDM reads both from AccountsService, which rewrites its files, so they are copied in: a link into the read-only store made the daemon fail and GDM restart-loop.
    system.activationScripts."${name}Account" = ''
      mkdir -p /var/lib/AccountsService/icons /var/lib/AccountsService/users

      cp -f ${avatar} /var/lib/AccountsService/icons/${name}
      chmod 0644 /var/lib/AccountsService/icons/${name}

      printf '[User]\nSession=${session}\nIcon=/var/lib/AccountsService/icons/${name}\n' \
        > /var/lib/AccountsService/users/${name}
      chmod 0600 /var/lib/AccountsService/users/${name}
    '';
  };
}
