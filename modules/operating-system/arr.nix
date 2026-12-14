# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{self, ...}: let
  root = "/srv/jellyfin";
  requestDomain = "request.fravs.org";
  seerrPort = 5055;
  qbittorrentPort = 8081;
  noLogin = {
    auth.method = "External";
  };
in {
  flake.nixosModules.arr = {lib, ...}: let
    stateDir = user: {
      mode = "0700";
      inherit user;
      group = "media";
    };
  in {
    services = {
      qbittorrent = {
        enable = true;
        group = "media";
        profileDir = "${root}/qbittorrent";
        webuiPort = qbittorrentPort;
        serverConfig = {
          LegalNotice.Accepted = true;
          BitTorrent.Session = {
            DefaultSavePath = "${root}/downloads";
            TempPath = "${root}/downloads/incomplete";
            TempPathEnabled = true;
          };
          Preferences.WebUI = {
            Address = "127.0.0.1";
            LocalHostAuth = false;
          };
        };
      };
      sonarr = {
        enable = true;
        group = "media";
        dataDir = "${root}/sonarr";
        settings = noLogin;
      };
      radarr = {
        enable = true;
        group = "media";
        dataDir = "${root}/radarr";
        settings = noLogin;
      };
      bazarr = {
        enable = true;
        group = "media";
        dataDir = "${root}/bazarr";
      };
      prowlarr = {
        enable = true;
        dataDir = "${root}/prowlarr";
        settings = noLogin;
      };
      flaresolverr.enable = true;
      seerr = {
        enable = true;
        port = seerrPort;
        stateRevision = 1;
      };
    };

    systemd = {
      tmpfiles.settings.arr = {
        "${root}/qbittorrent"."d" = stateDir "qbittorrent";
        "${root}/sonarr"."d" = stateDir "sonarr";
        "${root}/radarr"."d" = stateDir "radarr";
        "${root}/downloads"."d" = {
          mode = "2775";
          user = "qbittorrent";
          group = "media";
        };
        "${root}/seerr"."d" = {
          mode = "0700";
          user = "root";
          group = "root";
        };
      };
      mounts = [
        {
          what = "${root}/seerr";
          where = "/var/lib/private/seerr";
          options = "bind";
          wantedBy = ["local-fs.target"];
        }
      ];
      services = {
        qbittorrent.serviceConfig.UMask = "0002";
        sonarr.serviceConfig.UMask = lib.mkForce "0002";
        radarr.serviceConfig.UMask = lib.mkForce "0002";
        bazarr.serviceConfig.UMask = "0002";
      };
    };

    networking.firewall.interfaces.${self.lib.clusterNet.interface}.allowedTCPPorts = [seerrPort];
  };

  flake.nixosModules.arr-gateway = {
    services.caddy.virtualHosts.${requestDomain}.extraConfig = ''
      reverse_proxy ${self.lib.clusterNet.hosts.prodesk-server.ip}:${toString seerrPort} {
        transport http {
          dial_timeout 5s
        }
      }
    '';
  };
}
