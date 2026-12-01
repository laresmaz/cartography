# Installs the NVIDIA driver but keeps AMD graphics running the screen, except for programs launched with nvidia-offload.
{
  flake.modules.nixos."hosts/kilimanjaro" = {
    services.xserver.videoDrivers = ["nvidia"];

    hardware.nvidia = {
      open = true;
      nvidiaSettings = false;

      powerManagement = {
        enable = true;
        finegrained = true;
      };

      prime = {
        offload = {
          enable = true;
          enableOffloadCmd = true; # Provides `nvidia-offload`, which runs a program on the NVIDIA GPU.
        };

        amdgpuBusId = "PCI:6@0:0:0";
        nvidiaBusId = "PCI:1@0:0:0";
      };
    };
  };
}
