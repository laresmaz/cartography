# All firmware, and fwupd for firmware updates.
{
  flake.modules.nixos.nixos = {
    hardware.enableAllFirmware = true;
    services.fwupd.enable = true;
  };
}
