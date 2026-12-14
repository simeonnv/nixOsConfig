# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{inputs, ...}: {
  flake.nixosModules.sops = {pkgs, ...}: {
    imports = [inputs.sops-nix.nixosModules.sops];

    sops = {
      age = {
        sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
        keyFile = "/var/lib/sops-nix/key.txt";
        generateKey = true;
      };
    };

    environment.sessionVariables.SOPS_AGE_KEY_FILE = "$HOME/.ssh/id_age_mlkem768x25519";

    environment.systemPackages = with pkgs; [
      sops
      age
      ssh-to-age
    ];
  };
}
