{ inputs, ... }:
let
  firefox-addons = system: inputs.nur.legacyPackages.${system}.repos.rycee.firefox-addons;
  search-nixos = "https://search.nixos.org";
in
{
  flake.modules.homeManager.desktop =
    { lib, pkgs, ... }:
    let
      isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
      addons = firefox-addons pkgs.stdenv.hostPlatform.system;
    in
    {
      home.packages = lib.optionals isDarwin [ pkgs.firefox-bin-unwrapped ];

      home.activation.firefoxLaunchdEnvironment = lib.mkIf isDarwin (
        lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          /bin/launchctl setenv MOZ_LEGACY_PROFILES 1
        ''
      );

      programs.firefox = {
        enable = true;
        package = lib.mkIf isDarwin null;

        policies = {
          # Updates & Background Services
          AppAutoUpdate = false;
          BackgroundAppUpdate = false;

          # Feature Disabling
          DisableFirefoxStudies = true;
          DisableFirefoxAccounts = true;
          DisableFirefoxScreenshots = true;
          DisableForgetButton = true;
          DisableMasterPasswordCreation = true;
          DisableProfileImport = true;
          DisableProfileRefresh = true;
          DisableSetDesktopBackground = true;
          DisablePocket = true;
          DisableTelemetry = true;
          DisableFormHistory = true;
          DisablePasswordReveal = true;

          # Access Restrictions
          BlockAboutProfiles = true;
          BlockAboutSupport = true;

          # UI and Behavior
          DisplayMenuBar = "never";
          DontCheckDefaultBrowser = true;
          OfferToSaveLogins = false;
        };

        profiles.default = {
          extensions.packages = with addons; [
            ublock-origin
            sponsorblock
            bitwarden
            #bypass-paywalls-clean
            refined-github
            web-clipper-obsidian
            reddit-enhancement-suite
            zotero-connector
            darkreader
          ];

          search = {
            force = true;
            default = "google";
            privateDefault = "google";

            engines = {
              "Nix Packages" = {
                urls = [
                  {
                    template = "${search-nixos}/packages?channel=unstable";
                    params = [
                      {
                        name = "query";
                        value = "{searchTerms}";
                      }
                    ];
                  }
                ];
                icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
                definedAliases = [ "@np" ];
              };

              "NixOS Options" = {
                urls = [
                  {
                    template = "${search-nixos}/options?channel=unstable&type=options";
                    params = [
                      {
                        name = "query";
                        value = "{searchTerms}";
                      }
                    ];
                  }
                ];
                icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
                definedAliases = [ "@no" ];
              };

              "Darwin Options" = {
                urls = [
                  {
                    template = "${search-nixos}/options?channel=unstable&source=darwin&type=options";
                    params = [
                      {
                        name = "query";
                        value = "{searchTerms}";
                      }
                    ];
                  }
                ];
                icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
                definedAliases = [ "@da" ];
              };

              "Home Manager Options" = {
                urls = [
                  {
                    template = "${search-nixos}/options?channel=unstable&source=home_manager&type=options";
                    params = [
                      {
                        name = "query";
                        value = "{searchTerms}";
                      }
                    ];
                  }
                ];
                icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
                definedAliases = [ "@hm" ];
              };

              "NixOS Wiki" = {
                urls = [
                  {
                    template = "https://wiki.nixos.org/w/index.php";
                    params = [
                      {
                        name = "search";
                        value = "{searchTerms}";
                      }
                    ];
                  }
                ];
                icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
                definedAliases = [ "@nw" ];
              };
            };
          };

          settings = {
            "security.webauth.webauthn_enable_softtoken" = true;

            "browser.toolbars.bookmarks.visibility" = "always";
            "extensions.activeThemeID" = "firefox-compact-dark@mozilla.org";
          };
        };
      };
    };
}
