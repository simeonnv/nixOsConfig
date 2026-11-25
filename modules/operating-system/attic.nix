# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{self, ...}: let
  domain = "cache.fravs.org";
  httpPort = 8180;
in {
  flake.nixosModules.attic = {config, ...}: {
    sops.secrets."attic.env" = {
      sopsFile = self + /secrets/attic.env;
      format = "dotenv";
      restartUnits = ["atticd.service"];
    };

    services.atticd = {
      enable = true;
      environmentFile = config.sops.secrets."attic.env".path;
      settings = {
        listen = "127.0.0.1:${toString httpPort}";
        api-endpoint = "https://${domain}/";
        compression.type = "zstd";
        garbage-collection = {
          interval = "12 hours";
          default-retention-period = "3 months";
        };
      };
    };

    services.rathole.settings.client.services.attic.local_addr = "127.0.0.1:${toString httpPort}";
  };

  flake.nixosModules.attic-gateway = {
    services.rathole.settings.server.services.attic.bind_addr = "127.0.0.1:${toString httpPort}";

    services.caddy.virtualHosts.${domain}.extraConfig = ''
      reverse_proxy 127.0.0.1:${toString httpPort}
    '';
  };

  flake.nixosModules.attic-push = {
    lib,
    pkgs,
    ...
  }: {
    environment.systemPackages = [pkgs.attic-client];

    systemd.user.services.attic-watch-store = {
      description = "Push locally built store paths to cache.fravs.org";
      wantedBy = ["default.target"];
      wants = ["network-online.target"];
      after = ["network-online.target"];
      unitConfig.ConditionPathExists = "%h/.config/attic/config.toml";
      serviceConfig = {
        ExecStart = "${lib.getExe' pkgs.attic-client "attic"} watch-store fravs:fravs";
        Restart = "always";
        RestartSec = 30;
      };
    };
  };
}
