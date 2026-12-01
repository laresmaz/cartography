# Steam and Proton
{
  flake.modules.nixos.gaming = {pkgs, ...}: {
    programs.steam = {
      enable = true;
      extraCompatPackages = [pkgs.proton-ge-bin];
      extest.enable = true;
      protontricks.enable = true;
      remotePlay.openFirewall = false;
      dedicatedServer.openFirewall = false;
      localNetworkGameTransfers.openFirewall = false;

      gamescopeSession = {
        enable = true;
        env = {
          __NV_PRIME_RENDER_OFFLOAD = "1";
          __NV_PRIME_RENDER_OFFLOAD_PROVIDER = "NVIDIA-G0";
          __GLX_VENDOR_LIBRARY_NAME = "nvidia";
          __VK_LAYER_NV_optimus = "NVIDIA_only";
        };
      };
    };

    fonts.packages = with pkgs; [
      corefonts
      liberation_ttf
    ];
  };
}
