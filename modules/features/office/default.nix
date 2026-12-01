# Documents and notes.
{
  flake.modules.homeManager.office = {pkgs, ...}: {
    home.packages = [pkgs.libreoffice pkgs.obsidian];
  };
}
