# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.nixosModules.monero = {pkgs, ...}: let
    node = "34pbktvofquewbi5nbnisk77rv44dzkwgd4c5dazvkw3wd3ojvbq.b32.i2p:18089";
    conf = pkgs.writeText "monero-wallet-cli.conf" ''
      proxy=127.0.0.1:4447
      daemon-address=${node}
      no-dns=1
    '';
    walletCli = pkgs.writeShellScriptBin "monero-wallet-cli" ''
      mkdir -p "$HOME/.ssh"
      chmod 700 "$HOME/.ssh"
      cd "$HOME/.ssh"
      exec ${pkgs.monero-cli}/bin/monero-wallet-cli --config-file ${conf} "$@"
    '';
  in {
    services.i2pd = {
      enable = true;
      settings.socksproxy = {
        enabled = true;
        address = "127.0.0.1";
        port = 4447;
      };
    };

    environment.systemPackages = [walletCli];
  };
}
