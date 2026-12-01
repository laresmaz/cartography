# A shell in the initrd emergency mode, behind a password; off without cartography-private.
{
  config,
  inputs,
  lib,
  ...
}: {
  flake.modules.nixos.nixos.boot.initrd.systemd.emergencyAccess =
    if config.flake.lib.noPrivate
    then false
    else lib.fileContents (inputs.private + "/secrets/bootstrap-password.hash");
}
