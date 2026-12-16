# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{
  self,
  ownerProfile,
  ...
}: let
  mkPassword = name: {config, ...}: {
    sops.secrets.user-password = {
      sopsFile = self + "/secrets/users/${name}.yaml";
      key = "hash";
      neededForUsers = true;
    };

    users = {
      mutableUsers = false;
      users.root.hashedPassword = "!";
      users.${ownerProfile.name}.hashedPasswordFile = config.sops.secrets.user-password.path;
    };
  };
in {
  flake.nixosModules.password-workstation = mkPassword "workstation";
  flake.nixosModules.password-server = mkPassword "server";
}
