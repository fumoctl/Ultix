{
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    inputs.quadlet-nix.nixosModules.quadlet
    ./quadlets
  ];

  environment.systemPackages = with pkgs; [
    # --- Container Orchestration & CLI ---
    docker-compose # Official Compose v2 plugin/binary for rootful Docker
    podman-compose # Compose parser for Podman
    podman-desktop

    # --- Local Kubernetes & Workloads ---
    kind # Kubernetes IN Docker/Podman
    kubectl # K8s CLI
    helm # K8s package manager
    k9s # Fast terminal UI for interacting with your K8s clusters

    # --- Image Inspection & Registries ---
    skopeo # Inspect, copy, and sign container images without pulling/running them
    dive # Inspect layer-by-layer contents and sizes of container images

    # --- Rootless / CNI Utilities ---
    shadow # Provides subuid/subgid helpers (newuidmap, newgidmap)
    fuse-overlayfs # Fallback userspace storage driver for unprivileged containers
  ];

  programs.virt-manager.enable = true;
  services.spice-vdagentd.enable = true;

  virtualisation = {
    libvirtd = {
      enable = true;
      qemu = {
        package = pkgs.qemu_kvm;
        runAsRoot = true;
        swtpm.enable = true;
        vhostUserPackages = with pkgs; [
          virtiofsd
        ];
      };
    };

    docker = {
      enable = true;
      autoPrune.enable = true;
    };

    podman = {
      enable = true;

      # CRITICAL: Do NOT enable dockerCompat or dockerSocket.enable
      dockerCompat = false; # Leaves the `docker` CLI pointing to dockerd
      dockerSocket.enable = false; # Leaves /var/run/docker.sock to Docker

      # Enable Netavark/DNS support for Podman internal container resolution
      defaultNetwork.settings.dns_enabled = true;
    };

    containers.storage.settings = {
      storage = {
        driver = "overlay";
      };
    };

    quadlet.enable = true;
  };

  # Allow rootless user systemd services (e.g., PostgreSQL 18 `io_uring`) to
  # raise `LimitMEMLOCK = "infinity"` under `user@1000.service`.
  security.pam.loginLimits = [
    {
      domain = "fumoctl";
      type = "-";
      item = "memlock";
      value = "unlimited";
    }
  ];
}
