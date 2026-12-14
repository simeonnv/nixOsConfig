# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.homeModules.btop = _: {
    programs.btop = {
      enable = true;
      settings.rounded_corners = false;
    };
  };
}
