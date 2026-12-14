# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.nixosModules.git = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [git lazygit];
    programs.lazygit = {
      enable = true;
    };
    programs.git = {
      enable = true;
    };
  };

  flake.homeModules.git = _: {
    programs = {
      git = {
        enable = true;
        settings = {
          user.name = "simeon";
          user.email = "simmeon.nv@proton.me";
          pull.rebase = false;
        };
      };
      gh = {
        enable = true;
        gitCredentialHelper.enable = true;
      };
      lazygit = {
        enable = true;
        settings.gui.border = "single";
      };
    };
  };
}
