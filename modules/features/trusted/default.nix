# Apps that hold secrets: Proton Pass, its CLI and Proton Authenticator.
{
  flake.modules.homeManager.trusted = {pkgs, ...}: {
    home.packages = [pkgs.proton-authenticator pkgs.proton-pass pkgs.proton-pass-cli];
  };
}
