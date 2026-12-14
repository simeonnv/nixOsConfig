# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{
  inputs,
  self,
  ownerProfile,
  goshoProfile,
  sashoProfile,
  ...
}: let
  domains = ["fravs.org" "larp-sec.com"];
  mailHosts = map (domain: "mail.${domain}") domains;
  hostname = "mail.fravs.org";

  sshPort = 2222;
  smtpPort = 25;
  relayPort = 2526;
  relayHost = "relay.syphoria.internal";

  gatewayWgIp = self.lib.clusterNet.hosts.gateway.ip;
  prodeskWgIp = self.lib.clusterNet.hosts.prodesk-server.ip;
  wgInterface = self.lib.clusterNet.interface;

  fileQuotaMb = 100;
  messageLimit = fileQuotaMb * 1000000 * 3 / 2;

  sopsFile = self + /secrets/syphoria.yaml;
in {
  flake.nixosModules.syphoria = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.services.syphoria;
    secrets = config.sops.secrets;
    stalwartUrl = cfg.settings.stalwart.url;
  in {
    imports = [inputs.syphoria.nixosModules.default];

    sops.secrets = {
      stalwart_admin_password = {
        inherit sopsFile;
        restartUnits = ["stalwart.service" "syphoria.service"];
      };
      cloudflare_api_token = {
        inherit sopsFile;
        restartUnits = ["stalwart.service" "acme-${hostname}.service"];
      };
    };

    sops.templates."stalwart-curl.conf" = {
      content = ''
        user = "${cfg.settings.stalwart.admin_user}:${config.sops.placeholder.stalwart_admin_password}"
      '';
      restartUnits = ["stalwart-dkim.service"];
    };

    services.syphoria = {
      enable = true;
      settings = {
        inherit domains;
        server.listen = "0.0.0.0:${toString sshPort}";
        server.hostname = hostname;
        files.quota_mb = fileQuotaMb;
        users = {
          ${ownerProfile.name} = {
            ssh_keys = [ownerProfile.sshKey];
            inherit domains;
          };
          gesha_batio = {
            ssh_keys = [goshoProfile.sshKey];
            inherit domains;
          };
          ${sashoProfile.name} = {
            ssh_keys = [sashoProfile.sshKey];
            inherit domains;
          };
        };
      };
      stalwart = {
        setup = true;
        passwordFile = secrets.stalwart_admin_password.path;
      };
      backup = {
        enable = true;
        startAt = "Mon,Wed,Fri 03:00";
        keep = 10;
      };
      api = {
        enable = true;
        useACMEHost = hostname;
      };
    };

    security.acme = {
      acceptTerms = true;
      defaults.email = ownerProfile.email;
      certs.${hostname} = {
        dnsProvider = "cloudflare";
        dnsResolver = "1.1.1.1:53";
        extraDomainNames = lib.remove hostname mailHosts;
        credentialFiles.CF_DNS_API_TOKEN_FILE = secrets.cloudflare_api_token.path;
      };
    };

    services.stalwart = {
      stateVersion = "26.05";
      package = pkgs.stalwart_0_15;
      credentials.cloudflare-token = secrets.cloudflare_api_token.path;
      settings = {
        server.hostname = hostname;
        server.listener.smtp = {
          bind = ["0.0.0.0:${toString smtpPort}"];
          protocol = "smtp";
          proxy.trusted-networks = ["127.0.0.1" gatewayWgIp];
        };
        acme.cloudflare = {
          directory = "https://acme-v02.api.letsencrypt.org/directory";
          challenge = "dns-01";
          provider = "cloudflare";
          secret = "%{file:/run/credentials/stalwart.service/cloudflare-token}%";
          contact = [ownerProfile.email];
          domains = mailHosts;
          default = true;
        };
        queue.route.gateway = {
          type = "relay";
          address = relayHost;
          port = relayPort;
          protocol = "smtp";
          tls.implicit = false;
        };
        queue.strategy.route = [
          {
            "if" = "is_local_domain('*', rcpt_domain)";
            "then" = "'local'";
          }
          {"else" = "'gateway'";}
        ];
      };
    };

    systemd.services.stalwart-dkim = {
      description = "Generate Stalwart DKIM keys";
      wantedBy = ["multi-user.target"];
      wants = ["stalwart.service"];
      after = ["stalwart.service"];
      path = [pkgs.curl pkgs.jq config.systemd.package];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        LoadCredential = ["curl:${config.sops.templates."stalwart-curl.conf".path}"];
      };
      script = ''
        api() {
          curl -sS --fail-with-body --retry 30 --retry-connrefused --retry-delay 2 \
            -K "$CREDENTIALS_DIRECTORY/curl" "$@"
        }
        created=0
        for domain in ${lib.escapeShellArgs domains}; do
          for algorithm in Rsa Ed25519; do
            reply=$(api -H 'Content-Type: application/json' \
              -d "$(jq -n --arg domain "$domain" --arg algorithm "$algorithm" '{$domain, $algorithm}')" \
              ${stalwartUrl}/api/dkim)
            case $(jq -r '.error // "created"' <<<"$reply") in
              created) created=1 ;;
              fieldAlreadyExists) ;;
              *) echo "$reply" >&2; exit 1 ;;
            esac
          done
        done
        if [ "$created" = 1 ]; then
          systemctl restart stalwart.service
        fi
      '';
    };

    networking.hosts.${gatewayWgIp} = [relayHost];

    networking.firewall = {
      allowedTCPPorts = [sshPort];
      interfaces.${wgInterface}.allowedTCPPorts = [smtpPort];
    };
  };

  flake.nixosModules.syphoria-gateway = {lib, ...}: {
    services.haproxy = {
      enable = true;
      config = ''
        frontend smtp
          bind :${toString smtpPort}
          default_backend stalwart

        backend stalwart
          server prodesk ${prodeskWgIp}:${toString smtpPort} send-proxy-v2

        frontend syphoria-ssh
          bind :${toString sshPort}
          default_backend syphoria-ssh-backend

        backend syphoria-ssh-backend
          server prodesk ${prodeskWgIp}:${toString sshPort}
      '';
    };

    services.postfix = {
      enable = true;
      settings.main = {
        myhostname = hostname;
        mydestination = [];
        inet_interfaces = "all";
        inet_protocols = "ipv4";
        mynetworks = ["127.0.0.0/8" "${prodeskWgIp}/32"];
        smtpd_relay_restrictions = ["permit_mynetworks" "reject"];
        smtp_tls_security_level = "may";
        message_size_limit = messageLimit;
        mailbox_size_limit = messageLimit;
      };
      settings.master.smtp_inet.name = lib.mkForce "${gatewayWgIp}:${toString relayPort}";
    };

    systemd.services.postfix = {
      after = ["wireguard-${wgInterface}.service"];
      wants = ["wireguard-${wgInterface}.service"];
    };

    networking.firewall = {
      allowedTCPPorts = [smtpPort sshPort];
      interfaces.${wgInterface}.allowedTCPPorts = [relayPort];
    };
  };
}
