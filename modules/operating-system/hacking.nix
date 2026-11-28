# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{self, ...}: {
  flake.nixosModules.hacking = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      nmap
      whois
      dnslookup
      dig
      ffuf
      hashcat
      hashcat-utils
      sqlmap
      gitleaks
      binaryninja-free
      bettercap
      unixtools.netstat

      aircrack-ng
      iw
      ethtool
      pciutils
      usbutils

      (self.lib.sandbox pkgs {
        package = tor-browser;
        appId = "org.torproject.torbrowser";
        network = true;
        state = [".tor project" ".tor project/firefox"];
        rw = ["Downloads"];
        dbus."org.mozilla.torbrowser.*" = "own";
      })
      tor
    ];
  };
}
