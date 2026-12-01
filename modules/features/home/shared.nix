# The shared area: `@shared` on the data partition, mounted at /home/shared/
{
  flake.modules = {
    nixos = {
      nixos.users.groups.shared = {};

      "shared-home" = {
        systemd.tmpfiles.rules = ["d /home/shared 2775 root shared -"];
      };
    };

    # ~/Shared in every user's home, so the file manager shows it without knowing about /home/shared.
    homeManager."shared-home" = {config, ...}: {
      home.file."Shared".source = config.lib.file.mkOutOfStoreSymlink "/home/shared";
    };
  };
}
