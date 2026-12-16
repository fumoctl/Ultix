{
  pkgs,
  inputs,
  ...
}:

{
  imports = [ inputs.rstream.nixosModules.default ];

  programs.rstream.enable = true;

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  programs.gnupg.agent = {
    enable = true;
    enableSSHSupport = true;
    pinentryPackage = pkgs.pinentry-qt;
  };

  documentation.man.cache.enable = true;

  programs.appimage = {
    enable = true;
    binfmt = true; # Allows executing AppImages directly
  };

  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      # Core C/C++ runtimes & compilers
      stdenv.cc.cc.lib
      glibc
      zlib
      systemd
      ncurses5

      # Compression, system, and network utilities
      bzip2
      curl
      expat
      libxml2
      openssl
      util-linux
      e2fsprogs

      # Graphics & hardware rendering (host GPU / Vulkan / Direct Rendering)
      libGL
      libglvnd
      vulkan-loader
      mesa
      libgbm
      libdrm
      libva
      pciutils
      libepoxy

      # Image codecs (prevents emulator QEMU crashes)
      libpng
      libjpeg
      libwebp

      # BSD compatibility
      libbsd

      # Audio output (needed for emulator guest sound)
      alsa-lib
      libpulseaudio

      # X11 Session Management & Core X11 client libraries
      libsm
      libice
      libx11
      libxcb
      libxcomposite
      libxcursor
      libxdamage
      libxext
      libxfixes
      libxi
      libxinerama
      libxrandr
      libxrender
      libxtst
      libxshmfence

      # Qt 6.5+ XCB utility plugins (resolves GUI startup aborts)
      libxcb-cursor
      libxcb-image
      libxcb-keysyms
      libxcb-render-util
      libxcb-wm

      # Keyboard & Wayland handling (needed by Qt and Flutter)
      libxkbcommon
      libxkbfile
      wayland

      # Desktop integration, GTK3 & font rendering (required for Flutter engine)
      gtk3
      glib
      cairo
      pango
      atk
      gdk-pixbuf
      harfbuzz
      fontconfig
      freetype
      nspr
      nss
      dbus
      cups
    ];
  };

  environment.systemPackages = with pkgs; [
    # Development & Nix tooling
    nixd
    nixfmt
    npins
    inputs.nix-alien.packages.${pkgs.stdenv.hostPlatform.system}.nix-alien
    neovim
    git
    google-cloud-sdk
    meld
    distrobox
    python3

    # System & CLI utilities
    fastfetch
    file
    jq
    pciutils
    ethtool
    sbctl
    _7zz
    unrar
    zip
    unzip
    sshfs
    rclone
    wget
    curl
    tree
    ripgrep
    fd
    btrfs-progs
    ntfsprogs-plus
    libsecret
    seahorse

    # Network utilities
    dnsmasq
    sshuttle
    waypipe
    iptables
    iproute2
  ];
}
