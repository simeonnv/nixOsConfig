# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{
  inputs,
  self,
  ownerProfile,
  ...
}: {
  flake.nixosConfigurations.asus = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = with self.nixosModules;
      [
        nix-cache
        pkgs-stable
        pkgs-multiverse
        asus
        sway
        greeter
        git
        fastfetch
        stylix
        thunar
        zsh
        file-roller
        steam
        qimgv
        podman
        node
        nvidia
        nh
        hacking
        qbittorrent
        manix
        addlicense
        libreoffice
        viber
        inkscape
        kitty
        dbeaver
        bluetooth
        sops
        telegram
        vlc
        rust
        signal
        i2pd
        vscode
        minecraft
        fonts
        printer3d
        winboat
        blender
        devenv
        jujutsu
        ai-slop
        cachyos-kernel
      ]
      ++ [
        inputs.home-manager.nixosModules.home-manager
        inputs.disko.nixosModules.disko
        inputs.stylix.nixosModules.stylix
        ./_disko.nix
      ];
  };

  flake.nixosModules.asus = {pkgs, ...}: {
    nix.settings.experimental-features = ["nix-command" "flakes"];
    hardware.enableAllFirmware = true;
    nixpkgs.config.allowUnfree = true;

    services = {
      udisks2.enable = true;
      flatpak.enable = true;
      zerotierone = {
        enable = true;
        joinNetworks = [
          "88503383903b9acf"
        ];
      };
      udev.extraRules = ''
        ATTRS{idVendor}=="303a", ATTRS{idProduct}=="1001", MODE="0666", GROUP="dialout"
      '';
    };

    system.stateVersion = "25.11";
    # imports = [./_hardware-configuration.nix];
    home-manager.backupFileExtension = "backup";
    home-manager.users.${ownerProfile.name} = {...}: {
      home = {
        username = ownerProfile.name;
        homeDirectory = "/home/${ownerProfile.name}";
        stateVersion = "25.11";
      };
      services.udiskie.enable = true;
      imports = with self.homeModules; [
        sway
        helix
        browser
        fastfetch
        git
        yazi
        btop
        kitty
        zsh
        eza
        zellij
        direnv
        discord
        cluster-ssh
      ];
    };

    boot = {
      loader = {
        grub = {
          enable = true;
          device = "nodev";
          efiSupport = true;
        };
        # boot.loader.systemd-boot.enable = false;
        efi.canTouchEfiVariables = true;
        efi.efiSysMountPoint = "/boot";
      };
    };

    programs.nix-ld.enable = true;
    networking = {
      hostName = "asus";
      networkmanager.enable = true;
      firewall = {
        allowedTCPPorts = [6567 1420 7060];
        allowedUDPPorts = [6567 1420 7060];
      };
    };
    # networking.wireless.enable = true;
    # networking.networkmanager.enable = false;
    # networking.connman.enable = true;
    # environment.systemPackages = [
    #   pkgs.cmst
    # ];

    time.timeZone = "Europe/Sofia";

    environment.systemPackages = [
      pkgs.usbutils
      pkgs.claude-code
    ];

    users.users.${ownerProfile.name} = {
      isNormalUser = true;
      description = ownerProfile.name;
      extraGroups = ["networkmanager" "wheel" "dialout" "adbusers"];
    };
  };
}
