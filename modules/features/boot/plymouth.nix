# A graphical boot splash
{
  flake.modules.nixos.plymouth = {pkgs, ...}: {
    boot = {
      plymouth = {
        enable = true;
        theme = "lone";
        themePackages = [
          (pkgs.adi1090x-plymouth-themes.override {
            selected_themes = ["lone"];
          })
        ];
      };

      kernelParams = ["splash"];
    };
  };
}
