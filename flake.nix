# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT

{
  nixConfig = {
    extra-experimental-features = ["pipe-operators"];
  };

  inputs.self.submodules = true;
  inputs = {
    nixpkgs-timed.url = "github:simeonnv/nixpkgs-timed";
    nixpkgs.follows = "nixpkgs-timed/nixpkgs-14d";

    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-25.11";
    nixpkgs-multiverse.url = "github:fzakaria/nixpkgs-multiverse";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      flake = true;
      inputs.nixpkgs.follows = "nixpkgs";
    };

    import-tree.url = "github:vic/import-tree";
    input-branches.url = "github:mightyiam/input-branches";

    disko.url = "github:nix-community/disko";

    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel";

    deploy-rs.url = "github:serokell/deploy-rs";

    nixpak = {
      url = "github:nixpak/nixpak";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };

    # driver stack (open-fprintd + python-validity) for the ThinkPad T480's 06cb:009a
    # fingerprint sensor; keeps its own nixpkgs pin, only tested against 24.11
    nixos-06cb-009a-fingerprint-sensor.url = "github:ahbnr/nixos-06cb-009a-fingerprint-sensor?ref=24.11";

    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-claude-code.url = "github:ryoppippi/nix-claude-code";

    nix-atopile = {
      url = "github:simeonnv/nix-atopile";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    metrolist = {
      url = "github:MetrolistGroup/Metrolist";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixcord.url = "github:4evy/nixcord";

    concord.url = "github:chojs23/concord";

    pi.url = "github:lukasl-dev/pi.nix";

    manifesto.url = "github:simeonnv/Manifesto";

    syphoria = {
      url = "git+https://codeberg.org/simeonnv/syphoria";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    vulcanite.url = "git+https://git.fravs.org/simeon/vulcanite?ref=main";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs: let
    ownerProfile = {
      name = "simeon";
      email = "simmeon.nv@proton.me";
      sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAz6cbpujcaBo5eAb4+c30kaD5T9wUXAtv5XS98BNACI simmeon.nv@proton.me";
      sshMldsa44Ed25519Key = "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVA4t/w8p24nzBCNPd32xeEtU6BUYk7p/vBW5Q1rTvl7j2IuC9qbKv8WZ+xPzDssUSu3NJdk7mcoI1nHID5nqF5L0AnfHw2lcuNfy8dlxQ9qsqXdz3CcxTLffFISXbQlyPEa00BzqF1Zi/ZS4w3nGDNWNKxCCOL0LlvH9AfW6/rtsZTwSBYUFSUKV/y7jTyU1iGbioEaN7ltfNTTGrxYspElWxSkeHFMuvLgMMS6sEM9myCuOgyAZhHEuv4oQdbVrc2Q5YpwMCa4//cvJ1WIr1Ic93DQtZjPcrGRj6jwzXpM7ywKDBRcgW4sZYKUeiB6dTlP9UOkRLeZcne1ZoKnRjZI4FZgCRfUVe8sltqmwMrtG4QJrfxtGKVLXxWsMt1Rf46dPPK2/1xXK4PMno2SCU0aF0zFVKuJjkwdblMRkDFbcAN0xwmIKOijj9iZv3Bqai99SmtPn8OT9/skOfqAkMTmcvHtp2uR+zw9DRUvNqFRrUUThb3eGkYF8XljceHwGwDXlJaB2N6yA4y08y7Fvnz+zs4vyLSxm1yKWd87M9TPZW0RkELQoiF/fdJAqK0npKkpb9Y7JByqktn+xHOwX5C4s69c/C9ngy2j2d/o8tqssTV9FeDcFRiiKRAkvoE9OLCwuprPn4EmsWw7Lv6Z3V9/M2cvvKpEQlLvi2vOqhte4UGi+fKZtbifPzZ+/n294i4FhIjKBhgQJVWlX7tMXWhl56PP6C8GnQx5YSmwXl2vGZTlaDDAAbUmTbZEEaiIzL/ol9XLxgRUEVt1Dmy4adXggmmlijMSrDLY3QKY8NcFzND4F1YEJH/KstRLnaHM61W8ah65OOluSSzI1tiLIwA6nTMtdF42DVW+pm8cx0kPz5Sc8JZB968JKiYiu8oyZCbokOGAXi8eam8MeQLqOFJCGNMaVeftvwSQYeMeekMJUuRP5uzK3XLdlRGMYl1zXUv9BDcfkGpQIm+xnZfJ1+7eBlGG5jJvqdjQYR9ftm/9DHV7jGi6gGSe6Oso/v53UYaaKKAPVM1CWvonsM0Rs/7PsYbEpD2/RtLXO6wjOVndIkHQO+5KRmHh0C+nTGBrLUqEEgSt8dx4zj8scss4DUeLr1LNpQZzJ2ExY3FY627v1s8KthoR5lVeYyfF748IDxUq7+irp2OZUfDY0hj4ab4UV+0+JJ5PNG5zDBI0eCAZ8a73wg06O9LYc4m3uXnQcD0xGBhGaIUMLyM+UUpN1XMIJawJfyqPM/ujKUWLLIABL4FSx8dFaz99oxBNZ/g3/ba90AwfODfPXCR57sv1KfqWZIrLYXKcZwXWEFMJNuV2UM5nX6y7AXW2h9bSH14QUgB8HcPw9V+3naJ8kI/4XHWWy2/R+ZFRstPiZ4z2IUSCrdYmWV8F6QutWvtumTi7T90+YxZIzjHHj5lqgDnOKC1pwYG9ZRx7JZ2YErdCQb3dQSDmSOvuVxPF7wfDwYOeqX0joerrPAV/ma4EKsZI8q3u3PIZq9KfeBd230sPwW/k7j/Jfx5vhK4es0nxxu/R+yEdL6LUwNdXYE/9SknJFdYoFgENYqO7bkKd0vkvYza+jCteF1TcStP2TviiTcH9P94HOAHxOZK6dAZqRHt2nHxqM4eoYQnGPKBKa0FrOVJmN86Eit4QnXLaX//7/JsY8WABzf0039nq5uUbAJXN/kMYYP9BEYhe5L9VxcT7kWI1hQBdMdighcNm+ZNG8d/ewzBmX+ScBrQrSO5W7NsfLie33njGfEIbPyCw1SF/1Vm3QPdCEXg3ol95Z+aQBz6pyDN simmeon.nv@proton.me";
      sshRsa8192Key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAAEAQDEqLnsYoj3mrSbZkqXym41/cgqgrluH+7qhZ0+p3wuqt2SPCJYdt8ppWnguEu/GcXlFaf06IgwdTXxGbddQ3hcsuC1CmBGESNsDjD7bQaWO4gN+AO1JJ8AzlS/9i0DgPmm+20/aR3NeZoIaBDoOQnEOP2V9V2T8M58hKxKHNSCZoNIG+v1ytw7LAQMGBj4BPP5112iTnPzUmyCSwNnknMGu4mhdNffbhkRJnKRbJiVWLPvMySLxmT7coH8Rqlexyo3zN5DysTgqliTAdzKrcDd5H7u1LWNS+9xEkGLPDFKWg0c/TANmVi4CJ1TdpJ28EB8TOcRTRJnvtvtP9KUjYPLZecAeTJq95nIzOYUTZ2l0SOstaCAKS1zjFIzn9/L0GeQqooZE61Yy8qOTdSgJwo0eQBwvVe2tvdCmmhizV19aX7dnhp3DpmJD3wUH9liVt6t/zAtXKFpaB+DgN6QbQRGL43oVWhnso1eDeSFtPOzf8KCYseFh5bW1IaeVJdVnT5oWOsKWS9lljnd0Swt5r5vbKBOtXTGdepjq71UBbDorYmO+pU7Wjv8x3sYpyJjkGDP3ZLmgLp2TWpSHU7w7vNjIVjS3sX+I5RX/c99EyIxLGmknIYyTZnzOMwoe3vktOhpkUIqaN8qMBx2LgtO7CNy2q7Uwje7Zqc9Z/DfEj92OH5iDyB5AN0u/mFBbOLuwg36mvMgWgV1N6K705BNUalR+4p3IT/076VhLyfCEWLx/cFm7LAr//DWDMZyv+6+0C0pFXrI0/0QmLKGlAXDet3ZBR3lBXr8JaH42fUIXfu0Khim392vLZjJjeaHbrvWsMAxAb345DwRM9BzLUvoBIagL78YHkJFv7lSIGXaoI9v25GHAnMTAXvALCPoxPxNQTRgWHkYrPDsj0gynCYzSR6Cq6L/c79oatTfUbumgKSJ+0DvbjL4CDPGfyO/dGo6jvtRaz2tFi/t/YZBOPD7hkqOcsNlM7UUmgSWiFxzXBOqPeKOH61RMrn6Y3+iiLEwZH9NwCJaUqyA4qviXJUWHA7TTBiOFFZYzJrYtdeqCMd9qPHunRzekWsIwXuRy+rOP5gIKQ27ygzEZ5KJcmTqGM+QqeYKouhYAFVo1bFevnlGSxwiojGslqi4LD2lNgkKU7pMY0JFijcCotWYdRZAUiESTfoC93TYMM3lh38WqROsQHJNBZxDmrCJFF9hTzOUBCHspQUsdIsIqSQ74xtTRLGep1G1/Q6KdcvQVzLPIfRU4aU+ZMujC50Z5uEillVEkDL0QsEJWwzVkmT0SryAUbhoYa3Ibhb2Jirx+nfoOcpMQ1EbN5+rXjglC0ND3xkCQqDpSEmjcLFJDdLWGmhupSxj simmeon.nv@proton.me";
    };
    goshoProfile = {
      name = "gosho";
      email = "geshoo46@gmail.com";
      sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOl+LmY2Pu7AeBrC5z4nK7bEPF0ylw4vOg8F7kgk44gz geshoo46@gmail.com";
    };
    sashoProfile = {
      name = "sasho";
      email = "SashkoV2@proton.me";
      sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHFb8GzWv9pej52qpJkPYXGkNYzFMCwRfefN3CYE3Zhl SashkoV2@proton.me";
    };
  in
    inputs.flake-parts.lib.mkFlake {inherit inputs;} {
      imports = [
        (inputs.import-tree ./modules)
        inputs.home-manager.flakeModules.home-manager
      ];
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      perSystem = {system, ...}: {
        _module.args.pkgs-stable = import inputs.nixpkgs-stable {
          inherit system;
          config.allowUnfree = true;
        };

        _module.args.pkgs-multiverse = inputs.nixpkgs-multiverse.lib.mkMultiverse {
          inherit system;
          config.allowUnfree = true;
        };
      };

      _module.args = {
        inherit ownerProfile goshoProfile sashoProfile;
      };
    };
}
