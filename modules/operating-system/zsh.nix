# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.nixosModules.zsh = {pkgs, ...}: {
    programs.zsh.enable = true;
    users.defaultUserShell = pkgs.zsh;
  };

  flake.homeModules.zsh = _: {
    programs = {
      zsh = {
        enable = true;

        enableCompletion = true;
        autosuggestion.enable = true;
        syntaxHighlighting.enable = true;

        history = {
          size = 20000;
          save = 20000;
          ignoreDups = true;
          ignoreSpace = true;
        };

        shellAliases = {
          ll = "ls -al";
          la = "ls -A";
          l = "ls -CF";
          cl = "clear";
          update = "sudo nixos-rebuild switch --flake .";
          gs = "git status";
          gl = "git log --oneline --graph";
          history = "history 1";
          cc = "claude --model fable --effort high --dangerously-skip-permissions --max-turns 20";
        };

        # oh-my-zsh = {
        #   enable = true;
        #   plugins = ["git" "docker" "kubectl" "z" "fzf"]; # choose what you need
        # };
      };
      starship = {
        enable = true;
        settings.character = {
          success_symbol = "[>](bold green)";
          error_symbol = "[>](bold red)";
        };
      };
      zoxide.enable = true;
      zoxide.enableZshIntegration = true;
      fzf.enable = true;
      fzf.enableZshIntegration = true;
    };
  };
}
