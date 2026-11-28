# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{self, ...}: {
  flake.nixosModules.viber = {
    pkgs,
    pkgs-multiverse,
    ...
  }: let
    viber = pkgs-multiverse.version "viber" "27.3.0.2";
  in {
    environment.systemPackages = [
      (self.lib.sandbox pkgs {
        package = pkgs.symlinkJoin {
          inherit (viber) name;
          paths = [viber];
          postBuild = ''
            rm $out/share/applications/viber.desktop
            substitute ${viber}/share/applications/viber.desktop $out/share/applications/viber.desktop \
              --replace-fail ${viber}/opt/viber/Viber viber
          '';
        };
        appId = "com.viber.Viber";
        binPath = "bin/viber";
        network = true;
        x11 = true;
        tray = true;
        state = [".ViberPC"];
        rw = ["Downloads"];
      })
    ];
  };
}
