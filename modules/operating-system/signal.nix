# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{self, ...}: {
  flake.nixosModules.signal = {pkgs, ...}: {
    environment.systemPackages = [
      (self.lib.sandbox pkgs {
        package = pkgs.signal-desktop;
        appId = "org.signal.Signal";
        network = true;
        tray = true;
        state = [".config/Signal"];
        rw = ["Downloads"];
      })
    ];
  };
}
