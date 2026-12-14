# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.homeModules.direnv = _: {
    programs.direnv = {
      enable = true;
      nix-direnv.enable = true;

      config = {
        global = {
          warn_timeout = "30s";
        };
        whitelist = {
          prefix = ["~/code"];
        };
      };

      stdlib = ''
        use_nix() {
          direnv_load nix-shell --silent "$@"
        }
      '';
    };
  };
}
