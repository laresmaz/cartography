# Whole-disk layout for this laptop; partitions are found by name, so a reinstall needs no machine-specific IDs.
{inputs, ...}: {
  flake.modules.nixos."hosts/kilimanjaro" = {config, ...}: {
    imports = [inputs.disko.nixosModules.disko];

    assertions = [
      {
        assertion = config.fileSystems ? "/home/eluney";
        message = "Eluney's home must be on the persistent data partition";
      }
    ];

    # The GPT is only written by disko-install on the ISO; a rebuild just mounts by partition name.
    disko.devices.disk.main = {
      device = "/dev/nvme0n1";
      type = "disk";
      content = {
        type = "gpt";
        partitions = {
          # For /boot (kernels for systemd-boot)
          esp = {
            priority = 1;
            label = "nixos-esp";
            size = "1G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = ["umask=0077"];
            };
          };

          # For root and /nix (hold package sources and build)
          root = {
            priority = 2;
            label = "nixos-root";
            size = "80G";
            content = {
              type = "filesystem";
              format = "ext4";
              mountpoint = "/";
            };
          };

          # Hibernation, which needs *disk* swap
          swap = {
            priority = 3;
            label = "nixos-swap";
            size = "20G";
            content = {
              type = "luks";
              name = "swap";
              passwordFile = "/tmp/luks.key";
              content = {
                type = "swap";
                resumeDevice = true;
              };
            };
          };

          # Persistent data
          data = {
            priority = 4;
            label = "nixos-data";
            size = "100%";
            content = {
              type = "luks";
              name = "data";
              passwordFile = "/tmp/luks.key";

              content = {
                type = "btrfs";
                extraArgs = ["-L" "data"];

                subvolumes = let
                  opts = ["compress=zstd:3" "noatime" "ssd" "space_cache=v2"];
                in {
                  "@samantha" = {
                    mountpoint = "/home/samantha";
                    mountOptions = opts;
                  };

                  "@games" = {
                    mountpoint = "/home/samantha/Games";
                    mountOptions = ["noatime" "ssd" "space_cache=v2" "nofail"];
                  };

                  "@eluney" = {
                    mountpoint = "/home/eluney";
                    mountOptions = opts;
                  };
                  "@shared" = {
                    mountpoint = "/home/shared";
                    mountOptions = opts;
                  };
                  "@snapshots" = {
                    mountpoint = "/.snapshots";
                    mountOptions = opts;
                  };
                };
              };
            };
          };
        };
      };
    };
  };
}
