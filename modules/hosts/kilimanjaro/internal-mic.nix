# The built-in digital mic sits on AMD's audio coprocessor, which the kernel enables only for boards in a quirk table.
# This board, 8A21, is not in it yet; TODO: send the patch upstream.
{
  flake.modules.nixos."hosts/kilimanjaro".boot.kernelPatches = [
    {
      name = "acp6x-dmic-hp-8a21";
      patch = ./acp6x-dmic-8a21.patch;
    }
  ];
}
