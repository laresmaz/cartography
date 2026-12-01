# Diagnostics tools
{
  flake.modules.nixos.gaming = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      vulkan-tools
      mesa-demos
      nvtopPackages.full
    ];
  };
}
