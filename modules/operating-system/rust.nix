# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.nixosModules.rust = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      pkg-config
      cmake
      gcc
      automake
      llvm
      libclang

      cargo
      rustc
      rustfmt
      clippy
      rust-analyzer
      sqlx-cli
      cargo-info
    ];
  };
}
