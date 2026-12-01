# Local Supabase for project backends: Docker runs its containers, psql explores the database.
# Also gh, for reading PRs and CI runs from the terminal.
{
  flake.modules.nixos.programming = {pkgs, ...}: {
    virtualisation.docker.enable = true;
    # The docker group is root-equivalent; accepted on this single-user laptop so supabase start runs without sudo.
    users.users.samantha.extraGroups = ["docker"];

    environment.systemPackages = with pkgs; [
      supabase-cli
      postgresql # only for the psql client; no service is enabled, so no server runs
      gh
    ];
  };
}
