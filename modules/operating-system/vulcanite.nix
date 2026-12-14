# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{
  inputs,
  self,
  ownerProfile,
  ...
}: let
  domain = "vulcanite.xyz";
  port = 4433;
in {
  flake = {
    nixosModules = {
      vulcanite-server = {config, ...}: let
        certificates = config.security.acme.certs.${domain}.directory;
      in {
        imports = [inputs.vulcanite.nixosModules.vulcanite-server];

        sops.secrets.vulcanite_cloudflare_api_token = {
          sopsFile = self + /secrets/vulcanite.yaml;
          key = "cloudflare_api_token";
          restartUnits = ["acme-order-renew-${domain}.service"];
        };

        security.acme = {
          acceptTerms = true;
          defaults.email = ownerProfile.email;
          certs.${domain} = {
            dnsProvider = "cloudflare";
            dnsResolver = "1.1.1.1:53";
            credentialFiles.CF_DNS_API_TOKEN_FILE = config.sops.secrets.vulcanite_cloudflare_api_token.path;
            group = "vulcanite-server";
            reloadServices = ["vulcanite-server.service"];
          };
        };

        services.vulcanite-server = {
          enable = true;
          settings = {
            inherit domain;
            listen = "0.0.0.0:${toString port}";
            tls = {
              mode = "files";
              certificate = "${certificates}/fullchain.pem";
              key = "${certificates}/key.pem";
            };
            auth.pow.base = {
              memory_kib = 65536;
              iterations = 1;
              solutions = 6;
              difficulty_bits = 7;
              stamp_bits = 24;
            };
            delivery = {
              call_user_upload_kbit_per_second = 15000;
              call_user_upload_kbit_burst = 30000;
            };
          };
        };

        systemd.services.vulcanite-server = {
          wants = ["acme-${domain}.service"];
          after = ["acme-${domain}.service"];
        };

        networking.firewall.interfaces.${self.lib.clusterNet.interface}.allowedUDPPorts = [port];
      };
      vulcanite-gateway = {
        networking.firewall.allowedUDPPorts = [port];
        networking.clusterWg.udpForwards = [
          {
            inherit port;
            destinationAddr = self.lib.clusterNet.hosts.prodesk-server.ip;
            destinationPort = port;
          }
        ];
      };
      vulcanite = {
        imports = [inputs.vulcanite.nixosModules.vulcanite];

        programs.vulcanite.enable = true;
      };
    };
  };
}
