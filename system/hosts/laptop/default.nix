{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ../../common.nix
    ../../containers.nix
    ./quadlets
    ./hardware-configuration.nix
    ./disko.nix
  ];

  networking.hostName = "ultix-laptop";

  programs.captive-browser = {
    enable = true;
    interface = "wlp98s0";
    browser = ''env XDG_CONFIG_HOME="$PREV_CONFIG_HOME" ${lib.getExe pkgs.brave} --user-data-dir=''${XDG_DATA_HOME:-$HOME/.local/share}/brave-captive --proxy-server="socks5://$PROXY" --host-resolver-rules="MAP * ~NOTFOUND , EXCLUDE localhost" --no-first-run --new-window --incognito --no-default-browser-check http://cache.nixos.org/'';
  };

  boot.loader.limine.secureBoot.enable = lib.mkDefault true;

  # CachyOS Zen 4 LTO kernel (Zen 5 Ryzen AI 9 compatible; override native
  # pahole/bash on tuxedo-drivers so pkgsLLVM doesn't rebuild pahole's closure)
  boot.kernelPackages =
    if pkgs ? linuxPackages_cachyos-lto-znver4 then
      pkgs.linuxPackages_cachyos-lto-znver4.extend (
        _final: prev: {
          tuxedo-drivers = prev.tuxedo-drivers.override {
            inherit (pkgs) bash pahole;
          };
        }
      )
    else
      pkgs.linuxPackages_latest;

  # shortcut: DCN 3.5 eDP PSR (0x10) / Panel Replay (0x400) causes full-screen artifacts on Linux 7.3, remove once fixed upstream
  boot.kernelParams = [
    "amdgpu.dcdebugmask=0x410"
  ];

  # NVIDIA PRIME hybrid graphics
  boot.initrd.kernelModules = [ "amdgpu" ];
  services.xserver.videoDrivers = [
    "modesetting"
    "nvidia"
  ];

  hardware.nvidia = {
    package =
      config.boot.kernelPackages.nvidiaPackages.cachyos
        or config.boot.kernelPackages.nvidiaPackages.stable;
    modesetting.enable = true;
    open = true;
    powerManagement = {
      enable = true;
      finegrained = true;
    };
    dynamicBoost.enable = true;
    nvidiaSettings = true;
    prime = {
      offload = {
        enable = true;
        # Custom wrapper below also clears session VK_DRIVER_FILES so Vulkan
        # games offloaded to the RTX 5070 discover nvidia_icd.json.
        enableOffloadCmd = false;
      };
      amdgpuBusId = "PCI:66:0:0";
      nvidiaBusId = "PCI:64:0:0";
    };
  };

  # Default desktop apps to the AMD Radeon 890M iGPU so Vulkan initialization
  # (browsers, Electron, editors, Bottles UI, etc.) does not load nvidia_icd.json
  # and stall ~2.8s waking the suspended RTX 5070 out of D3cold.
  environment.sessionVariables = {
    VK_DRIVER_FILES = "/run/opengl-driver/share/vulkan/icd.d/radeon_icd.x86_64.json:/run/opengl-driver-32/share/vulkan/icd.d/radeon_icd.i686.json";
    __GL_SHADER_DISK_CACHE_SIZE = "10737418240";
    __GL_SHADER_DISK_CACHE_SKIP_CLEANUP = "1";
  };

  environment.systemPackages = [
    (pkgs.writeShellScriptBin "nvidia-offload" ''
      unset VK_DRIVER_FILES
      export __NV_PRIME_RENDER_OFFLOAD=1
      export __NV_PRIME_RENDER_OFFLOAD_PROVIDER=NVIDIA-G0
      export __GLX_VENDOR_LIBRARY_NAME=nvidia
      export __VK_LAYER_NV_optimus=NVIDIA_only
      exec "$@"
    '')
  ];

  # Skip per-key RGB USB HID driver (exposes 126 `kbd_backlight*` sysfs LEDs
  # that stall UPower, KDE Solid, and Noctalia for ~60s at login).
  boot.blacklistedKernelModules = [ "ite_8291" ];

  hardware.tuxedo-drivers.enable = true;

  hardware.tuxedo-rs = {
    enable = true;
    tailor-gui.enable = true;
  };

  environment.persistence."/persist".directories = [ "/etc/tailord" ];
  # Upstream tailord terminates via `std::process::abort()` on SIGTERM, and
  # resets the ODM profile on startup when `performance_profile` is unset —
  # ensure power-profiles-daemon starts after tailord so saved `state.ini` wins.
  systemd.services.tailord.serviceConfig = {
    SuccessExitStatus = "SIGABRT";
    LimitCORE = 0;
  };
  systemd.services.power-profiles-daemon.after = [ "tailord.service" ];

  # Immediate lid-close hibernate even on AC, external displays, or right after boot/resume
  services.logind.settings.Login = {
    HandleLidSwitch = "hibernate";
    HandleLidSwitchExternalPower = "hibernate";
    HandleLidSwitchDocked = "hibernate";
    HoldoffTimeoutSec = 0;
    HandlePowerKey = "ignore";
    HandleSuspendKey = "hibernate";
  };
  systemd.sleep.settings.Sleep.HibernateDelaySec = "30s";

  home-manager.users.fumoctl.programs.noctalia.settings.idle = {
    behavior_order = [
      "lock"
      "screen-off"
      "lock-and-suspend"
    ];
    behavior = {
      lock = {
        enabled = true;
        action = "lock";
        timeout = 300;
      };
      screen-off = {
        enabled = true;
        action = "screen_off";
        timeout = 360;
      };
      lock-and-suspend = {
        enabled = true;
        action = "lock_and_suspend";
        timeout = 600;
      };
    };
  };
}
