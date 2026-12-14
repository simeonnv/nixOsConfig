# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{self, ...}: let
  domain = "cache.fravs.org";
  cacheName = "fravs";
  httpPort = 8180;
  localUrl = "http://127.0.0.1:${toString httpPort}";
in {
  flake = {
    nixosModules = {
      attic = {
        config,
        lib,
        pkgs,
        ...
      }: let
        cfg = config.services.atticd;
        serverConfig = (pkgs.formats.toml {}).generate "atticd-setup.toml" cfg.settings;
        trustedKeys = (config.nix.settings.trusted-public-keys or []) ++ (config.nix.settings.extra-trusted-public-keys or []);
        upstreamKeyNames = lib.unique (lib.filter (name: name != cacheName) (map (key: lib.head (lib.splitString ":" key)) trustedKeys));
        upstreamArgs = lib.concatMapStringsSep " " (name: "--upstream-cache-key-name ${lib.escapeShellArg name}") upstreamKeyNames;
      in {
        sops.secrets."attic.env" = {
          sopsFile = self + /secrets/attic.env;
          format = "dotenv";
          restartUnits = ["atticd.service" "atticd-setup.service"];
        };

        services.atticd = {
          enable = true;
          environmentFile = config.sops.secrets."attic.env".path;
          settings = {
            listen = "0.0.0.0:${toString httpPort}";
            api-endpoint = "https://${domain}/";
            compression.type = "zstd";
            garbage-collection = {
              interval = "12 hours";
              default-retention-period = "3 months";
            };
          };
        };

        systemd.services.atticd-setup = {
          description = "Declaratively create and configure the ${cacheName} attic cache";
          wantedBy = ["multi-user.target"];
          after = ["atticd.service"];
          requires = ["atticd.service"];
          path = [cfg.package pkgs.attic-client pkgs.curl];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            DynamicUser = true;
            PrivateTmp = true;
            EnvironmentFile = cfg.environmentFile;
          };
          script = ''
            export XDG_CONFIG_HOME=$(mktemp -d)
            for _ in $(seq 60); do
              curl -sf -o /dev/null ${localUrl} && break
              sleep 1
            done
            token=$(atticadm -f ${serverConfig} make-token --sub atticd-setup --validity 5m \
              --pull ${cacheName} --create-cache ${cacheName} --configure-cache ${cacheName} \
              --configure-cache-retention ${cacheName})
            attic login local ${localUrl} "$token" >/dev/null
            attic cache info local:${cacheName} >/dev/null 2>&1 || attic cache create local:${cacheName} --public
            attic cache configure local:${cacheName} --public ${upstreamArgs}
          '';
        };

        networking.firewall.interfaces.${self.lib.clusterNet.interface}.allowedTCPPorts = [httpPort];
      };
      attic-gateway = {
        services.caddy.virtualHosts.${domain}.extraConfig = ''
          reverse_proxy ${self.lib.clusterNet.hosts.prodesk-server.ip}:${toString httpPort} {
            transport http {
              dial_timeout 5s
            }
          }
        '';
      };
      attic-push = {
        config,
        lib,
        pkgs,
        ...
      }: let
        tokenPath = "/run/credentials/attic-watch-store.service/token";
        clientConfig = pkgs.writeTextDir "attic/config.toml" ''
          default-server = "${cacheName}"

          [servers.${cacheName}]
          endpoint = "https://${domain}/"
          token-file = "${tokenPath}"
        '';
      in {
        sops.secrets.attic-push-token = {
          sopsFile = self + /secrets/attic-push.yaml;
          key = "token";
          restartUnits = ["attic-watch-store.service"];
        };

        environment.systemPackages = [pkgs.attic-client];

        systemd.services.attic-watch-store = {
          description = "Push locally built store paths to ${domain}";
          wantedBy = ["multi-user.target"];
          wants = ["network-online.target"];
          after = ["network-online.target" "nix-daemon.socket"];
          environment = {
            XDG_CONFIG_HOME = "${clientConfig}";
            XDG_CACHE_HOME = "/var/cache/attic-watch-store";
          };
          serviceConfig = {
            ExecStart = "${lib.getExe' pkgs.attic-client "attic"} watch-store ${cacheName}:${cacheName}";
            LoadCredential = "token:${config.sops.secrets.attic-push-token.path}";
            DynamicUser = true;
            CacheDirectory = "attic-watch-store";
            Restart = "always";
            RestartSec = 30;
          };
        };
      };
    };
  };
}
