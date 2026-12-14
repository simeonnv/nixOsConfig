# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{
  self,
  ownerProfile,
  ...
}: let
  domain = "jellyfin.fravs.org";
  httpPort = 8096;
  root = "/srv/jellyfin";
  mediaDir = {
    mode = "2775";
    user = ownerProfile.name;
    group = "media";
  };
in {
  flake.nixosModules.jellyfin = {
    hardware.graphics.enable = true;

    services.jellyfin = {
      enable = true;
      dataDir = "${root}/data";
      cacheDir = "${root}/cache";
      forceEncodingConfig = true;
      hardwareAcceleration = {
        enable = true;
        type = "vaapi";
        device = "/dev/dri/renderD128";
      };
      transcoding = {
        enableHardwareEncoding = true;
        hardwareEncodingCodecs.hevc = true;
        hardwareDecodingCodecs = {
          h264 = true;
          hevc = true;
          hevc10bit = true;
          vp9 = true;
          mpeg2 = true;
          vc1 = true;
        };
      };
    };

    users = {
      groups.media = {};
      users.jellyfin.extraGroups = ["media"];
      users.${ownerProfile.name}.extraGroups = ["media"];
    };

    systemd.tmpfiles.settings.jellyfinRoot = {
      ${root}."d" = {
        mode = "0755";
        user = "root";
        group = "root";
      };
      "${root}/media"."d" = mediaDir;
      "${root}/media/movies"."d" = mediaDir;
      "${root}/media/shows"."d" = mediaDir;
    };

    systemd.services.jellyfin.unitConfig.RequiresMountsFor = [root];

    networking.firewall.interfaces.${self.lib.clusterNet.interface}.allowedTCPPorts = [httpPort];
  };

  flake.nixosModules.jellyfin-gateway = {
    services.caddy.virtualHosts.${domain}.extraConfig = ''
      reverse_proxy ${self.lib.clusterNet.hosts.prodesk-server.ip}:${toString httpPort} {
        transport http {
          dial_timeout 5s
        }
      }
    '';
  };
}
