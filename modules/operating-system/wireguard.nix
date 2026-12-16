{self, ...}: let
  hostSopsFile = name: self + "/secrets/wireguard/${name}.yaml";

  clusterNet = {
    interface = "wg-cluster";
    port = 51820;
    subnet = "10.100.0.0/24";
    prefixLength = 24;
    gatewayHost = "51.195.40.164";
    gatewayEndpoint = "51.195.40.164:51820";
    mullvadFwMark = "0x6d6f6c65";
    mullvadCtMark = "0x00000f41";
    hosts = {
      gateway = {
        ip = "10.100.0.1";
        publicKey = "m7qDTPYsSa+DIrrJ6E2/lFXKz9+2EJWc8z2r/NXLPhI=";
        secretKey = "gateway_private_key";
      };
      prodesk-server = {
        ip = "10.100.0.2";
        publicKey = "fQewJl+XmU+YUOekGW2c7LKiTXA7fgVp0uJDqq2fQQg=";
        secretKey = "prodesk_server_private_key";
        pskKey = "prodesk_server_psk";
      };
      desktop = {
        ip = "10.100.0.3";
        publicKey = "5SKUFdex+qZhzr/dJfqa0ZQmw5gKtyiao6R9zqBypBI=";
        secretKey = "desktop_private_key";
        pskKey = "desktop_psk";
      };
    };
  };

  iface = clusterNet.interface;
  clients = removeAttrs clusterNet.hosts ["gateway"];
