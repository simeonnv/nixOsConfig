# Copyright 2026 Simeon Vangelov
# SPDX-License-Identifier: MIT
_: {
  flake.nixosModules.nvidia = _: {
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };
    boot.kernelParams = ["nvidia-drm.modeset=1"];
    services.xserver.videoDrivers = ["nvidia"];
    hardware.nvidia.open = false;
    environment.sessionVariables.WLR_RENDERER = "vulkan";
  };
}
