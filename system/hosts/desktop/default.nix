{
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

  networking.hostName = "ultix-desktop";

  boot.loader.limine.secureBoot.enable = lib.mkDefault true;

  # AMD GPU hardware acceleration & OverDrive (unlocks LACT voltage/power/clock tuning)
  boot.initrd.kernelModules = [ "amdgpu" ];
  services.xserver.videoDrivers = [ "modesetting" ];
  hardware.amdgpu.overdrive.enable = true;

  # CachyOS kernel optimized for Zen 4 (Ryzen 7600X)
  boot.kernelPackages =
    if pkgs ? linuxPackages_cachyos-lto-znver4 then
      pkgs.linuxPackages_cachyos-lto-znver4
    else
      pkgs.linuxPackages_latest;

  boot.kernelParams = [
    "amdgpu.runpm=0"
  ];

  systemd.sleep.settings.Sleep.HibernateDelaySec = "2h";

  # Longer desktop inactivity timers: lock 15m -> screen off 20m -> suspend 30m (+ hibernate after 2h asleep)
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
        timeout = 900;
      };
      screen-off = {
        enabled = true;
        action = "screen_off";
        timeout = 1200;
      };
      lock-and-suspend = {
        enabled = true;
        action = "lock_and_suspend";
        timeout = 1800;
      };
    };
  };
}
