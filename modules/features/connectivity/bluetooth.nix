# Bluetooth
{
  flake.modules.nixos.connectivity = {
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = false;
      settings.General = {
        Experimental = true;
        ControllerMode = "dual";
      };
    };

    services.blueman.enable = true; # TODO: remove once rofi-bluetooth (network-menu.nix) is habit
  };
}
