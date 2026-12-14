# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.nixosModules.file-roller = {pkgs, ...}: {
    environment.systemPackages = [
      pkgs.file-roller
    ];
  };
}
