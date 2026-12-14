# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{
  inputs,
  self,
  ownerProfile,
  deployLib,
  lib,
  config,
  ...
}: let
  prodesks = {
    prodesk-server = {
      hostname = "192.168.111.3";
    };
  };

  sshTargets = removeAttrs self.lib.clusterNet.hosts ["gateway"];

  gatewayHost = config.flake.deploy.nodes.gateway.hostname;

  mkProdesk = name: cfg:
    inputs.nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = with self.nixosModules;
        [
          pkgs-stable
          pkgs-multiverse
          prodesk-server
          git
          fastfetch
          zsh
          podman
          node
          ssh
          kitty
          sops
          rust
          screen
          jujutsu
          sudo-server
          hardening
          deploy-target
          firefox-syncserver
          wireguard-client
          syphoria
          forgejo
          jellyfin
          arr
          attic
          nix-cache
          nix-builder
          vulcanite-server
          ai-slop
        ]
        ++ [
          inputs.home-manager.nixosModules.home-manager
          inputs.disko.nixosModules.disko
          ./_disko.nix
          (_: {
            networking.hostName = name;
            disko.devices.disk.main.device = lib.mkIf (cfg ? disk) cfg.disk;
          })
        ]
        ++ (cfg.extraModules or []);
    };

  mkNode = name: _cfg: {
    hostname = name;
    profiles.system = {
      user = "root";
      sshUser = "simeon";
      path = deployLib.x86_64-linux.activate.nixos self.nixosConfigurations.${name};
    };
  };
in {
  flake = {
    nixosConfigurations = lib.mapAttrs mkProdesk prodesks;
    deploy.nodes = lib.mapAttrs mkNode prodesks;
    homeModules.cluster-ssh = {
      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;
        settings =
          {
            gateway = {
              HostName = gatewayHost;
              User = ownerProfile.name;
              ServerAliveInterval = 30;
              ServerAliveCountMax = 3;
            };
          }
          // lib.mapAttrs (name: hostCfg: {
            HostName = hostCfg.ip;
            Port = 22;
            User = ownerProfile.name;
            ProxyJump = "gateway";
            HostKeyAlias = name;
            ServerAliveInterval = 30;
            ServerAliveCountMax = 3;
          })
          sshTargets
          // {
            media-admin = {
              HostName = self.lib.clusterNet.hosts.prodesk-server.ip;
              Port = 22;
              User = ownerProfile.name;
              ProxyJump = "gateway";
              HostKeyAlias = "prodesk-server";
              SessionType = "none";
              ServerAliveInterval = 30;
              ServerAliveCountMax = 3;
              LocalForward = map (port: "${toString port} localhost:${toString port}") [8081 8989 7878 9696 6767];
            };
          };
      };
    };
    nixosModules.prodesk-server = {
      nix.settings.experimental-features = ["nix-command" "flakes"];
      hardware.enableAllFirmware = true;
      hardware.cpu.amd.updateMicrocode = true;
      networking = {
        firewall.enable = true;
        hostName = lib.mkDefault "prodesk-server";
        networkmanager.enable = true;
      };

      system.stateVersion = "25.11";
      home-manager.backupFileExtension = "backup";
      home-manager.users.${ownerProfile.name} = {
        home = {
          username = ownerProfile.name;
          homeDirectory = "/home/${ownerProfile.name}";
          stateVersion = "25.11";
        };
        imports = with self.homeModules; [
          helix
          fastfetch
          git
          yazi
          btop
          zsh
          eza
          zellij
          direnv
        ];
      };

      nixpkgs.config.allowUnfree = true;

      boot = {
        loader.systemd-boot.enable = true;
        loader.efi.canTouchEfiVariables = true;
        kernelParams = ["consoleblank=60"];
      };

      services.logind.settings = {
        Login = {
          LidSwitchIgnoreInhibit = "no";
          HandleLidSwitch = "ignore";
          HandleLidSwitchExternalPower = "ignore";
          HandleLidSwitchDocked = "ignore";
        };
      };
      powerManagement.enable = true;
      systemd = {
        targets = {
          sleep.enable = false;
          suspend.enable = false;
          hibernate.enable = false;
          hybrid-sleep.enable = false;
        };
        services.bios-power-on-after-loss = {
          wantedBy = ["multi-user.target"];
          serviceConfig.Type = "oneshot";
          script = ''
            base="/sys/class/firmware-attributes/hp-bioscfg"
            attr="$base/attributes/After Power Loss/current_value"
            if [ -e "$attr" ] && [ "$(cat "$attr")" != "Power On" ]; then
              echo "placeholder" > "$base/authentication/Setup Password/current_password"
              echo "Power On" > "$attr"
            fi
          '';
        };
        services.tor = {
          wants = ["systemd-resolved.service"];
          after = ["systemd-resolved.service"];
        };
      };

      time.timeZone = "Europe/Sofia";

      services.tor = {
        enable = true;
      };

      users.users.${ownerProfile.name} = {
        isNormalUser = true;
        description = ownerProfile.name;
        extraGroups = ["networkmanager" "wheel"];
      };
    };
  };
}
