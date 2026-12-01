# Tools every language shares: Nix tooling, and what LazyVim and Ghostty need.
{
  flake.modules.nixos.programming = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      # Nix
      nixd
      alejandra
      statix
      deadnix

      # Treesitter
      gcc
      gnumake

      # LazyVim dependencies
      ripgrep
      fd
      lazygit
      tree-sitter

      # Ghostty dependencies
      imagemagick
      ghostscript
    ];
  };
}
