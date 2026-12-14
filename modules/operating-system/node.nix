# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{inputs, ...}: {
  flake.nixosModules.node = {
    pkgs,
    lib,
    ...
  }: let
    caches = [".npm" ".cache/pnpm" ".local/share/pnpm" ".bun" ".cache/yarn"];
    optionalCaches = [".local/state/pnpm" ".yarn" ".cache/node-gyp" ".cache/ms-playwright"];

    protected = [
      ".git"
      ".envrc"
      ".direnv"
      ".devenv"
      "devenv.nix"
      "devenv.yaml"
      "devenv.lock"
      "flake.nix"
      "flake.lock"
      "shell.nix"
      "default.nix"
      ".vscode"
      ".husky"
      ".githooks"
      "lefthook.yml"
      ".lefthook"
      ".pre-commit-config.yaml"
    ];

    fallbacks = {
      node = pkgs.nodejs;
      npm = pkgs.nodejs;
      npx = pkgs.nodejs;
      corepack = pkgs.nodejs;
      inherit (pkgs) pnpm;
      pnpx = pkgs.pnpm;
      pn = pkgs.pnpm;
      pnx = pkgs.pnpm;
      inherit (pkgs) yarn;
      yarnpkg = pkgs.yarn;
      inherit (pkgs) bun;
      bunx = pkgs.bun;
    };

    jail =
      (inputs.nixpak.lib.nixpak {inherit lib pkgs;} {
        config = {sloth, ...}: let
          home = path: sloth.concat' sloth.homeDir "/${path}";
          project = sloth.env "SBX_PROJECT";
        in {
          app.package = pkgs.writeShellScriptBin "sbx-exec" ''exec "$@"'';
          flatpak.appId = "dev.sbx.Jail";
          dbus.enable = false;
          etc.sslCertificates.enable = true;

          bubblewrap = {
            network = true;
            sharePgid = true;

            bind.rw =
              [project]
              ++ map (path: sloth.mkdir (home path)) caches
              ++ map home optionalCaches;

            bind.ro =
              map (path: sloth.concat' project "/${path}") protected
              ++ [
                "/run/current-system"
                "/etc/profiles/per-user"
                "/etc/passwd"
                "/etc/group"
                "/etc/nsswitch.conf"
                "/etc/localtime"
                "/etc/zoneinfo"
                "/usr/bin/env"
                "/bin/sh"
                (home ".nix-profile")
                (home ".gitconfig")
                (home ".config/git")
              ];

            env.SBX_INSIDE = "1";
          };
        };
      }).config.script;

    shim = pkgs.writeShellScript "sbx-shim" ''
      self=$(${pkgs.coreutils}/bin/readlink -f "$0")
      name=''${0##*/}
      real=
      IFS=:
      for dir in $PATH; do
        [ -n "$dir" ] && [ -x "$dir/$name" ] || continue
        [ "$(${pkgs.coreutils}/bin/readlink -f "$dir/$name")" = "$self" ] && continue
        real=$dir/$name
        break
      done
      unset IFS

      if [ -z "$real" ]; then
        case $name in
          ${lib.concatStringsSep "\n    " (lib.mapAttrsToList (name: pkg: "${name}) real=${pkg}/bin/${name} ;;") fallbacks)}
        esac
      fi

      if [ -n "''${SBX_INSIDE:-}" ]; then
        exec "$real" "$@"
      fi

      root=$(${pkgs.git}/bin/git rev-parse --show-toplevel 2>/dev/null) || root=$(${pkgs.coreutils}/bin/pwd -P)
      case $root in
        / | "$HOME") root= ;;
      esac
      case "$HOME/" in
        "$root"/*) root= ;;
      esac
      if [ -z "$root" ]; then
        root=''${XDG_RUNTIME_DIR:-/tmp}/sbx-empty
        ${pkgs.coreutils}/bin/mkdir -p "$root"
      fi

      SBX_PROJECT=$root exec ${jail}/bin/sbx-exec "$real" "$@"
    '';

    shims = pkgs.runCommand "sbx-shims" {} ''
      mkdir -p $out/bin
      ${lib.concatMapStrings (name: "ln -s ${shim} $out/bin/${name}\n") (lib.attrNames fallbacks)}
    '';
  in {
    environment.variables = {
      NPM_CONFIG_IGNORE_SCRIPTS = "true";
      YARN_ENABLE_SCRIPTS = "false";
      YARN_IGNORE_SCRIPTS = "true";
    };

    environment.systemPackages = [shims];

    programs.zsh.interactiveShellInit = ''
      _sbx_path() { path=(${shims}/bin ''${path:#${shims}/bin}) }
      precmd_functions+=(_sbx_path)
      chpwd_functions+=(_sbx_path)
      _sbx_path
    '';

    programs.bash.interactiveShellInit = ''
      _sbx_path() {
        local p=":$PATH:"
        p=''${p//":${shims}/bin:"/":"}
        p=''${p#:}
        p=''${p%:}
        PATH="${shims}/bin''${p:+:$p}"
      }
      PROMPT_COMMAND="_sbx_path''${PROMPT_COMMAND:+;$PROMPT_COMMAND}"
      _sbx_path
    '';
  };
}
