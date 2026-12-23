# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{
  ownerProfile,
  inputs,
  self,
  ...
}: {
  flake.homeModules.browser = {
    pkgs,
    lib,
    config,
    ...
  }: let
    system = pkgs.stdenv.hostPlatform.system;
    addons = inputs.firefox-addons.packages.${system};
    syphoria = inputs.syphoria.packages.${system}.extension;
    browser = self.lib.sandbox pkgs {
      package = config.programs.librewolf.finalPackage;
      appId = "io.gitlab.librewolf-community";
      network = true;
      localhost = true;
      state = [".librewolf"];
      rw = ["Downloads"];
      dbus = {
        "io.gitlab.librewolf.*" = "own";
        "org.mpris.MediaPlayer2.librewolf.*" = "own";
        "org.mpris.MediaPlayer2.firefox.*" = "own";
      };
    };
    logo = self.lib.fravsLogo pkgs;
  in {
    home.file."${config.programs.librewolf.configPath}/${config.programs.librewolf.profiles.${ownerProfile.name}.path}/chrome/fravs.svg".source = "${logo}/favicon.svg";

    home.packages = [
      (lib.hiPrio browser)
      (pkgs.runCommand "browser-alias" {} ''
        mkdir -p $out/bin
        ln -s ${lib.getExe browser} $out/bin/browser
        ln -s ${lib.getExe browser} $out/bin/firefox
      '')
    ];

    programs.librewolf = {
      enable = true;
      package = pkgs.librewolf.override {
        extraPrefs = ''
          lockPref("identity.sync.tokenserver.uri", "https://sync.fravs.org/1.0/sync/1.5");
          lockPref("privacy.sanitize.sanitizeOnShutdown", false);
          lockPref("privacy.clearOnShutdown_v2.cookiesAndStorage", false);
        '';
      };
      profiles.${ownerProfile.name} = {
        inherit (ownerProfile) name;
        isDefault = true;

        extensions = {
          force = true;
          packages = with addons; [
            foxyproxy-standard
            istilldontcareaboutcookies
            return-youtube-dislikes
            ublock-origin
            syphoria
          ];
        };

        settings = {
          "browser.toolbars.bookmarks.visibility" = "always";
          "identity.fxaccounts.enabled" = true;
          "privacy.sanitize.sanitizeOnShutdown" = false;
          "services.sync.prefs.sync.privacy.sanitize.sanitizeOnShutdown" = false;
          "signon.rememberSignons" = true;
          "signon.autofillForms" = true;
          "extensions.autoDisableScopes" = 0;
          "xpinstall.signatures.required" = false;
          "toolkit.legacyUserProfileCustomizations.stylesheets" = true;
          "intl.accept_languages" = "en-US, en";
          "intl.locale.requested" = "en-US";
          "intl.regional_prefs.use_os_locales" = false;
          "browser.search.region" = "US";
          "browser.newtabpage.activity-stream.showSponsored" = false;
          "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
          "browser.newtabpage.activity-stream.feeds.section.topstories" = false;
          "browser.newtabpage.activity-stream.feeds.topsites" = true;
          "browser.newtabpage.activity-stream.showWeather" = false;
          "browser.topsites.contile.enabled" = false;
          "privacy.resistFingerprinting" = false;
          "privacy.fingerprintingProtection" = true;
          "privacy.fingerprintingProtection.overrides" = "+AllTargets,-CSSPrefersColorScheme";
          "widget.dmabuf.force-enabled" = true;
          "browser.download.dir" = "${config.home.homeDirectory}/Downloads";
          "browser.download.folderList" = 2;
          "browser.download.start_downloads_in_tmp_dir" = false;
          "browser.download.always_ask_before_handling_new_types" = false;
        };

        search = {
          force = true;
          default = "startpage-en";
          order = ["startpage-en" "google-en"];
          engines = {
            startpage-en = {
              name = "Startpage (EN)";
              urls = [
                {
                  template = "https://www.startpage.com/sp/search";
                  params = [
                    {
                      name = "query";
                      value = "{searchTerms}";
                    }
                    {
                      name = "cat";
                      value = "web";
                    }
                    {
                      name = "pl";
                      value = "opensearch";
                    }
                    {
                      name = "language";
                      value = "english";
                    }
                  ];
                }
              ];
              iconMapObj."16" = "https://www.startpage.com/favicon.ico";
              definedAliases = ["@sp"];
            };
            google-en = {
              name = "Google (EN)";
              urls = [
                {
                  template = "https://www.google.com/search";
                  params = [
                    {
                      name = "q";
                      value = "{searchTerms}";
                    }
                    {
                      name = "hl";
                      value = "en";
                    }
                    {
                      name = "gl";
                      value = "us";
                    }
                  ];
                }
              ];
              iconMapObj."16" = "https://www.google.com/favicon.ico";
              definedAliases = ["@g"];
            };
            google.metaData.hidden = true;
          };
        };

        userChrome = ''
          :root {
            --border-radius-small: 0 !important;
            --border-radius-medium: 0 !important;
            --border-radius-large: 0 !important;
            --tab-border-radius: 0 !important;
            --toolbarbutton-border-radius: 0 !important;
            --arrowpanel-border-radius: 0 !important;
            --urlbar-icon-border-radius: 0 !important;
          }
          * { border-radius: 0 !important; }

          .tab-icon-image[src="chrome://branding/content/icon32.png"] {
            content: url("fravs.svg") !important;
          }
        '';

        userContent = ''
          @-moz-document url-prefix("about:") {
            * { border-radius: 0 !important; }
          }

          @-moz-document url("about:newtab"), url("about:home") {
            .logo-and-wordmark .logo,
            .logo-and-wordmark .wordmark { display: none !important; }
            .logo-and-wordmark::after {
              content: "]T[";
              font-family: "MxPlus IBM VGA 8x16";
              font-size: 96px;
              color: #c4a7e7;
            }
          }
        '';
      };
    };

    stylix.targets.librewolf = {
      profileNames = [ownerProfile.name];
      colorTheme.enable = true;
    };
  };
}
