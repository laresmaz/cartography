# Boot on every host: systemd in the initrd, the latest kernel, and a quiet console.
{lib, ...}: {
  flake.modules.nixos.nixos = {pkgs, ...}: {
    # Bootloader configuration is machine-specific and lives in modules/hosts/<name>.
    boot = {
      initrd.systemd.enable = true;

      kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;

      consoleLogLevel = 3;
      kernelParams = [
        "quiet"
        "systemd.show_status=auto"
        "rd.udev.log_level=3"
        "preempt=full"
      ];
    };
  };
}
