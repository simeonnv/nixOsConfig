# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{
  pkgs,
  inputs,
  ownerProfile,
  self,
  ...
}: {
  flake.homeModules.discord = {pkgs, ...}: let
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
      (self.lib.sandbox pkgs {
        package = pkgs.mpv;
        appId = "io.mpv.Mpv";
        network = true;
        state = [".local/state/mpv"];
        ro = [".config/mpv" "Videos" "Music" "Pictures" "Downloads" "/run/media"];
      })
    ];

    # stylix would otherwise inject its own generated theme and enable it over system24
    stylix.targets.nixcord.enable = false;

    programs.nixcord = {
      enable = true;

      discord.enable = false;
      equibop.enable = true;
      equibop.package = pkgs.equibop.overrideAttrs (old: {
        postFixup =
          (old.postFixup or "")
          + ''
            wrapProgram $out/bin/equibop \
              --add-flags "--disable-gpu-memory-buffer-video-frames"
          '';
      });

      user = ownerProfile.name;

      config.themeLinks = ["https://refact0r.github.io/system24/theme/flavors/system24-rose-pine.theme.css"];
      # equicord only applies links listed in enabledThemeLinks, unlike vanilla vencord
      config.enabledThemeLinks = ["https://refact0r.github.io/system24/theme/flavors/system24-rose-pine.theme.css"];

      config.plugins = {
        accountPanelServerProfile.enable = true;
        alwaysTrust.enable = true;
        anonymiseFileNames.enable = true;
        betterGifPicker.enable = true;
        betterInvites.enable = true;
        betterSessions.enable = true;
        betterSettings.enable = true;
        betterUploadButton.enable = true;
        biggerStreamPreview.enable = true;
        characterCounter.enable = true;
        clearUrls.enable = true;
        disableCallIdle.enable = true;
        disableDeepLinks.enable = true;
        equicordHelper.enable = true;
        experiments.enable = true;
        fakeNitro.enable = true;
        fakeProfileThemes.enable = true;
        favoriteEmojiFirst.enable = true;
        favouriteAnything.enable = true;
        fixCodeblockGap.enable = true;
        forceOwnerCrown.enable = true;
        gameActivityToggle.enable = true;
        gifCollections.enable = true;
        gifMaker = {
          enable = true;
          lastWidth = 849;
          lastHeight = 720;
          lastCaptionMode = "caption";
          lastCaptionText = "edawat";
          lastBubbleTipBase = 0.0;
        };
        homeTyping.enable = true;
        ignoreCalls.enable = true;
        iLoveSpam.enable = true;
        imageFilename.enable = true;
        imageLink.enable = true;
        imageZoom = {
          enable = true;
          size = 4120.0;
          zoom = 3.3999999999999995;
        };
        memberCount.enable = true;
        messageLogger.enable = true;
        messageLoggerEnhanced = {
          enable = true;
        };
        messageTranslate = {
          enable = true;
          autoTranslate = false;
        };
        moyai.enable = true;
        newPluginsManager.enable = true;
        noMiddleClickPaste.enable = true;
        noNitroUpsell.enable = true;
        noPushToTalk.enable = true;
        notificationVolume.enable = true;
        noTypingAnimation.enable = true;
        questify = {
          enable = true;
          disableQuestsEverything = true;
          questButtonBadgeCount = 15;
        };
        reviewDb.enable = true;
        saveFavoriteGifs.enable = true;
        serverInfo.enable = true;
        showConnections.enable = true;
        showHiddenChannels.enable = true;
        showHiddenThings.enable = true;
        showMeYourName.enable = true;
        tenorGifSearch.enable = true;
        themeAttributes.enable = true;
        themeLibrary.enable = true;
        userVoiceShow.enable = true;
        volumeBooster.enable = true;
        webContextMenus.enable = true;
        webKeybinds.enable = true;
        whoReacted.enable = true;
        whosWatching.enable = true;
      };

      extraConfig.plugins = {
        BetterGifLoad = {
          enable = true;
          gifQuality = 1;
        };
      };
    };

    # environment.systemPackages = [
    #   pkgs.equibop
    # ];
  };
}
