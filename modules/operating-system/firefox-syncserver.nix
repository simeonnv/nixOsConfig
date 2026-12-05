# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{self, ...}: {
  flake.nixosModules.firefox-syncserver = {
    config,
    pkgs,
    pkgs-stable,
    ...
  }: {
    services.mysql.package = pkgs.mariadb;

    sops.secrets."firefox-syncserver.env" = {
      sopsFile = self + /secrets/firefox-syncserver.env;
      format = "dotenv";
      restartUnits = ["firefox-syncserver.service"];
    };

    services.firefox-syncserver = {
      enable = true;
      database.type = "mysql";
      package = pkgs-stable.syncstorage-rs;
      secrets = config.sops.secrets."firefox-syncserver.env".path;

      settings = {
        host = "0.0.0.0";
        port = 5000;
      };

      singleNode = {
        enable = true;
        hostname = "sync.fravs.org";
        url = "https://sync.fravs.org";
        capacity = 5;
        enableNginx = false;
        enableTLS = false;
      };
    };

    networking.firewall.interfaces.${self.lib.clusterNet.interface}.allowedTCPPorts = [5000];
  };
}
