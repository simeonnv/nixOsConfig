# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.nixosModules.screen = {pkgs, ...}: {
    environment.systemPackages = [
      pkgs.screen
    ];
  };
}
