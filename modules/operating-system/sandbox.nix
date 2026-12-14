{
  inputs,
  lib,
  flake-parts-lib,
  ...
}: {
  options.flake = flake-parts-lib.mkSubmoduleOptions {
    lib = lib.mkOption {
      type = lib.types.lazyAttrsOf lib.types.raw;
      default = {};
    };
  };

  config.flake.lib.sandbox = pkgs: {
    package,
    appId,
    binPath ? null,
    network ? false,
    hostNetwork ? false,
    localhost ? false,
    x11 ? false,
    tray ? false,
    state ? [],
    rw ? [],
    ro ? [],
    dbus ? {},
  }: let
    inherit (pkgs) lib;
    mkNixPak = inputs.nixpak.lib.nixpak {inherit lib pkgs;};
    sandboxed = mkNixPak {
      config = {sloth, ...}: let
        resolve = path:
          if lib.hasPrefix "/" path
          then path
          else sloth.concat' sloth.homeDir "/${path}";
        runtime = path: sloth.concat' sloth.runtimeDir "/${path}";
      in {
        app =
          {inherit package;}
          // lib.optionalAttrs (binPath != null) {inherit binPath;};

        flatpak.appId = appId;
        etc.sslCertificates.enable = network;
        pasta.enable = network && !hostNetwork;
        pasta.args = lib.mkIf localhost (lib.mkForce [
          "--config-net"
          "--no-dhcp"
          "--no-dhcpv6"
          "--no-ra"
          "--no-map-gw"
          "--tcp-ns"
          "auto,1-65535"
          "--udp-ns"
          "none"
          "--tcp-ports"
          "none"
          "--udp-ports"
          "none"
          "--ns-ifname"
          "eth0"
          "--address"
          "192.168.1.100"
          "--netmask"
          "255.255.255.0"
          "--gateway"
          "192.168.1.1"
          "--mac-addr"
          "52:54:00:12:34:56"
          "--dns-forward"
          "192.168.1.1"
          "--search"
          "none"
        ]);

        gpu = {
          enable = true;
          provider = "nixos";
        };

        dbus.policies =
          {
            "${appId}" = "own";
            "${appId}.*" = "own";
            "org.freedesktop.DBus" = "talk";
            "org.freedesktop.portal.*" = "talk";
            "org.freedesktop.Notifications" = "talk";
            "ca.desrt.dconf" = "talk";
          }
          // lib.optionalAttrs tray {"org.kde.StatusNotifierWatcher" = "talk";}
          // dbus;

        bubblewrap = {
          inherit network;

          sockets = {
            wayland = true;
            pulse = true;
            inherit x11;
          };

          bind = {
            rw =
              map (path: sloth.mkdir (resolve path)) state
              ++ map resolve rw
              ++ [
                [(sloth.mkdir sloth.appCacheDir) sloth.xdgCacheHome]
                (runtime "dconf")
                [(runtime "doc/by-app/${appId}") (runtime "doc")]
              ];
            ro = map resolve (ro
              ++ [
                "/run/current-system"
                "/etc/profiles/per-user"
                "/etc/fonts"
                "/etc/xdg"
                "/etc/alsa"
                "/etc/static/alsa"
                "/etc/egl"
                "/etc/static/egl"
                "/etc/localtime"
                "/etc/zoneinfo"
                "/etc/machine-id"
                "/etc/passwd"
                "/etc/group"
                "/etc/nsswitch.conf"
                "/sys/block"
                "/sys/bus"
                "/sys/class"
                "/sys/dev"
                "/sys/devices"
                ".nix-profile"
                ".icons"
                ".themes"
                ".gtkrc-2.0"
                ".local/share/icons"
                ".local/share/fonts"
                ".config/fontconfig"
                ".config/gtk-2.0"
                ".config/gtk-3.0"
                ".config/gtk-4.0"
                ".config/dconf"
                ".config/qt5ct"
                ".config/qt6ct"
                ".config/Kvantum"
                ".config/kdeglobals"
              ]);
            dev = [
              "/dev/nvidiactl"
              "/dev/nvidia0"
              "/dev/nvidia-modeset"
              "/dev/nvidia-uvm"
              "/dev/nvidia-uvm-tools"
            ];
          };
        };
      };
    };
  in
    sandboxed.config.env;
}
