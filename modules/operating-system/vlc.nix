# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{self, ...}: {
  flake.nixosModules.vlc = {pkgs, ...}: {
    environment.systemPackages = [
      (self.lib.sandbox pkgs {
        package = pkgs.vlc;
        appId = "org.videolan.VLC";
        network = true;
        x11 = true;
        state = [".config/vlc" ".local/share/vlc"];
        ro = ["Videos" "Music" "Pictures" "Downloads" "/run/media"];
        dbus = {
          "org.mpris.MediaPlayer2.vlc" = "own";
          "org.mpris.MediaPlayer2.vlc.*" = "own";
        };
      })
    ];
  };
}
