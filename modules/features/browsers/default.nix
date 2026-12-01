# browsers
{inputs, ...}: {
  flake.modules.homeManager.browsers = {pkgs, ...}: {
    home.packages = [
      inputs.zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.beta
      pkgs.google-chrome
    ];
  };
}
