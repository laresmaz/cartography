# TypeScript on Node (LazyVim's default) and Deno, which brings its own formatter, linter and language server.
# A project picks one: deno.json means Deno's language server, package.json means Node's.
{
  flake.modules.nixos.programming = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      nodejs
      pnpm # npm comes with nodejs; pnpm is the one worth adding
      typescript
      typescript-language-server
      tailwindcss-language-server # for tailwind-hover.nvim
      prettierd # prettier as a daemon — much faster on format-on-save
      deno
    ];
  };
}
