# Neovim with LazyVim: the config in nvim/, Spanish spelling, and the language extras seeded once.
{
  flake.modules.homeManager.programming = {pkgs, ...}: {
    programs.neovim = {
      enable = true;
      defaultEditor = true;
      viAlias = true;
      vimAlias = true;
      withRuby = false;
      withPython3 = false;

      extraPackages = with pkgs; [
        nodejs
        python3
        stylua # formats the Lua config, per nvim/stylua.toml; Mason's copy needs unzip
      ];
    };

    xdg.configFile = {
      "nvim/init.lua".source = ./nvim/init.lua;
      "nvim/stylua.toml".source = ./nvim/stylua.toml;
      "nvim/lua" = {
        source = ./nvim/lua;
        recursive = true;
      };

      # Spanish dictionary for spelllang (options.lua); Neovim's own downloader is unreliable under LazyVim.
      "nvim/spell/es.utf-8.spl".source = pkgs.fetchurl {
        url = "https://ftp.nluug.nl/pub/vim/runtime/spell/es.utf-8.spl";
        hash = "sha256-ljY3rJJc+KUb8gf6w5LWtMaXlXEdzC1ICbeIRq42e+M=";
      };
      "nvim/spell/es.utf-8.sug".source = pkgs.fetchurl {
        url = "https://ftp.nluug.nl/pub/vim/runtime/spell/es.utf-8.sug";
        hash = "sha256-5w80eKplPCrpBQhjKPv/TkO9ZG12U0ZF9QplNEgBvWw=";
      };
    };

    home.activation.seedLazyVimExtras = ''
      json="$HOME/.config/nvim/lazyvim.json"
      if [ ! -e "$json" ]; then
        mkdir -p "$HOME/.config/nvim"
        cat > "$json" <<'EOF'
      {
        "extras": [
          "lazyvim.plugins.extras.lang.markdown",
          "lazyvim.plugins.extras.lang.nix",
          "lazyvim.plugins.extras.lang.json",
          "lazyvim.plugins.extras.lang.typescript",
          "lazyvim.plugins.extras.lang.python",
          "lazyvim.plugins.extras.lang.go",
          "lazyvim.plugins.extras.lang.omnisharp"
        ],
        "install_version": 8,
        "version": 8
      }
      EOF
      fi
    '';
  };
}
