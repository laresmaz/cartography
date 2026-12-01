# SQL tooling: the sqls language server and the SQL Server client vim-dadbod drives, plus vi-sql, a terminal UI for databases.
# psql for PostgreSQL already comes from supabase.nix.
{
  flake.modules.nixos.programming = {pkgs, ...}: let
    # Not in nixpkgs; vim mode is its default, and it opens long queries in $EDITOR.
    vi-sql = pkgs.buildGoModule rec {
      pname = "vi-sql";
      version = "0.6.0";
      src = pkgs.fetchFromGitHub {
        owner = "kopecmaciej";
        repo = "vi-sql";
        rev = "v${version}";
        hash = "sha256-ajRcNLjOSFz1yexAJ8dyq4J/QEofnUx4M1/kdMPeTxs=";
      };
      vendorHash = "sha256-UpziJIG99qE3sWTm2qKVWFE8Yl0+ZLuRFiaD4+Sdygs=";
      ldflags = ["-s" "-w" "-X github.com/kopecmaciej/vi-sql/internal/build.Version=${version}"];
      # Its tests create config files under $HOME, which the build sandbox doesn't have.
      preCheck = "export HOME=$(mktemp -d)";
      meta = {
        description = "Terminal UI for SQL databases with vim keybindings";
        homepage = "https://github.com/kopecmaciej/vi-sql";
        license = pkgs.lib.licenses.asl20;
        mainProgram = "vi-sql";
      };
    };
  in {
    environment.systemPackages = with pkgs; [
      sqls
      sqlcmd # go-sqlcmd; dadbod's sqlserver adapter calls `sqlcmd` with its flags
      vi-sql
    ];
  };
}
