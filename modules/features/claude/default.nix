# Claude Code: the CLI from nixpkgs-unstable, its personas, output styles, status line and settings.
# Unstable because the stable pin lags behind features this config uses, and Nix freezes it until a rebuild.
{
  inputs,
  config,
  ...
}: {
  flake.modules.homeManager.claude = {
    pkgs,
    lib,
    ...
  }: let
    # Imported rather than read off legacyPackages, which cannot allow claude-code's unfree licence.
    unstable = import inputs.nixpkgs-unstable {
      inherit (pkgs.stdenv.hostPlatform) system;
      config.allowUnfree = true;
    };
    claude = lib.getExe unstable.claude-code;

    statusline = pkgs.writeShellApplication {
      name = "claude-statusline";
      runtimeInputs = [pkgs.jq];
      text =
        lib.concatLines (lib.mapAttrsToList (name: hex: "export C_${name}='${hex}'")
          config.flake.lib.palettes.catppuccinMocha)
        + builtins.readFile ./statusline.sh;
    };

    styles = lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".md" name) (builtins.readDir ./output-styles);

    # claude-dev and claude-sec start straight into a persona.
    launchers = lib.mapAttrsToList (cmd: agent:
      pkgs.writeShellScriptBin cmd ''
        exec ${claude} --agent ${agent} "$@"
      '') {
      claude-dev = "dev";
      claude-sec = "secretary";
    };
    # Plain claude is Dev under ~/Github; an --agent given later still wins.
    claudeWrapper = pkgs.writeShellScriptBin "claude" ''
      case "$PWD/" in
        "$HOME/Github/"*) exec ${claude} --agent dev "$@" ;;
      esac
      exec ${claude} "$@"
    '';
  in {
    home = {
      packages = [claudeWrapper] ++ launchers;

      file =
        lib.mapAttrs' (name: _: lib.nameValuePair ".claude/output-styles/${name}" {source = ./output-styles + "/${name}";}) styles
        // {
          # The real persona prompts are private; the public files in agents/ stand in without cartography-private.
          # Named one by one, so the pre-commit hook can check each private path exists.
          ".claude/agents/dev.md".source = config.flake.lib.private "/claude/agents/dev.md" ./agents/dev.md;
          ".claude/agents/secretary.md".source = config.flake.lib.private "/claude/agents/secretary.md" ./agents/secretary.md;
          # Private with no stand-in: it describes how she writes, so without cartography-private there is no skill.
          ".claude/skills/friendly-docs/SKILL.md" = lib.mkIf (!config.flake.lib.noPrivate) {source = inputs.private + "/claude/skills/friendly-docs/SKILL.md";};
          ".claude/statusline.sh".source = lib.getExe statusline;
          "Github/CLAUDE.md".source = ./github-CLAUDE.md;
        };

      # A copy, not a link, so Claude Code can write to it; overwritten on every switch.
      activation.claudeSettings = lib.hm.dag.entryAfter ["writeBoundary"] ''
        run mkdir -p "$HOME/.claude"
        run install -m 644 ${./settings.json} "$HOME/.claude/settings.json"
      '';
    };
  };
}
