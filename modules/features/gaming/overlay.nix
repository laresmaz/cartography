# Performance overlay
{
  flake.modules.homeManager.gaming = {
    programs.mangohud = {
      enable = true;
      enableSessionWide = false;

      settings = {
        no_display = true;
        toggle_hud = "Shift_R+F12";

        gpu_name = true;
        gpu_stats = true;
        gpu_temp = true;
        gpu_power = true;

        cpu_stats = true;
        cpu_temp = true;

        vram = true;
        ram = true;

        fps = true;
        frametime = true;
        frame_timing = true;

        position = "top-left";
      };
    };
  };
}
