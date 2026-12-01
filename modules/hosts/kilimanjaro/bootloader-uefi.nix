# systemd-boot instead of GRUB, with no boot-menu editor (it would allow a root shell).
{
  flake.modules.nixos."hosts/kilimanjaro" = {lib, ...}: {
    boot.loader = {
      grub.enable = lib.mkForce false;
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
        editor = false;
      };
      efi.canTouchEfiVariables = true;
    };
  };
}
