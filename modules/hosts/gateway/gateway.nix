# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{
  inputs,
  self,
  ownerProfile,
  deployLib,
  ...
}: {
  flake = {
    nixosConfigurations.gateway = inputs.nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = with self.nixosModules;
        [
          pkgs-stable
          pkgs-multiverse
          gateway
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
          caddy
          anubis
          manifesto
          wireguard-gateway
          syphoria-gateway
          forgejo-gateway
          jellyfin-gateway
          arr-gateway
          attic-gateway
          nix-builder-gateway
          vulcanite-gateway
        ]
        ++ [
          inputs.home-manager.nixosModules.home-manager
          inputs.disko.nixosModules.disko
          ./_disko.nix
        ];
    };
    deploy.nodes.gateway = {
      hostname = "51.195.40.164";
      profiles.system = {
        user = "root";
        sshUser = "simeon";
        path = deployLib.x86_64-linux.activate.nixos self.nixosConfigurations.gateway;
      };
    };
    nixosModules.gateway = {modulesPath, ...}: {
      imports = [(modulesPath + "/profiles/qemu-guest.nix")];

      nix.settings.experimental-features = ["nix-command" "flakes"];
      hardware.enableAllFirmware = true;
      networking = {
        firewall.enable = true;
        hostName = "gateway";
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

      boot.loader.grub.enable = true;
      # boot.kernelParams = ["consoleblank=60"];

      services = {
        logind.settings = {
          Login = {
            LidSwitchIgnoreInhibit = "no";
            HandleLidSwitch = "ignore";
            HandleLidSwitchExternalPower = "ignore";
            HandleLidSwitchDocked = "ignore";
          };
        };
        anubis.instances.manifesto = {
          settings.TARGET = "http://127.0.0.1:8080";
          settings.DIFFICULTY = 5;
          policy.settings = {
            store = {
              backend = "bbolt";
              parameters.path = "/var/lib/anubis-manifesto/anubis.bdb";
            };
            thresholds = [
              {
                name = "challenge";
                expression = "weight > 0";
                action = "CHALLENGE";
                challenge = {
                  algorithm = "fast";
                  difficulty = 5;
                };
              }
            ];
          };
        };
        caddy.virtualHosts."manifesto.fravs.org".extraConfig = ''
          reverse_proxy unix//run/anubis/anubis-manifesto/anubis.sock {
            header_up X-Real-Ip {client_ip}
          }
        '';
        caddy.virtualHosts."sync.fravs.org".extraConfig = ''
          reverse_proxy ${self.lib.clusterNet.hosts.prodesk-server.ip}:5000 {
            transport http {
              dial_timeout 5s
            }
          }
        '';
      };
      powerManagement.enable = true;
      systemd = {
        targets = {
          sleep.enable = false;
          suspend.enable = false;
          hibernate.enable = false;
          hybrid-sleep.enable = false;
        };
      };

      time.timeZone = "Europe/Sofia";

      users.users.${ownerProfile.name} = {
        isNormalUser = true;
        description = ownerProfile.name;
        extraGroups = ["networkmanager" "wheel"];
      };
    };
  };
}
