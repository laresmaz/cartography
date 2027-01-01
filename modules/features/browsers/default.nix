# Browsers: Zen locked down with Firefox policies, Tor Browser at its Safest level, Chrome and ungoogled-chromium.
{inputs, ...}: {
  flake.modules.homeManager.browsers = {
    config,
    lib,
    pkgs,
    ...
  }: {
    imports = [inputs.zen-browser.homeModules.beta];

    home.packages = [
      pkgs.google-chrome # Eluney uses it
      pkgs.ungoogled-chromium
      (pkgs.tor-browser.override {extraPrefs = ''lockPref("browser.security_level.security_slider", 1);'';})
    ];

    programs.zen-browser = lib.mkMerge [
      {
        enable = true;
        policies = {
          DisableTelemetry = true;
          DisableFirefoxStudies = true;
          DisableFeedbackCommands = true;
          DisablePocket = true;
          HttpsOnlyMode = "force_enabled";
          AutofillCreditCardEnabled = false;
          EnableTrackingProtection = {
            Value = true;
            Locked = true;
            Cryptomining = true;
            Fingerprinting = true;
            EmailTracking = true;
            SuspectedFingerprinting = true; # adds noise to canvas, fonts and other fingerprinting signals
          };
          FirefoxSuggest = {
            WebSuggestions = false;
            SponsoredSuggestions = false;
            ImproveSuggest = false;
            Locked = true;
          };
          ExtensionSettings = {
            "uBlock0@raymondhill.net" = {
              install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
              installation_mode = "force_installed";
              private_browsing = true;
            };
            # Vimium
            "{d7742d87-e61d-4b78-b8a1-b469842139fa}" = {
              install_url = "https://addons.mozilla.org/firefox/downloads/latest/vimium-ff/latest.xpi";
              installation_mode = "force_installed";
              private_browsing = true;
            };
          };
        };
      }

      # Samantha only: Duck duck go.
      (lib.mkIf (config.home.username == "samantha") {
        policies = {
          PasswordManagerEnabled = false; # Proton Pass does this
          OfferToSaveLogins = false;
          ExtensionSettings."78272b6fa58f4a1abaac99321d503a20@proton.me" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/proton-pass/latest.xpi";
            installation_mode = "force_installed";
            private_browsing = true;
          };
        };
        profiles."Default Profile" = {
          path = "aok7kvt0.Default Profile";
          isDefault = true;
          search = {
            default = "ddg";
            privateDefault = "ddg";
            force = true;
          };
        };
      })
    ];
  };
}
