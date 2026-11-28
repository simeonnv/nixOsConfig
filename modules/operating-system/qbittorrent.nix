# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{self, ...}: {
  flake.nixosModules.qbittorrent = {pkgs, ...}: {
    environment.systemPackages = [
      (self.lib.sandbox pkgs {
        package = pkgs.qbittorrent;
        appId = "org.qbittorrent.qBittorrent";
        network = true;
        hostNetwork = true;
        tray = true;
        state = [".config/qBittorrent" ".local/share/qBittorrent"];
        rw = ["Downloads"];
      })
    ];
  };
}