in {
  flake = {
    lib.clusterNet = clusterNet;
    nixosModules.wireguard-gateway = {
      config,
      lib,
      pkgs,
      ...
    }: let
      sopsFile = hostSopsFile "gateway";
      udpForwards = config.networking.clusterWg.udpForwards;
      nftBin = lib.getExe pkgs.nftables;
      gatewayNftRules = pkgs.writeText "wg-cluster-gateway.nft" ''
        table ip wg_cluster
        delete table ip wg_cluster
        table ip wg_cluster {
          chain forward {
            type filter hook forward priority -10; policy accept;
            iifname "${iface}" tcp flags syn tcp option maxseg size set rt mtu
            oifname "${iface}" tcp flags syn tcp option maxseg size set rt mtu
            iifname "${iface}" oifname "${iface}" accept
            ${lib.concatMapStringsSep "\n    " (fwd: ''
          oifname "${iface}" ip daddr ${fwd.destinationAddr} udp dport ${toString fwd.destinationPort} accept
              iifname "${iface}" ip saddr ${fwd.destinationAddr} udp sport ${toString fwd.destinationPort} ct state established,related accept'')
        udpForwards}
          }
          chain prerouting {
            type nat hook prerouting priority dstnat; policy accept;
            ${lib.concatMapStringsSep "\n    " (fwd: ''
          iifname != "${iface}" fib daddr type local udp dport ${toString fwd.port} dnat to ${fwd.destinationAddr}:${toString fwd.destinationPort}'')
        udpForwards}
          }
          chain postrouting {
            type nat hook postrouting priority srcnat; policy accept;
            ${lib.concatMapStringsSep "\n    " (fwd: ''
          oifname "${iface}" ip daddr ${fwd.destinationAddr} udp dport ${toString fwd.destinationPort} masquerade'')
        udpForwards}
          }
        }
      '';
    in {
      options.networking.clusterWg.udpForwards = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule {
          options = {
            port = lib.mkOption {
              type = lib.types.port;
            };
            destinationAddr = lib.mkOption {
              type = lib.types.str;
            };
            destinationPort = lib.mkOption {
              type = lib.types.port;
            };
          };
        });
        default = [];
      };

      config = {
        sops.secrets =
          {
            wg_gateway_private_key = {
              inherit sopsFile;
              key = clusterNet.hosts.gateway.secretKey;
              reloadUnits = ["wireguard-${iface}.service"];
            };
          }
          // lib.mapAttrs' (name: peerCfg:
            lib.nameValuePair "wg_psk_${name}" {
              inherit sopsFile;
              key = peerCfg.pskKey;
              reloadUnits = ["wireguard-${iface}-peer-${name}.service"];
            })
          clients;

        boot.kernel.sysctl = {
          "net.ipv4.ip_forward" = 1;
          "net.ipv4.ip_nonlocal_bind" = 1;
        };

        networking.firewall.allowedUDPPorts = [clusterNet.port];

        networking.wireguard.interfaces.${iface} = {
          ips = ["${clusterNet.hosts.gateway.ip}/${toString clusterNet.prefixLength}"];
          listenPort = clusterNet.port;
          privateKeyFile = config.sops.secrets.wg_gateway_private_key.path;
          peers =
            lib.mapAttrsToList (name: peerCfg: {
              inherit name;
              inherit (peerCfg) publicKey;
              presharedKeyFile = config.sops.secrets."wg_psk_${name}".path;
              allowedIPs = ["${peerCfg.ip}/32"];
            })
            clients;
        };

        services.haproxy.config = lib.mkIf config.services.haproxy.enable (lib.mkBefore ''
          defaults
            mode tcp
            option clitcpka
            option srvtcpka
            timeout connect 5s
            timeout client 1h
            timeout server 1h
        '');

        systemd.services =
          {
            "wireguard-${iface}" = {
              after = ["sops-install-secrets.service"];
              wants = ["sops-install-secrets.service"];
              reloadIfChanged = true;
              reload = ''
                ip link show dev "${iface}" >/dev/null 2>&1 || ip link add dev "${iface}" type wireguard
                wg set "${iface}" private-key "${config.sops.secrets.wg_gateway_private_key.path}" listen-port "${toString clusterNet.port}"
                ip address replace "${clusterNet.hosts.gateway.ip}/${toString clusterNet.prefixLength}" dev "${iface}"
                ip link set up dev "${iface}"
              '';
            };

            wg-cluster-nft = {
              description = "Configure WireGuard cluster forwarding and NAT rules";
              wantedBy = ["multi-user.target"];
              after = ["network-pre.target" "wireguard-${iface}.service"];
              wants = ["wireguard-${iface}.service"];
              reloadIfChanged = true;
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                ExecStart = "${nftBin} -f ${gatewayNftRules}";
                ExecReload = "${nftBin} -f ${gatewayNftRules}";
                ExecStop = "-${nftBin} delete table ip wg_cluster";
              };
            };

            haproxy = lib.mkIf config.services.haproxy.enable {
              reloadTriggers = [config.environment.etc."haproxy.cfg".source];
            };
          }
          // lib.mapAttrs' (name: peerCfg:
            lib.nameValuePair "wireguard-${iface}-peer-${name}" {
              after = ["sops-install-secrets.service"];
              wants = ["sops-install-secrets.service"];
              reloadIfChanged = true;
              reload = ''
                wg set "${iface}" peer "${peerCfg.publicKey}" preshared-key "${config.sops.secrets."wg_psk_${name}".path}" allowed-ips "${peerCfg.ip}/32"
                ip route replace "${peerCfg.ip}/32" dev "${iface}" table main
              '';
            })
          clients;
      };
    };
    nixosModules.wireguard-client = {
      config,
      lib,
      pkgs,
      ...
    }: let
      hostName = config.networking.hostName;
      sopsFile = hostSopsFile hostName;
      hostCfg = clusterNet.hosts.${hostName};
      gatewayCfg = clusterNet.hosts.gateway;
      mullvadEnabled = config.services.mullvad-vpn.enable;
      nftBin = lib.getExe pkgs.nftables;
      mullvadBypassRules = pkgs.writeText "wg-cluster-mullvad.nft" ''
        table inet wg_cluster_mullvad
        delete table inet wg_cluster_mullvad
        table inet wg_cluster_mullvad {
          chain prerouting {
            type filter hook prerouting priority -175; policy accept;
            ip saddr ${clusterNet.gatewayHost} udp sport ${toString clusterNet.port} ct mark set ${clusterNet.mullvadCtMark} meta mark set ${clusterNet.mullvadFwMark}
            iifname "${iface}" ct mark set ${clusterNet.mullvadCtMark} meta mark set ${clusterNet.mullvadFwMark}
          }
          chain output {
            type route hook output priority -175; policy accept;
            ip daddr ${clusterNet.gatewayHost} udp dport ${toString clusterNet.port} ct mark set ${clusterNet.mullvadCtMark} meta mark set ${clusterNet.mullvadFwMark}
            oifname "${iface}" ct mark set ${clusterNet.mullvadCtMark} meta mark set ${clusterNet.mullvadFwMark}
          }
        }
      '';
      watchdog = pkgs.writeShellApplication {
        name = "wg-cluster-watchdog";
        runtimeInputs = [pkgs.iputils pkgs.wireguard-tools pkgs.iproute2 pkgs.coreutils];
        text = ''
          while true; do
            if ! ping -I "${iface}" -c 1 -W 5 "${gatewayCfg.ip}" >/dev/null 2>&1; then
              sleep 5
              if ! ping -I "${iface}" -c 1 -W 5 "${gatewayCfg.ip}" >/dev/null 2>&1; then
                wg set "${iface}" peer "${gatewayCfg.publicKey}" endpoint "${clusterNet.gatewayEndpoint}" persistent-keepalive 25 || true
                ip route replace "${clusterNet.subnet}" dev "${iface}" table main || true
                ping -I "${iface}" -c 1 -W 5 "${gatewayCfg.ip}" >/dev/null 2>&1 || true
              fi
            fi
            sleep 25
          done
        '';
      };
    in {
      assertions = [
        {
          assertion = clients ? ${hostName};
          message = "networking.hostName (${hostName}) must match a client entry in clusterNet.hosts";
        }
      ];

      sops.secrets = {
        wg_client_private_key = {
          inherit sopsFile;
          key = hostCfg.secretKey;
          reloadUnits = ["wireguard-${iface}.service"];
        };
        wg_client_psk = {
          inherit sopsFile;
          key = hostCfg.pskKey;
          reloadUnits = ["wireguard-${iface}-peer-gateway.service"];
        };
      };

      boot.kernel.sysctl."net.ipv4.ip_nonlocal_bind" = 1;

      networking.firewall.checkReversePath = lib.mkIf mullvadEnabled (lib.mkDefault "loose");

      networking.wireguard.interfaces.${iface} = {
        ips = ["${hostCfg.ip}/${toString clusterNet.prefixLength}"];
        privateKeyFile = config.sops.secrets.wg_client_private_key.path;
        fwMark = lib.mkIf mullvadEnabled clusterNet.mullvadFwMark;
        peers = [
          {
            name = "gateway";
            inherit (gatewayCfg) publicKey;
            presharedKeyFile = config.sops.secrets.wg_client_psk.path;
            endpoint = clusterNet.gatewayEndpoint;
            allowedIPs = [clusterNet.subnet];
            persistentKeepalive = 25;
          }
        ];
      };

      systemd.services = {
        wg-cluster-mullvad-bypass = lib.mkIf mullvadEnabled {
          description = "Exclude WireGuard cluster traffic from Mullvad VPN";
          wantedBy = ["multi-user.target" "wireguard-${iface}.service"];
          before = ["wireguard-${iface}.service"];
          after = ["network-pre.target"];
          reloadIfChanged = true;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${nftBin} -f ${mullvadBypassRules}";
            ExecReload = "${nftBin} -f ${mullvadBypassRules}";
            ExecStop = "-${nftBin} delete table inet wg_cluster_mullvad";
          };
        };

        "wireguard-${iface}" = {
          after = ["sops-install-secrets.service"] ++ lib.optional mullvadEnabled "wg-cluster-mullvad-bypass.service";
          wants = ["sops-install-secrets.service"] ++ lib.optional mullvadEnabled "wg-cluster-mullvad-bypass.service";
          reloadIfChanged = true;
          reload = ''
            ip link show dev "${iface}" >/dev/null 2>&1 || ip link add dev "${iface}" type wireguard
            wg set "${iface}" private-key "${config.sops.secrets.wg_client_private_key.path}" ${lib.optionalString mullvadEnabled ''fwmark "${clusterNet.mullvadFwMark}"''}
            ip address replace "${hostCfg.ip}/${toString clusterNet.prefixLength}" dev "${iface}"
            ip link set up dev "${iface}"
          '';
        };

        "wireguard-${iface}-peer-gateway" = {
          after = ["sops-install-secrets.service"];
          wants = ["sops-install-secrets.service"];
          reloadIfChanged = true;
          reload = ''
            wg set "${iface}" peer "${gatewayCfg.publicKey}" preshared-key "${config.sops.secrets.wg_client_psk.path}" endpoint "${clusterNet.gatewayEndpoint}" persistent-keepalive 25 allowed-ips "${clusterNet.subnet}"
            ip route replace "${clusterNet.subnet}" dev "${iface}" table main
          '';
        };

        wg-cluster-watchdog = {
          description = "Maintain WireGuard cluster connectivity across outages";
          wantedBy = ["multi-user.target"];
          after = ["wireguard-${iface}-peer-gateway.service"];
          wants = ["wireguard-${iface}-peer-gateway.service"];
          unitConfig.StartLimitIntervalSec = 0;
          serviceConfig = {
            Type = "simple";
            ExecStart = lib.getExe watchdog;
            Restart = "always";
            RestartSec = 5;
            DynamicUser = true;
            AmbientCapabilities = ["CAP_NET_ADMIN" "CAP_NET_RAW"];
            CapabilityBoundingSet = ["CAP_NET_ADMIN" "CAP_NET_RAW"];
            LockPersonality = true;
            MemoryDenyWriteExecute = true;
            NoNewPrivileges = true;
            PrivateDevices = true;
            PrivateTmp = true;
            ProtectClock = true;
            ProtectControlGroups = true;
            ProtectHome = true;
            ProtectHostname = true;
            ProtectKernelLogs = true;
            ProtectKernelModules = true;
            ProtectKernelTunables = true;
            ProtectProc = "invisible";
            ProtectSystem = "strict";
            RestrictAddressFamilies = ["AF_UNIX" "AF_INET" "AF_INET6" "AF_NETLINK"];
            RestrictNamespaces = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            SystemCallArchitectures = "native";
          };
        };
      };
    };
  };
}
