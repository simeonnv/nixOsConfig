# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.nixosModules.fastfetch = _: {
    programs = {
      bash.interactiveShellInit = ''
        fastfetch
      '';
      zsh.interactiveShellInit = ''
        fastfetch
      '';
      fish.interactiveShellInit = ''
        fastfetch
      '';
    };
  };

  flake.homeModules.fastfetch = _: {
    programs.fastfetch = {
      enable = true;
    };
  };
}
