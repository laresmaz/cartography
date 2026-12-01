# sops and age, for editing secrets; the ISO gets age alone, to place the key.
{
  flake.modules.nixos = {
    nixos = {pkgs, ...}: {
      environment.systemPackages = [pkgs.sops pkgs.age];
    };
    iso = {pkgs, ...}: {
      environment.systemPackages = [pkgs.age];
    };
  };
}
