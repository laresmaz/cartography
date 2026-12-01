# Music, video and photo tools; the spotify_player TUI is in spotify-player.nix.
{
  flake.modules.homeManager.media = {pkgs, ...}: {
    home.packages = with pkgs; [
      spotify
      vlc
      # Real-ESRGAN photo upscaler (run it through nvidia-offload so it uses the RTX 3050), and ImageMagick to resize around it.
      realesrgan-ncnn-vulkan
      imagemagick
    ];
  };
}
