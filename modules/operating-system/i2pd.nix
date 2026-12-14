# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.nixosModules.i2pd = _: {
    services.i2pd = {
      enable = true;
      settings = {
        bandwidth = 64;
        port = 31835;
        upnp.enabled = false;
      };
    };

    networking.firewall = {
      allowedTCPPorts = [31835];
      allowedUDPPorts = [31835];
    };
  };
}
