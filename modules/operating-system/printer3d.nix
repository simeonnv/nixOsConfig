# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{
  flake.nixosModules.printer3d = {
    pkgs,
    pkgs-stable,
    ...
  }: {
    environment.systemPackages = [
      # unstable's setuptools 82 removed pkg_resources, which octoprint's
      # bundled plugins still import at build time; take octoprint from
      # stable until upstream fixes it
      pkgs-stable.octoprint
    ];

    boot.kernelModules = ["ch341"];
  };
}
