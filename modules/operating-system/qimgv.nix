# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{self, ...}: {
  flake.nixosModules.qimgv = {pkgs, ...}: {
    environment.systemPackages = [
      (self.lib.sandbox pkgs {
        package = pkgs.qimgv;
        appId = "io.github.easymodo.qimgv";
        state = [".config/qimgv"];
        rw = ["Pictures" "Downloads"];
        ro = ["Documents" "Videos" "/run/media"];
      })
    ];
  };
}
