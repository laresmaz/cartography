# Go: the compiler, gopls, gofumpt, golangci-lint and the delve debugger.
{
  flake.modules.nixos.programming = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      go
      gopls
      gofumpt
      golangci-lint
      delve
    ];
  };
}
