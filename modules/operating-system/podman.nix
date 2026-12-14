# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{
  flake.nixosModules.podman = {pkgs, ...}: {
    virtualisation.podman = {
      enable = true;
      dockerCompat = true;
    };

    virtualisation.containers.registries.settings.unqualified-search-registries = ["docker.io"];

    environment.variables.DOCKER_HOST = "unix://$XDG_RUNTIME_DIR/podman/podman.sock";

    environment.systemPackages = with pkgs; [
      docker-compose
      podman-compose
      k3d
      kubectl
      kubernetes-helm
    ];
  };
}
