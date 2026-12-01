# C#: Roslyn for the language server and csharpier for formatting, since dotnet has no built-in formatter.
{
  flake.modules.nixos.programming = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      dotnet-sdk
      omnisharp-roslyn # language server
      csharpier # formatter
      netcoredbg # debugger
    ];
  };
}
