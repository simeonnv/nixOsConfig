{
  self,
  lib,
  ...
}: let
  clusterNet = self.lib.clusterNet;
  sshUser = "nix-ssh";
  jumpUser = "nix-jump";
  jumpAlias = "nix-builder-jump";
  clientKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOuisglTyRMa+EWH5pt+ZCQnXsYMcKd0Bnu4GgQ7es3k nix-builder-client";
  gatewayHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILbNp6vBDs/7HA1mbdvtCUwcwEegSxoLgeZ+cXOllZoy";
  features = ["big-parallel" "kvm" "nixos-test" "benchmark"];
  builders = {
    desktop = {
      hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJwkzcwAvIPVjO0RrIhO6r3QhqkDC1zUPkMF3EYhD94E";
      maxJobs = 4;
      speedFactor = 4;
    };
    prodesk-server = {
      hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDcNZBG3QMEkKHa1ozC4Ki+bJ7Wt47zLK5sSPGjxJhGo";
      maxJobs = 2;
      speedFactor = 2;
    };
  };
  aliasFor = name: "nix-builder-${name}";
  gib = n: n * 1024 * 1024 * 1024;
in {
  flake = {
    nixosModules = {
      nix-builder = {
        nix.sshServe = {
          enable = true;
          write = true;
          trusted = true;
          protocol = "ssh-ng";
          keys = [clientKey];
        };

        nix.settings = {
          min-free = gib 10;
          max-free = gib 30;
        };
      };
      nix-builder-gateway = let
        permitOpen = lib.concatMapStringsSep "," (name: ''permitopen="${clusterNet.hosts.${name}.ip}:22"'') (lib.attrNames builders);
      in {
        users.groups.${jumpUser} = {};
        users.users.${jumpUser} = {
          isSystemUser = true;
          group = jumpUser;
          openssh.authorizedKeys.keys = ["restrict,port-forwarding,${permitOpen} ${clientKey}"];
        };
      };
      nix-builder-client = {
        config,
        pkgs,
        ...
      }: let
        liveMachines = "/run/nix-builders/machines";
        keyPath = config.sops.secrets.nix-builder-key.path;
        hostBlock = alias: options: "Host ${alias}\n" + lib.concatMapStrings (line: "  ${line}\n") options;
        sshOptions = [
          "IdentityFile ${keyPath}"
          "IdentitiesOnly yes"
          "ConnectTimeout 5"
          "ServerAliveInterval 30"
          "ServerAliveCountMax 3"
        ];
      in {
        sops.secrets.nix-builder-key = {
          sopsFile = self + /secrets/nix-builder.yaml;
          key = "ssh_key";
        };

        programs.ssh.knownHosts =
          {
            ${jumpAlias}.publicKey = gatewayHostKey;
          }
          // lib.mapAttrs' (name: cfg: lib.nameValuePair (aliasFor name) {publicKey = cfg.hostKey;}) builders;

        programs.ssh.extraConfig =
          hostBlock jumpAlias ([
              "HostName ${clusterNet.gatewayHost}"
              "User ${jumpUser}"
              "HostKeyAlias ${jumpAlias}"
            ]
            ++ sshOptions)
          + lib.concatStrings (lib.mapAttrsToList (name: _:
            hostBlock (aliasFor name) ([
                "HostName ${clusterNet.hosts.${name}.ip}"
                "User ${sshUser}"
                "HostKeyAlias ${aliasFor name}"
                "ProxyJump ${jumpAlias}"
              ]
              ++ sshOptions))
          builders);

        nix = {
          distributedBuilds = true;
          settings = {
            builders = "@${liveMachines}";
            builders-use-substitutes = true;
          };
          buildMachines =
            lib.mapAttrsToList (name: cfg: {
              hostName = aliasFor name;
              protocol = "ssh-ng";
              inherit sshUser;
              sshKey = keyPath;
              systems = ["x86_64-linux"];
              inherit (cfg) maxJobs speedFactor;
              supportedFeatures = features;
            })
            builders;
        };

        systemd.services.nix-builder-probe = {
          description = "Probe remote Nix builders";
          wants = ["network-online.target"];
          after = ["network-online.target"];
          path = [config.nix.package config.programs.ssh.package pkgs.coreutils];
          serviceConfig = {
            Type = "oneshot";
            RuntimeDirectory = "nix-builders";
            RuntimeDirectoryPreserve = true;
            TimeoutStartSec = 30;
          };
          script = ''
            work=$(mktemp -d)
            trap 'rm -rf "$work"' EXIT

            probe() {
              for _ in 1 2; do
                if timeout -k 1 8 nix --extra-experimental-features nix-command store info --store "$1" </dev/null >/dev/null 2>&1; then
                  printf '%s\n' "$2" > "$work/$3"
                  return 0
                fi
              done
            }

            index=0
            while IFS= read -r line; do
              [ -n "$line" ] || continue
              index=$((index + 1))
              probe "''${line%% *}" "$line" "$index" &
            done < /etc/nix/machines
            wait

            : > "$work/live"
            for i in $(seq 1 "$index"); do
              if [ -e "$work/$i" ]; then
                cat "$work/$i" >> "$work/live"
              fi
            done

            install -m 0644 "$work/live" ${liveMachines}.new
            mv -f ${liveMachines}.new ${liveMachines}
          '';
        };

        systemd.timers.nix-builder-probe = {
          wantedBy = ["timers.target"];
          timerConfig = {
            OnBootSec = "10s";
            OnUnitActiveSec = "60s";
            AccuracySec = "5s";
          };
        };
      };
    };
  };
}
