# VS Code: Maple Mono NF to match the terminal, and alejandra to match nix fmt.
{
  flake.modules.homeManager.programming = {pkgs, ...}: let
    maxLineWidth = 100;
  in {
    programs.vscode = {
      enable = true;

      profiles.default = {
        userSettings = {
          editor = {
            fontFamily = "'Maple Mono NF', monospace";
            fontSize = 14;
            formatOnSave = true;
            tabSize = 2;
            insertSpaces = true;
            detectIndentation = true;
            renderWhitespace = "selection";
            rulers = [maxLineWidth];
            wordWrap = "on";
            wordWrapColumn = maxLineWidth;
          };

          "rewrap.wrappingColumn" = maxLineWidth;

          explorer = {
            confirmDragAndDrop = false;
            confirmDelete = false;
          };

          git = {
            enableSmartCommit = true; # commit all when nothing is staged
            confirmSync = false;
            autofetch = "all";
            autofetchPeriod = 120;
            closeDiffOnOperation = true;
            allowForcePush = true;
            confirmForcePush = false;
          };

          files = {
            trimFinalNewlines = true;
            trimTrailingWhitespace = true;
            insertFinalNewline = true;
          };

          "terminal.integrated" = {
            fontFamily = "'Maple Mono NF', monospace";
            "tabs.enabled" = false;
            scrollback = 5000;
          };

          "todo-tree" = {
            general = {
              showActivityBarBadge = true;
              tags = ["TODO" "FIXME" "NOTE"];
            };
            "regex.regex" = "(^|\s||#|<!--|;|/\*)($TAGS)(:|\s|$)";
          };

          "nix.enableLanguageServer" = true;
          "nix.serverPath" = "nixd";
          "nix.serverSettings".nixd.formatting.command = ["alejandra"];

          "[markdown]"."editor.wordWrap" = "bounded";
        };

        extensions = with pkgs.vscode-extensions; [
          jnoortheen.nix-ide
          streetsidesoftware.code-spell-checker
          yzhang.markdown-all-in-one
          prettier.prettier-vscode
          bradlc.vscode-tailwindcss
          yoavbls.pretty-ts-errors
          ms-python.vscode-pylance
          ms-python.python
          redhat.vscode-yaml
          charliermarsh.ruff
          golang.go
          ms-dotnettools.csharp
          denoland.vscode-deno
          stkb.rewrap
          vscodevim.vim
          gruntfuggly.todo-tree
        ];
      };
    };
  };
}
