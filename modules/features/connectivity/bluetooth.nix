# Bluetooth
{
  flake.modules.nixos.connectivity = {
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = false;
      # BlueZ's hostname plugin would rename the adapter to the hostname, overriding Name below.
      disabledPlugins = ["hostname"];
      settings.General = {
        Experimental = true;
        ControllerMode = "dual";
        Name = "Laptop"; # instead of the hostname
      };
    };

    services.blueman.enable = true; # TODO: remove once rofi-bluetooth (network-menu.nix) is habit
  };
}
