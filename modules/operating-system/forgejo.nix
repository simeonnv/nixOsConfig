# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{self, ...}: let
  domain = "git.fravs.org";
  httpPort = 3000;
  sshPort = 2223;
  runnerId = "8ab5c243d0bf0090";
  runnerUuid = "38616235-6332-3433-6430-626630303930";
in {
  flake.nixosModules.forgejo = {
    config,
    pkgs,
    pkgs-multiverse,
    ...
  }: let
    cfg = config.services.forgejo;
    font = "${pkgs.ultimate-oldschool-pc-font-pack}/share/fonts/truetype/MxPlus_IBM_VGA_8x16.ttf";
    fontTools = pkgs.python3.withPackages (p: [p.fonttools p.brotli]);
    logo = self.lib.fravsLogo pkgs;
    customPublic = pkgs.runCommand "forgejo-custom-public" {nativeBuildInputs = [fontTools];} ''
      mkdir -p $out/assets/css $out/assets/fonts $out/assets/img
      cp ${./../../assets/forgejo/theme-rose-pine.css} $out/assets/css/theme-rose-pine.css
      pyftsubset ${font} --unicodes='*' --glyphs='*' --no-hinting \
        --drop-tables+=EBDT,EBLC,EBSC,bdat,bloc,FFTM,prop \
        --flavor=woff2 --output-file=$out/assets/fonts/MxPlus_IBM_VGA_8x16.woff2

      cp ${logo}/logo.png ${logo}/logo.svg ${logo}/favicon.png ${logo}/favicon.svg $out/assets/img/
      cp ${logo}/favicon.png $out/assets/img/apple-touch-icon.png
    '';
    customTemplates = pkgs.runCommand "forgejo-custom-templates" {} ''
      mkdir -p $out
      cp ${./../../assets/forgejo/home.tmpl} $out/home.tmpl
    '';
    runnerImage = pkgs.dockerTools.streamLayeredImage {
      name = "nix-runner";
      tag = "latest";
      contents = with pkgs; [
        dockerTools.binSh
        dockerTools.usrBinEnv
        dockerTools.caCertificates
        dockerTools.fakeNss
        bash
        coreutils
        curl
        git
        gnutar
        gzip
        jq
        nodejs
        config.nix.package
      ];
      extraCommands = "mkdir -m 1777 tmp";
      config.Env = [
        "NIX_REMOTE=daemon"
        "NIX_CONFIG=experimental-features = nix-command flakes\nmax-jobs = auto"
        "SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
      ];
    };
  in {
    systemd = {
      tmpfiles.rules = [
        "L+ '${cfg.customDir}/public' - - - - ${customPublic}"
        "L+ '${cfg.customDir}/templates' - - - - ${customTemplates}"
      ];
      services = {
        forgejo.restartTriggers = [customPublic customTemplates];
        forgejo-runner-register = {
          wantedBy = ["multi-user.target"];
          after = ["forgejo.service"];
          requires = ["forgejo.service"];
          before = ["forgejo-runner-prodesk.service"];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            User = cfg.user;
            UMask = "0077";
          };
          script = ''
            f=${cfg.stateDir}/runner-token
            s=$(cat "$f" 2>/dev/null || true)
            [ "''${#s}" -eq 40 ] || s="${runnerId}$(head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n')"
            printf '%s' "$s" > "$f"
            ${pkgs.lib.getExe cfg.package} --work-path ${cfg.stateDir} forgejo-cli actions register --name prodesk --secret-file "$f"
          '';
        };
        forgejo-runner-image = {
          wantedBy = ["multi-user.target"];
          before = ["forgejo-runner-prodesk.service"];
          path = [config.virtualisation.podman.package];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = "${runnerImage} | podman load";
        };
        forgejo-runner-prodesk = {
          after = ["forgejo-runner-register.service"];
          requires = ["forgejo-runner-register.service"];
        };
      };
    };

    environment.systemPackages = [
      (pkgs.writeShellScriptBin "forgejo" ''
        exec /run/wrappers/bin/sudo -u ${cfg.user} ${pkgs.lib.getExe cfg.package} --work-path ${cfg.stateDir} "$@"
      '')
    ];

    services.forgejo = {
      enable = true;
      package = (pkgs-multiverse.version "forgejo" "17.0.1").overrideAttrs (old: {
        patches = old.patches ++ [./../../assets/forgejo/mldsa44-ed25519.patch];
        vendorHash = "sha256-Cn3SIGNiUiugqoAoPSLg6DBkRvVHq/uRuF2Ck0Tym2U=";
      });
      database.type = "sqlite3";
      lfs.enable = true;
      settings = {
        server = {
          DOMAIN = domain;
          ROOT_URL = "https://${domain}/";
          HTTP_ADDR = "0.0.0.0";
          HTTP_PORT = httpPort;
          START_SSH_SERVER = true;
          SSH_DOMAIN = domain;
          SSH_PORT = sshPort;
          SSH_LISTEN_HOST = "0.0.0.0";
          SSH_LISTEN_PORT = sshPort;
        };
        service = {
          DISABLE_REGISTRATION = false;
          ALLOW_ONLY_EXTERNAL_REGISTRATION = true;
          DEFAULT_ALLOW_CREATE_ORGANIZATION = false;
        };
        openid = {
          ENABLE_OPENID_SIGNIN = false;
          ENABLE_OPENID_SIGNUP = false;
        };
        oauth2_client.ENABLE_AUTO_REGISTRATION = true;
        session.COOKIE_SECURE = true;
        actions = {
          ENABLED = true;
          DEFAULT_ACTIONS_URL = "github";
          ENDLESS_TASK_TIMEOUT = "12h";
        };
        ui = {
          THEMES = "rose-pine";
          DEFAULT_THEME = "rose-pine";
        };
      };
    };

    services.forgejo-runner.instances.prodesk = {
      enable = true;
      settings = {
        runner = {
          labels = ["ubuntu-latest:host" "nix:docker://localhost/nix-runner:latest"];
          timeout = "12h";
        };
        container = {
          network = "host";
          options = "--volume /nix:/nix:ro";
          valid_volumes = ["/nix"];
        };
        server.connections.default = {
          url = "http://127.0.0.1:${toString httpPort}";
          uuid = runnerUuid;
        };
      };
      secrets.server.connections.default.token_url = "${cfg.stateDir}/runner-token";
      hostPackages = with pkgs; [bash coreutils curl gawk gnused gnugrep findutils gnutar gzip nodejs wget config.nix.package];
    };

    networking.firewall.interfaces.${self.lib.clusterNet.interface}.allowedTCPPorts = [httpPort sshPort];
  };

  flake.nixosModules.forgejo-gateway = {
    services = {
      haproxy = {
        enable = true;
        config = ''
          frontend forgejo-ssh
            bind :${toString sshPort}
            default_backend forgejo-ssh-backend

          backend forgejo-ssh-backend
            server prodesk ${self.lib.clusterNet.hosts.prodesk-server.ip}:${toString sshPort}
        '';
      };
      anubis.instances.forgejo = {
        settings.TARGET = "http://${self.lib.clusterNet.hosts.prodesk-server.ip}:${toString httpPort}";
        settings.DIFFICULTY = 5;
        policy.extraBots = [
          {import = "(data)/clients/git.yaml";}
          {import = "(data)/apps/gitea-rss-feeds.yaml";}
        ];
        policy.settings = {
          store = {
            backend = "bbolt";
            parameters.path = "/var/lib/anubis-forgejo/anubis.bdb";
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
      caddy.virtualHosts.${domain}.extraConfig = ''
        reverse_proxy unix//run/anubis/anubis-forgejo/anubis.sock {
          header_up X-Real-Ip {client_ip}
        }
      '';
    };

    networking.firewall.allowedTCPPorts = [sshPort];
  };
}
