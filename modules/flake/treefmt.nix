# Formatter
{inputs, ...}: {
  imports = [inputs.treefmt-nix.flakeModule];

  perSystem = {
    treefmt = {
      settings = {
        excludes = [
          "**/hardware-configuration.nix"
          ".github/workflows/*"
        ];
      };

      programs = {
        # Alejandra, not nixfmt: it matches how the tree is already formatted.
        alejandra.enable = true;
        deadnix.enable = true;
        statix.enable = true;

        prettier.enable = true;
      };
    };
  };
}
