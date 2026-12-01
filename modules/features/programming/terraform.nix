# Terraform CLI and its language server.
{
  flake.modules.nixos.programming = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      terraform # unfree (BSL); allowed by base/nix
      terraform-ls
    ];
  };
}
