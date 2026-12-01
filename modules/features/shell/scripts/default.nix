# Personal command-line scripts
{
  flake.modules.homeManager.shell = {
    pkgs,
    lib,
    ...
  }: let
    scripts = {
      nixos-commit = [pkgs.git pkgs.coreutils];
      # tmux, hyprctl, ghostty and zoxide come from the session: the tmux client must match the running server.
      dev = [pkgs.git pkgs.coreutils pkgs.jq];
    };
  in {
    home.packages = lib.mapAttrsToList (name: runtimeInputs:
      pkgs.writeShellApplication {
        inherit name runtimeInputs;
        text = builtins.readFile ./${name}.sh;
      })
    scripts;
  };
}
