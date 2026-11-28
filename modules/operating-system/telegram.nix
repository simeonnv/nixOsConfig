# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{self, ...}: {
  flake.nixosModules.telegram = {pkgs, ...}: {
    environment.systemPackages = [
      (self.lib.sandbox pkgs {
        package = pkgs.telegram-desktop;
        appId = "org.telegram.desktop";
        network = true;
        tray = true;
        state = [".local/share/TelegramDesktop"];
        rw = ["Downloads"];
      })
    ];
  };
}
