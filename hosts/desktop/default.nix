{
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ../common.nix
    ../containers.nix
    ./containers.nix
    ./hardware-configuration.nix
    ./disko.nix
  ];

  networking.hostName = "ultix-desktop";

  boot.loader.limine.secureBoot.enable = lib.mkDefault true;

  # AMD GPU hardware acceleration
  boot.initrd.kernelModules = [ "amdgpu" ];
  services.xserver.videoDrivers = [ "modesetting" ];

  boot.kernelParams = [
    "amdgpu.runpm=0"
  ];
}
