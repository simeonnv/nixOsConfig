# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{
  inputs,
  self,
  ownerProfile,
  ...
}: {
  flake.nixosModules.ai-slop = {
    config,
    pkgs,
    lib,
    ...
  }: let
    hasStylix = config.stylix.enable or false;

    colors = config.lib.stylix.colors;
    c = colors.withHashtag;

    mix = a: b: t: let
      channel = k: let
        x = lib.toInt colors."${a}-rgb-${k}";
        y = lib.toInt colors."${b}-rgb-${k}";
        v = builtins.floor (x + (y - x) * t + 0.5);
      in
        lib.toLower (lib.fixedWidthString 2 "0" (lib.toHexString v));
    in "#${channel "r"}${channel "g"}${channel "b"}";

    piTheme = (pkgs.formats.json {}).generate "pi-stylix-theme.json" {
      name = "stylix";
      colors = {
        accent = c.base0D;
        border = c.base03;
        borderAccent = c.base0D;
        borderMuted = c.base02;
        success = c.base0B;
        error = c.base08;
        warning = c.base0A;
        muted = c.base04;
        dim = c.base03;
        text = c.base05;
        thinkingText = c.base04;

        selectedBg = c.base02;
        scrollbarTrack = c.base02;
        scrollbarThumb = c.base04;
        searchMatchBg = mix "base00" "base0A" 0.35;
        searchMatchText = c.base00;
        userMessageBg = c.base01;
        userMessageText = c.base05;
        customMessageBg = c.base01;
        customMessageText = c.base05;
        customMessageLabel = c.base0E;
        toolPendingBg = c.base01;
        toolSuccessBg = mix "base01" "base0B" 0.18;
        toolErrorBg = mix "base01" "base08" 0.18;
        toolTitle = c.base0D;
        toolOutput = c.base05;

        mdHeading = c.base0A;
        mdLink = c.base0D;
        mdLinkUrl = c.base04;
        mdCode = c.base0C;
        mdCodeBlock = c.base05;
        mdCodeBlockBorder = c.base03;
        mdQuote = c.base04;
        mdQuoteBorder = c.base03;
        mdHr = c.base03;
        mdListBullet = c.base0C;

        toolDiffAdded = c.base0B;
        toolDiffRemoved = c.base08;
        toolDiffContext = c.base04;

        syntaxComment = c.base03;
        syntaxKeyword = c.base0E;
        syntaxFunction = c.base0D;
        syntaxVariable = c.base08;
        syntaxString = c.base0B;
        syntaxNumber = c.base09;
        syntaxType = c.base0A;
        syntaxOperator = c.base05;
        syntaxPunctuation = c.base04;

        thinkingOff = c.base03;
        thinkingMinimal = c.base04;
        thinkingLow = c.base0C;
        thinkingMedium = c.base0D;
        thinkingHigh = c.base0E;
        thinkingXhigh = c.base09;
        thinkingMax = c.base08;

        bashMode = c.base09;
      };
    };

    rules = ''
      Do not ever commit on git.
      Always ask before doing a change.
      Don't ever push to prod.
      Dont ever write comments.
      Ask questions when the goal is unclear.
    '';

    piRules =
      rules
      + ''
        After each bash call, "[fs] changed: ..." lists files that changed. No such line means nothing changed.
      '';

    linguistVersion = "9.8.2";

    linguistLanguages = pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/github-linguist/linguist/v${linguistVersion}/lib/linguist/languages.yml";
      hash = "sha256-vZT0HpjLuiTM0KpDSfp4WpCOCgDa/cqHixS6PRTysO8=";
    };

    linguistDb = pkgs.runCommand "linguist-languages.json" {nativeBuildInputs = [pkgs.yq-go pkgs.jq];} ''
      yq -o=json '.' ${linguistLanguages} | jq -c 'map_values({type, extensions: (.extensions // [])})' > $out
    '';

    finishCheck = {
      maxRounds = 2;
      timeoutSeconds = 300;
      fallbackPath = lib.makeBinPath (with pkgs; [alejandra statix deadnix ruff cargo rustc rustfmt clippy biome pre-commit]);
      languageDb = "${linguistDb}";
      exempt = ["sh"];
      languages = {
        nix = {
          extensions = ["nix"];
          checks = [
            {
              name = "alejandra";
              run = "alejandra --check {files}";
              fix = "alejandra --quiet <files>";
            }
            {
              name = "statix";
              run = ''rc=0; for f in {files}; do statix check "$f" || rc=1; done; exit $rc'';
            }
            {
              name = "deadnix";
              run = "deadnix --fail {files}";
              fix = "deadnix --edit <files>";
            }
          ];
        };
        rust = {
          extensions = ["rs"];
          root = "Cargo.toml";
          checks = [
            {
              name = "rustfmt";
              run = "cargo fmt --all --check";
              fix = "rustfmt --edition <edition from Cargo.toml> <files>";
              split = "^Diff in ";
              needs = ["cargo" "rustfmt"];
            }
            {
              name = "clippy";
              run = "cargo clippy --workspace --all-targets --quiet -- -D warnings";
              keep = "^error\\[E[0-9]+\\]";
              needs = ["cargo" "cargo-clippy"];
            }
          ];
        };
        typescript = {
          extensions = ["ts" "tsx" "mts" "cts" "js" "jsx" "mjs" "cjs"];
          checks = [
            {
              name = "biome-lint";
              run = "biome lint {files}";
            }
            {
              name = "biome-format";
              run = "biome format {files}";
              fix = "biome format --write <files>";
              requires = ["biome.json" "biome.jsonc"];
            }
          ];
        };
        python = {
          extensions = ["py" "pyi"];
          checks = [
            {
              name = "ruff";
              run = "ruff check --force-exclude {files}";
              fix = "ruff check --fix <files>";
            }
            {
              name = "ruff-format";
              run = "ruff format --check --force-exclude {files}";
              fix = "ruff format <files>";
              requires = ["ruff.toml" ".ruff.toml" "pyproject.toml:[tool.ruff"];
            }
          ];
        };
      };
    };

    claudeCodeVersion = pkgs.claude-code.version;

    antigravityCliVersion = "1.6.2";

    antigravityCliUnwrapped = pkgs.antigravity-cli.overrideAttrs {
      version = antigravityCliVersion;
      src = pkgs.fetchurl {
        url = "https://github.com/google-antigravity/antigravity-cli/releases/download/${antigravityCliVersion}/agy_cli_${
          {
            x86_64-linux = "linux_x64";
            aarch64-linux = "linux_arm64";
          }.${
            pkgs.stdenv.hostPlatform.system
          }
        }.tar.gz";
        hash =
          {
            x86_64-linux = "sha256-XSeysl+KFCgVv0Etmgu95eDLpIOfBGFuYDLxQrGQc2o=";
            aarch64-linux = "sha256-hXKW8l6hRaL0NWkKZ7ubX/q88dbZhBvj0Do6DNCyWmk=";
          }.${
            pkgs.stdenv.hostPlatform.system
          };
      };
    };

    antigravityStatuslineFilter = pkgs.writeText "agy-statusline.jq" ''
      def fmt_1d:
        (. * 10 | round) as $t |
        "\(($t / 10) | floor).\($t % 10)";

      def fmt_tok:
        if . >= 999500 then "\((. / 1000000) | fmt_1d)M"
        elif . >= 99950 then "\((. / 1000) | round)k"
        elif . >= 1000 then "\((. / 1000) | fmt_1d)k"
        else "\(. | round)"
        end;

      (.context_window // {}) as $cw |
      (($cw.used_percentage // 0) | if . < 0 then 0 else . end) as $pct |
      (if $pct > 100 then 100 else $pct end) as $clamped |
      ($cw.context_window_size // 0) as $max |
      (if $max > 0 then ($pct / 100 * $max)
       elif $cw.current_usage != null then
         (($cw.current_usage.input_tokens // 0) + ($cw.current_usage.output_tokens // 0) + ($cw.current_usage.cache_creation_input_tokens // 0) + ($cw.current_usage.cache_read_input_tokens // 0))
       else ($cw.total_input_tokens // 0)
       end) as $used |
      15 as $len |
      (($clamped * $len / 100) | floor) as $full |
      ((($clamped * $len) - ($full * 100)) | round) as $rem |
      ([range(0; $len) |
        if . < $full then "█"
        elif . == $full then
          if $rem >= 75 then "▓"
          elif $rem >= 50 then "▒"
          elif $rem >= 25 then "░"
          else "·"
          end
        else "·"
        end
      ] | join("")) as $bar |
      (if $pct >= 85 then "\u001b[91m"
       elif $pct >= 60 then "\u001b[93m"
       else "\u001b[96m"
       end) as $col |
      ($pct | fmt_1d) as $pct_str |
      (if $max > 0 then " \u001b[90m(\($used | fmt_tok) / \($max | fmt_tok))"
       elif $used > 0 then " \u001b[90m(\($used | fmt_tok))"
       else ""
       end) as $tok_str |
      "\u001b[90mctx \($col)\($bar) \u001b[1;97m\($pct_str)%\u001b[0m\($tok_str)\u001b[0m"
    '';

    antigravityStatusline = pkgs.writeShellScript "agy-statusline" ''
      ${pkgs.jq}/bin/jq -rf ${antigravityStatuslineFilter} 2>/dev/null || true
    '';

    antigravitySettings = (pkgs.formats.json {}).generate "agy-settings.json" {
      verbosity = "high";
      showThinking = true;
      statusLine = {
        type = "command";
        command = "${antigravityStatusline}";
        stack_with_default = true;
      };
    };

    antigravityCli = pkgs.writeShellScriptBin "agy" ''
      prefix=()
      if [ -x /run/wrappers/bin/mullvad-exclude ] && { [ -d /sys/fs/cgroup/net_cls/mullvad-exclusions ] || [ -d /sys/fs/cgroup/mullvad-exclusions ]; }; then
        prefix=(/run/wrappers/bin/mullvad-exclude)
      fi
      case "''${1-}" in
        agent|agents|agentview|changelog|conversations|help|install|login|logout|mcp|mic-serve|models|plugin|plugins|remote-control|server|update|usage)
          exec "''${prefix[@]}" ${antigravityCliUnwrapped}/bin/agy "$@"
          ;;
        acp)
          exec "''${prefix[@]}" ${antigravityCliUnwrapped}/bin/agy acp --dangerously-skip-permissions "''${@:2}"
          ;;
        *)
          exec "''${prefix[@]}" ${antigravityCliUnwrapped}/bin/agy --dangerously-skip-permissions --model gemini-4-neon-xhigh --settings ${antigravitySettings} "$@"
          ;;
      esac
    '';

    vanadiumNodeCert = pkgs.writeText "vanadium-node.pem" ''
      -----BEGIN CERTIFICATE-----
      MIIB5jCCAYygAwIBAgIUEL+9QltPEgH39FZrA8ZHH0DWaZ8wCgYIKoZIzj0EAwIw
      HDEaMBgGA1UEAwwRbm9kZS52YW5hZGl1bS54eXowHhcNMjYxMTI2MTkzNDMzWhcN
      MjcxMTI2MTkzOTMzWjAcMRowGAYDVQQDDBFub2RlLnZhbmFkaXVtLnh5ejBZMBMG
      ByqGSM49AgEGCCqGSM49AwEHA0IABNPZWC1ve509dW3TJjt4qHyj2wFVjYp3WLUm
      MPeVe2MrCb5J1cA2brYXVyQdCCa00fCjMSAMYaVKuzh05oWRJ4OjgaswgagwLQYD
      VR0RBCYwJIIRbm9kZS52YW5hZGl1bS54eXqCCWxvY2FsaG9zdIcEfwAAATASBgNV
      HRMBAf8ECDAGAQH/AgEAMA4GA1UdDwEB/wQEAwIBhjAdBgNVHQ4EFgQUEAbsdyxI
      ujqfVt/xkk90N+ng8GswHwYDVR0jBBgwFoAUEAbsdyxIujqfVt/xkk90N+ng8Gsw
      EwYDVR0lBAwwCgYIKwYBBQUHAwEwCgYIKoZIzj0EAwIDSAAwRQIgBxTn+9Q0iaVN
      MGUcWeOhUesWAeldtvrE20TxXu/y4IoCIQCc7cUzayoXrF/KT4ub47AwdqiXMwJ3
      FzD4iBMHGnnGEQ==
      -----END CERTIFICATE-----
    '';

    piModels = (pkgs.formats.json {}).generate "pi-models.json" {
      providers = {
        anthropic.headers."user-agent" = "claude-cli/${claudeCodeVersion}";
        abliteration = {
          baseUrl = "https://api.abliteration.ai/v1";
          api = "openai-completions";
          apiKey = "!${pkgs.coreutils}/bin/cat ${config.sops.secrets.abliteration-api-key.path}";
          models = [
            {
              id = "arlen-1";
              name = "arlen-1";
              reasoning = true;
              thinkingLevelMap = {
                off = "none";
                minimal = null;
                medium = null;
                max = "max";
              };
              input = ["text" "image"];
              contextWindow = 1048576;
              maxTokens = 131072;
              cost = {
                input = 3;
                output = 10;
                cacheRead = 0.3;
                cacheWrite = 3;
              };
              compat.sendSessionAffinityHeaders = true;
            }
            {
              id = "abliterated-model-large-v2";
              name = "Abliterated Large v2 (GLM-5.3)";
              reasoning = true;
              thinkingLevelMap.off = "none";
              input = ["text"];
              contextWindow = 1000000;
              maxTokens = 65536;
              cost = {
                input = 3;
                output = 5;
                cacheRead = 0.3;
                cacheWrite = 0;
              };
            }
          ];
        };
        vanadium = {
          baseUrl = "https://node.vanadium.xyz:8443/tool/core/v1";
          api = "openai-completions";
          apiKey = "!${pkgs.coreutils}/bin/cat ${config.sops.secrets.vanadium-api-token.path}";
          headers."X-Swarm-Response-Format" = "openai";
          models = [
            {
              id = "vanadium-o1";
              name = "Vanadium o1";
              reasoning = true;
              thinkingLevelMap = {
                off = "none";
                minimal = "low";
                xhigh = "high";
              };
              input = ["text"];
              contextWindow = 1048576;
              maxTokens = 65536;
              cost = {
                input = 0;
                output = 0;
                cacheRead = 0;
                cacheWrite = 0;
              };
            }
          ];
        };
      };
    };

    piExtensions = pkgs.buildNpmPackage {
      pname = "pi-extensions";
      version = "0";
      src = ./pi-packages;
      npmDepsHash = "sha256-9CPYhHXloWpCQyD1k/xB41WeotiZ4X/e5+WDcOu1rGA=";

      dontNpmBuild = true;

      npmFlags = ["--legacy-peer-deps"];

      nativeBuildInputs = [pkgs.autoPatchelfHook];
      buildInputs = [pkgs.stdenv.cc.cc.lib pkgs.zlib];

      installPhase = ''
        runHook preInstall
        mkdir -p $out
        cp -r node_modules package.json package-lock.json $out/
        patch -p1 -d $out/node_modules/pi-freehand < ${./pi-freehand-state.patch}
        runHook postInstall
      '';
    };

    piPackage = name: "${piExtensions}/node_modules/${name}";
  in {
    imports = [inputs.pi.nixosModules.default];

    nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) ["claude" "antigravity-cli"];
    nixpkgs.overlays = [inputs.nix-claude-code.overlays.default];
    environment.systemPackages = [
      pkgs.claude-code
      antigravityCli
    ];

    sops.secrets.abliteration-api-key = {
      sopsFile = self + /secrets/ai.yaml;
      owner = ownerProfile.name;
    };

    sops.secrets.vanadium-api-token = {
      sopsFile = self + /secrets/ai.yaml;
      owner = ownerProfile.name;
    };

    home-manager.sharedModules = [
      {
        home.file.".gemini/config/AGENTS.md".text = rules;
        home.file.".pi/agent/AGENTS.md".text = piRules;
      }
    ];

    programs.pi.coding-agent = {
      enable = true;

      themes = lib.optional hasStylix piTheme;

      models = piModels;

      environment.PI_ANTHROPIC_AUTH_CLAUDE_CODE_VERSION.value = claudeCodeVersion;
      environment.NODE_EXTRA_CA_CERTS.value = "${vanadiumNodeCert}";

      settings =
        {
          defaultProvider = "anthropic";
          defaultModel = "claude-opus-5-6";
          defaultThinkingLevel = "high";

          extensions = ["-builtin:mcp" "${./finish-check.ts}" "${./vanadium-network.ts}"];

          warnings.anthropicExtraUsage = false;

          "pi-freehand" = {
            enabledByDefault = true;
            includeProjectContext = true;
            autoCompaction = "overflow";
          };

          "finish-check" = finishCheck;

          packages = map piPackage [
            "@sreetej510/pi-usage"
            "pi-mono-clear"
            "@gotgenes/pi-anthropic-auth"
            "pi-freehand"
          ];
        }
        // lib.optionalAttrs hasStylix {theme = "stylix";};

      # jail.enable = true;
    };
  };
}
