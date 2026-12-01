# Python: uv for environments, ruff to format and lint (replacing black, isort and flake8), basedpyright for types.
{
  flake.modules.nixos.programming = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      python3
      uv # environments and dependency resolution
      ruff # formatter *and* linter
      basedpyright # pyright fork; stricter defaults, same protocol
    ];
  };
}
