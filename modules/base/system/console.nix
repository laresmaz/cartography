# The Spanish keyboard, on the console and in X, for both the system and the ISO.
let
  console = {
    console = {
      earlySetup = true;
      useXkbConfig = true;
    };

    services.xserver.xkb = {
      layout = "es";
      variant = "nodeadkeys";
    };
  };
in {
  flake.modules.nixos = {
    nixos = console;
    iso = console;
  };
}
