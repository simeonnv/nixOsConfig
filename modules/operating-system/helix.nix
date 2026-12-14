# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
{
  flake.homeModules.helix = {pkgs, ...}: {
    home.packages = with pkgs; [
      nixd
      alejandra
      rust-analyzer
      omnisharp-roslyn
      netcoredbg
      taplo
      yazi
      ty
      harper
    ];

    xdg.configFile = builtins.listToAttrs (map (q: {
      name = "helix/runtime/queries/ato/${q}.scm";
      value.text = "; inherits: python\n";
    }) ["highlights" "indents" "textobjects"]);

    programs.helix = {
      enable = true;
      package = pkgs.helix;
      defaultEditor = true;

      settings = {
        editor = {
          lsp = {
            display-messages = true;
            display-inlay-hints = true;
            display-progress-messages = true;
          };
          auto-save = {
            focus-lost = true;
            after-delay.enable = true;
          };
          soft-wrap.enable = true;
          inline-diagnostics = {
            cursor-line = "hint";
            # other-lines = "error";
          };
          completion-replace = true;
          completion-trigger-len = 1;
          completion-timeout = 5;
        };
        keys.normal = {
          "A-," = "@mi(a, ";
        };
      };

      languages = {
        language-server = {
          rust-analyzer.config = {
            assist = {
              preferSelf = true;
            };
            check = {
              command = "clippy";
            };
            completion.snippets.custom = {
              "let" = {
                prefix = "l";
                body = "let \${1:name} = \${2};";
                description = "let binding";
                scope = "expr";
              };
              "letm" = {
                prefix = "lm";
                body = "let mut \${1:name} = \${2};";
                description = "mutable let binding";
                scope = "expr";
              };
              "trait" = {
                prefix = ["tr" "trait"];
                body = ["pub trait \${1:Name} {" "    $0" "}"];
                description = "trait definition";
                scope = "item";
              };
              "Arc::new" = {
                postfix = "arc";
                body = "Arc::new(\${receiver})";
                requires = "std::sync::Arc";
                description = "Put the expression into an `Arc`";
                scope = "expr";
              };
              "Rc::new" = {
                postfix = "rc";
                body = "Rc::new(\${receiver})";
                requires = "std::rc::Rc";
                description = "Put the expression into an `Rc`";
                scope = "expr";
              };
              "Box::pin" = {
                postfix = "pinbox";
                body = "Box::pin(\${receiver})";
                requires = "std::boxed::Box";
                description = "Put the expression into a pinned `Box`";
                scope = "expr";
              };
              "Ok" = {
                postfix = "ok";
                body = "Ok(\${receiver})";
                description = "Wrap the expression in a `Result::Ok`";
                scope = "expr";
              };
              "Err" = {
                postfix = "err";
                body = "Err(\${receiver})";
                description = "Wrap the expression in a `Result::Err`";
                scope = "expr";
              };
              "Some" = {
                postfix = "some";
                body = "Some(\${receiver})";
                description = "Wrap the expression in an `Option::Some`";
                scope = "expr";
              };
            };
            inlayHints = {
              closureCaptureHints.enable = true;
              # lifetimeElisionHints.enable = "always";
              # lifetimeElisionHints.useParameterNames = true;
              implicitDrops.enable = true;
              # genericParameterHints.lifetime.enable = true;
              genericParameterHints.type.enable = true;
              # reborrowHints.enable = "always";
            };
          };
          harper-ls = {
            command = "harper-ls";
            args = ["--stdio"];
            config.harper-ls.dialect = "British";
          };
          ato = {
            command = "ato";
            args = ["lsp" "start"];
          };
        };
        language = [
          {
            name = "ato";
            scope = "source.ato";
            file-types = ["ato"];
            roots = ["ato.yaml"];
            grammar = "python";
            comment-token = "#";
            indent = {
              tab-width = 4;
              unit = "    ";
            };
            language-servers = ["ato"];
          }
          {
            name = "markdown";
            language-servers = ["marksman" "markdown-oxide" "harper-ls"];
          }
          {
            name = "git-commit";
            language-servers = ["harper-ls"];
          }
          {
            name = "text";
            scope = "text.plain";
            file-types = ["txt"];
            roots = [];
            language-servers = ["harper-ls"];
          }
          {
            name = "nix";
            auto-format = true;
            formatter = {
              command = "${pkgs.alejandra}/bin/alejandra";
            };
          }
          {
            name = "rust";
            auto-format = true;
            language-servers = ["rust-analyzer"];
          }
        ];
      };
    };
  };
}
