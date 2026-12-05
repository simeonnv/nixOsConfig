# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{
  flake.nixosModules.nix-cache = {
    config,
    lib,
    ...
  }: let
    isCacheHost = config.services.atticd.enable or false;
  in {
    nix.settings = {
      trusted-users = ["root" "@wheel"];
      connect-timeout = 5;
      stalled-download-timeout = 15;
      fallback = true;
      extra-substituters =
        [
          "https://pi.cachix.org"
          "https://nix-community.cachix.org"
          "https://devenv.cachix.org"
        ]
        ++ lib.optional (!isCacheHost) "https://cache.fravs.org/fravs";
      extra-trusted-public-keys = [
        "pi.cachix.org-1:lGeoGJaZ5ZDabuRzkcD5EBTNnDM4HJ1vqeOxlWk1Flk="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
        "fravs:uHtYJKAKP46Uoxmp1kcQCZ/X+2p2b3nk4ldtdwattRc="
      ];
    };
  };
}
