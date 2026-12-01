# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{lib, ...}: let
  base = {
    CapabilityBoundingSet = "";
    LockPersonality = true;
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
    RemoveIPC = true;
    RestrictAddressFamilies = ["AF_UNIX" "AF_INET" "AF_INET6"];
    RestrictNamespaces = true;
    RestrictRealtime = true;
    RestrictSUIDSGID = true;
    SystemCallArchitectures = "native";
    SystemCallErrorNumber = "EPERM";
    SystemCallFilter = ["@system-service" "~@privileged"];
    UMask = "0077";
  };

  harden = extra: lib.mapAttrs (_: lib.mkDefault) base // extra;

  bindLowPorts = {
    AmbientCapabilities = ["CAP_NET_BIND_SERVICE"];
    CapabilityBoundingSet = ["CAP_NET_BIND_SERVICE"];
  };
in {
  flake.lib.hardenService = harden;

  flake.nixosModules.hardening = {
    config,
    lib,
    ...
  }: {
    systemd.services = lib.mkMerge [
      (lib.mkIf config.services.caddy.enable {
        caddy.serviceConfig = harden (bindLowPorts
          // {
            MemoryDenyWriteExecute = true;
            ProcSubset = "pid";
            ReadWritePaths = [config.services.caddy.logDir];
          });
      })

      (lib.mkIf config.services.haproxy.enable {
        haproxy.serviceConfig = harden (bindLowPorts
          // {
            MemoryDenyWriteExecute = true;
            ProcSubset = "pid";
          });
      })

      (lib.mkIf (config.services.manifesto.enable or false) {
        manifesto.serviceConfig = harden {
          MemoryDenyWriteExecute = true;
          PrivateUsers = true;
          ProcSubset = "pid";
        };
      })

      (lib.mkIf (config.services.vulcanite-server.enable or false) {
        vulcanite-server.serviceConfig = harden {
          MemoryDenyWriteExecute = true;
          PrivateUsers = true;
          ProcSubset = "pid";
        };
      })

      (lib.mkIf config.services.prowlarr.enable {
        prowlarr.serviceConfig = harden {
          PrivateUsers = true;
          ProcSubset = "pid";
        };
      })

      (lib.mkIf config.services.seerr.enable {
        seerr.serviceConfig = harden {
          PrivateUsers = true;
          ProcSubset = "pid";
        };
      })

      (lib.mapAttrs' (name: _:
        lib.nameValuePair "forgejo-runner-${name}" {
          serviceConfig = harden {
            RestrictAddressFamilies = ["AF_UNIX" "AF_INET" "AF_INET6" "AF_NETLINK"];
            UMask = "0022";
          };
        }) (lib.filterAttrs (_: instance: instance.enable) (config.services.forgejo-runner.instances or {})))
    ];
  };
}
