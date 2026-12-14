# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{
  pkgs,
  inputs,
  ownerProfile,
  self,
  ...
}: {
  flake.homeModules.discord = {
    config,
    pkgs,
    ...
  }: let
    phoenixPkg = config.programs.nixcord.finalPackage.phoenix;
    phoenixLauncher = pkgs.writeShellScriptBin "discord-phoenix" ''
      if [ -x /run/wrappers/bin/mullvad-exclude ] && { [ -d /sys/fs/cgroup/net_cls/mullvad-exclusions ] || [ -d /sys/fs/cgroup/mullvad-exclusions ]; }; then
        exec /run/wrappers/bin/mullvad-exclude ${phoenixPkg}/bin/discord-phoenix "$@"
      fi
      exec ${phoenixPkg}/bin/discord-phoenix "$@"
    '';
    concordMpv = self.lib.sandbox pkgs {
      package = pkgs.mpv;
      appId = "io.mpv.Concord";
      network = true;
      hostNetwork = true;
      state = [".local/state/concord-mpv"];
    };
  in {
    imports = [inputs.nixcord.homeModules.nixcord];

    nixpkgs.config.allowUnfree = true;
    nixpkgs.config.permittedInsecurePackages = ["openssl-1.1.1w"];

    home.packages = [
      (pkgs.symlinkJoin {
        name = "concord";
        paths = [inputs.concord.packages.${pkgs.stdenv.hostPlatform.system}.default];
        nativeBuildInputs = [pkgs.makeWrapper];
        postBuild = ''
          wrapProgram $out/bin/concord \
            --prefix LD_LIBRARY_PATH : ${pkgs.lib.makeLibraryPath [pkgs.libglvnd]} \
            --prefix PATH : ${concordMpv}/bin \
            --run 'export TMPDIR="$HOME/.local/state/concord-mpv"; mkdir -p "$TMPDIR"'
        '';
      })
      (pkgs.symlinkJoin {
        name = "discord-phoenix";
        paths = [phoenixPkg];
        postBuild = ''
          rm -f $out/bin/discord-phoenix
          ln -s ${phoenixLauncher}/bin/discord-phoenix $out/bin/discord-phoenix
        '';
      })
      (self.lib.sandbox pkgs {
        package = pkgs.mpv;
        appId = "io.mpv.Mpv";
        network = true;
        state = [".local/state/mpv"];
        ro = [".config/mpv" "Videos" "Music" "Pictures" "Downloads" "/run/media"];
      })
    ];

    stylix.targets.nixcord.enable = false;

    programs.nixcord = {
      enable = true;

      user = ownerProfile.name;

      discord.enable = false;
      discord.phoenix = {
        enable = true;
        installPackage = false;

        sunbird = {
          enable = true;

          config.themes.rose-pine = pkgs.writeText "rose-pine.theme.css" ''
            /**
             * @name Rosé Pine
             * @description Rosé Pine palette for Discord Phoenix
             * @mode dark
             */

            :root {
              --bg-tertiary: #191724;
              --bg-secondary: #1f1d2e;
              --bg-primary: #191724;
              --bg-elevated: #26233a;
              --accent-color: #ebbcba;
              --text-normal: #e0def4;
              --text-muted: #908caa;
              --ui-border-color: #403d52;
            }
          '';

          config.plugins = {
            anonymise-file-names.enable = true;
            bigger-stream-preview.enable = true;
            clear-urls.enable = true;
            desktop-themes = {
              enable = true;
              theme = "file:rose-pine.theme.css";
            };
            disable-call-idle.enable = true;
            fakenitro.enable = true;
            favorite-anything.enable = true;
            game-activity-toggle.enable = true;
            gif-names.enable = true;
            gif-provider-switcher = {
              enable = true;
              provider = "tenor";
            };
            member-count.enable = true;
            message-logger = {
              enable = true;
              keepAcrossRestarts = true;
            };
            no-ads.enable = true;
            no-animations.enable = true;
            notification-volume.enable = true;
            questify = {
              enable = true;
              notify = false;
              hide = "all";
            };
            reviewdb.enable = true;
            session-notifier.enable = true;
            show-me-your-name.enable = true;
            show-timeout-duration.enable = true;
            translate.enable = true;
            voice-indicator.enable = true;
          };
        };
      };
    };
  };
}
