# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{
  pkgs,
  ownerProfile,
  ...
}: let
  authorizedKeys = [
    ownerProfile.sshMldsa44Ed25519Key
    ownerProfile.sshRsa8192Key
  ];
in {
  flake.nixosModules.ssh = {
    pkgs,
    lib,
    ...
  }: {
    networking.firewall.allowedTCPPorts = [22];
    services.openssh = {
      enable = true;
      settings = {
        PermitRootLogin = "no";
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        ClientAliveInterval = 30;
        ClientAliveCountMax = 3;
      };
      extraConfig = lib.mkAfter ''
        Match User ${ownerProfile.name}
          AuthenticationMethods publickey,publickey
      '';
    };

    users.users.${ownerProfile.name}.openssh.authorizedKeys.keys = authorizedKeys;
  };
}
