# Google Cloud CLI for the Google Cloud intro programming course.
{
  flake.modules.nixos.programming = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      google-cloud-sdk # gcloud, gsutil, bq
    ];
  };
}
