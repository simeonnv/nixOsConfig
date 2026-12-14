# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.homeModules.yazi = _: {
    programs.yazi = {
      enable = true;
      shellWrapperName = "yy";
    };
  };
}
