# The Starship prompt
{
  lib,
  config,
  ...
}: let
  c = config.flake.lib.palettes.catppuccinMocha;

  # Powerline separators
  sepRight = "";
  sepLeft = "";

  # Colour order left to right
  s1 = c.red;
  s2 = c.peach;
  s3 = c.yellow;
  s4 = c.green;
  s5 = c.sapphire;
  s6 = c.lavender;

  # Util for coding lang section
  mkLang = symbol: {
    inherit symbol;
    style = "bg:${s4}";
    format = "[[ $symbol( $version) ](fg:${c.crust} bg:${s4})]($style)";
  };
in {
  flake.modules.homeManager.shell.programs.starship = {
    enable = true;
    enableZshIntegration = true;
    presets = [
      "nerd-font-symbols"
    ];

    settings = {
      format = lib.concatStrings [
        "[${sepLeft}](${s1})"
        "$os"
        "[${sepRight}](fg:${s1} bg:${s2})"
        "$directory"
        "[${sepRight}](fg:${s2} bg:${s3})"
        "$git_branch"
        "$git_status"
        "[${sepRight}](fg:${s3} bg:${s4})"
        "$c"
        "$rust"
        "$golang"
        "$nodejs"
        "$bun"
        "$php"
        "$java"
        "$kotlin"
        "$haskell"
        "$dotnet"
        "$python"
        "[${sepRight}](fg:${s4})"
        "$fill"
        "[${sepLeft}](${c.mantle})"
        "$character"
        "[${sepLeft}](fg:${s5} bg:${c.mantle})"
        "$docker_context"
        "$conda"
        "[${sepLeft}](fg:${s6} bg:${s5})"
        "$time"
        "[${sepRight} ](${s6})"
      ];

      os = {
        disabled = false;
        style = "bg:${s1} fg:${c.crust}";
      };

      directory = {
        style = "fg:${c.crust} bg:${s2}";
        format = "[$path ]($style)";
        truncation_length = 4;
        truncation_symbol = "…/";
        substitutions = {
          "~" = " 🍓";
          "Documents" = "󰈙 ";
          "Downloads" = " ";
          "Pictures" = " ";
          "GitHub" = "󰲋 ";
        };
      };

      git_branch = {
        symbol = "";
        style = "bg:${s3}";
        format = "[[ $symbol $branch ](fg:${c.crust} bg:${s3})]($style)";
      };
      git_status = {
        style = "bg:${s3}";
        format = "[($diverged$ahead$behind|)$up_to_date$all_status](fg:${c.crust} bg:${s3})";
        ahead = "⇡$count";
        diverged = "⇕⇡$ahead_count⇣$behind_count";
        behind = "⇣$count";
        staged = " +$count";
        up_to_date = "";
        conflicted = "";
        stashed = " $count";
        renamed = " $count";
        deleted = " $count";
        modified = " $count";
      };

      c = mkLang " ";
      rust = mkLang "";
      golang = mkLang "";
      nodejs = mkLang "";
      bun = mkLang "";
      php = mkLang "";
      java = mkLang " ";
      kotlin = mkLang "";
      haskell = mkLang "";
      dotnet = mkLang " ";
      # Python reports the virtualenv.
      python = {
        symbol = "";
        style = "bg:${s4}";
        format = "[[ $symbol( $version)(\(#$virtualenv\)) ](fg:${c.crust} bg:${s4})]($style)";
      };

      fill.symbol = " ";

      character = {
        format = "[$symbol ](bg:${c.mantle})";
        success_symbol = "[](bold fg:${c.green} bg:${c.mantle})";
        error_symbol = "[󰝙](bold fg:${c.red} bg:${c.mantle})";
      };

      docker_context = {
        symbol = "";
        format = "[ $symbol( $context) ](fg:${c.crust} bg:${s5})";
      };

      conda = {
        symbol = "";
        format = "[ $symbol( $environment) ](fg:${c.crust} bg:${s5})";
      };

      time = {
        disabled = false;
        time_format = "%R";
        style = "fg:${c.crust} bg:${s6}";
        format = "[  $time ]($style)";
      };
    };
  };
}
