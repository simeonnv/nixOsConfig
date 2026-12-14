# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.nixosModules.jujutsu = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [jujutsu lazyjj jjui];
  };

  flake.homeModules.jujutsu = _: {
    programs = {
      jujutsu = {
        enable = true;
        userName = "simeon";
        userEmail = "simmeon.nv@proton.me";
      };
    };
  };
}
