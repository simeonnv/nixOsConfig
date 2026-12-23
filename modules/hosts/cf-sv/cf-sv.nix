# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{
  inputs,
  self,
  ownerProfile,
  ...
}: {
  flake.nixosConfigurations.cf-sv = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = with self.nixosModules;
      [
        nix-cache
        pkgs-stable
        pkgs-multiverse
        cf-sv
        sway
        greeter
        git
        fastfetch
        stylix
        thunar
        zsh
        file-roller
        qimgv
        podman
        node
        nh
        hacking
        qbittorrent
        manix
        addlicense
        libreoffice
        viber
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
        fonts
        devenv
        jujutsu
        ai-slop
        tlp
        mullvad
        cachyos-kernel
      ]
      ++ [
        inputs.home-manager.nixosModules.home-manager
        inputs.disko.nixosModules.disko
        inputs.stylix.nixosModules.stylix
        ./_disko.nix
      ];
  };

  flake.nixosModules.cf-sv = {pkgs, ...}: {
    nix.settings.experimental-features = ["nix-command" "flakes"];
    hardware = {
      enableAllFirmware = true;
      cpu.intel.updateMicrocode = true;
      graphics = {
        enable = true;
        extraPackages = [
          pkgs.intel-media-driver
          pkgs.vpl-gpu-rt
        ];
      };
    };
    nixpkgs.config.allowUnfree = true;

    environment.sessionVariables.LIBVA_DRIVER_NAME = "iHD";

    services = {
      thermald.enable = true;
      udisks2.enable = true;
      flatpak.enable = true;
      upower.enable = true;
      logind.settings.Login = {
        HandlePowerKey = "ignore";
        HandlePowerKeyLongPress = "ignore";
      };
      udev.extraRules = ''
        ATTRS{idVendor}=="303a", ATTRS{idProduct}=="1001", MODE="0666", GROUP="dialout"
      '';
    };

    system.stateVersion = "25.11";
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
        discord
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
        cluster-ssh
        battery
      ];
    };

    boot = {
      loader = {
        grub = {
          enable = true;
          device = "nodev";
          efiSupport = true;
        };
        efi.canTouchEfiVariables = true;
        efi.efiSysMountPoint = "/boot";
      };
    };

    programs.nix-ld.enable = true;
    networking = {
      hostName = "cf-sv";
      networkmanager.enable = true;
      firewall = {
        allowedTCPPorts = [6567 1420 7060];
        allowedUDPPorts = [6567 1420 7060];
      };
    };
    stylixTheme = "light";

    time.timeZone = "Europe/Sofia";

    environment.systemPackages = [
      pkgs.usbutils
      pkgs.pciutils
    ];

    users.users.${ownerProfile.name} = {
      isNormalUser = true;
      description = ownerProfile.name;
      extraGroups = ["networkmanager" "wheel" "dialout" "adbusers" "cdrom"];
    };
  };
}
