# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{
  pkgs,
  ownerProfile,
  ...
}: let
  authorizedKeys = [ownerProfile.sshKey];
in {
  flake.nixosModules.ssh = {pkgs, ...}: {
    networking.firewall.allowedTCPPorts = [22];
    services.openssh = {
      enable = true;
      settings = {
        PermitRootLogin = "no";
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
      };
    };

    users.users.${ownerProfile.name}.openssh.authorizedKeys.keys = authorizedKeys;
  };
}
