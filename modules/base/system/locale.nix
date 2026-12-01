# Spanish locale and Madrid time, for both the system and the ISO.
let
  locale = {
    i18n.defaultLocale = "es_ES.UTF-8";

    time.timeZone = "Europe/Madrid";
  };
in {
  flake.modules.nixos = {
    nixos = locale;
    iso = locale;
  };
}
