# The flake-level options the modules write to: meta (people), images (the ISO) and lib (helpers).
{
  lib,
  inputs,
  ...
}: {
  imports = [inputs.flake-parts.flakeModules.modules];

  options.flake = {
    meta = lib.mkOption {type = lib.types.lazyAttrsOf lib.types.anything;};
    images = lib.mkOption {type = lib.types.lazyAttrsOf lib.types.anything;};
    lib = lib.mkOption {type = lib.types.lazyAttrsOf lib.types.raw;};
  };
}
