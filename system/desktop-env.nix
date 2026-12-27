{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  # Standalone KDE/Dolphin XDG menu spec without pulling plasma-workspace into
  # the runtime closure. Covers empty, plasma-, and umbriel- prefixes, plus
  # Plasma's .directory category metadata for Dolphin's "Open With" dialog.
  kdeXdgMenus =
    pkgs.runCommandLocal "kde-xdg-menus"
      {
        disallowedReferences = [ pkgs.kdePackages.plasma-workspace ];
      }
      ''
        install -Dm644 \
          "${pkgs.kdePackages.plasma-workspace}/etc/xdg/menus/plasma-applications.menu" \
          "$out/etc/xdg/menus/applications.menu"
        ln -s applications.menu "$out/etc/xdg/menus/plasma-applications.menu"
        ln -s applications.menu "$out/etc/xdg/menus/umbriel-applications.menu"
        mkdir -p "$out/share"
        cp -r "${pkgs.kdePackages.plasma-workspace}/share/desktop-directories" \
          "$out/share/desktop-directories"
      '';
in
{
  imports = [
    inputs.noctalia.nixosModules.default
    inputs.noctalia-greeter.nixosModules.default
    inputs.umbriel.nixosModules.default
  ];

  # --- Session & Login Manager ---
  programs.umbriel.enable = true;

  programs.noctalia = {
    enable = true;
    recommendedServices.enable = true;
  };

  services.displayManager.noctalia-greeter = {
    enable = true;
    passwordless-sync-users = [ "fumoctl" ];
    settings = {
      session.default = "Umbriel";
      user.default = "fumoctl";
      appearance = {
        theme_mode = "dark";
        font_family = "Inconsolata LGC";
      };
      cursor = {
        theme = "Bibata-Modern-Ice";
        size = 24;
        path = "${pkgs.bibata-cursors}/share/icons";
      };
      keyboard = {
        layout = "us";
        variant = "altgr-intl";
        options = "lv3:ralt_switch";
        numlock = true;
      };
    };
  };

  # Auto-login straight into Umbriel on boot (LUKS already gates physical access);
  # logging out falls back to `default_session` (`noctalia-greeter`).
  services.greetd.settings.initial_session = {
    command = lib.getExe' config.programs.umbriel.package "start-umbriel";
    user = "fumoctl";
  };

  # Seed AccountsService portrait for `fumoctl` so `noctalia-greeter` displays
  # it on the login screen (`greeter` cannot traverse `0700` /home/fumoctl).
  systemd.tmpfiles.rules = [
    "L+ /var/lib/AccountsService/icons/fumoctl - - - - ${../dotfiles/.fumoctl.jpg}"
    "f /var/lib/AccountsService/users/fumoctl 0600 root root - [User]\\nIcon=/var/lib/AccountsService/icons/fumoctl\\n"
  ];

  # GNOME Keyring: secret service (libsecret) + PKCS#11, DBus-activated and
  # started per-user by Home Manager. `greetd`'s `initial_session` skips PAM
  # `auth`, so `pam_fde_boot_pw` injects the LUKS passphrase cached by
  # `systemd-cryptsetup` in root's kernel keyring (`cryptsetup`) before `login`'s
  # `pam_gnome_keyring.so auto_start` runs (`login.keyring` password must match
  # the LUKS passphrase). SSH component is intentionally NOT enabled (HM side):
  # gpg-agent already provides the SSH agent via programs.gnupg.agent.
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.greetd = {
    enableGnomeKeyring = true;
    rules.session.fde_boot_pw = {
      order = config.security.pam.services.greetd.rules.session.login.order - 10;
      control = "optional";
      modulePath = "${pkgs.pam_fde_boot_pw}/lib/security/pam_fde_boot_pw.so";
      settings.inject_for = "gkr";
    };
  };

  # --- Input, Audio & Power ---
  services.xserver = {
    enable = true;
    xkb = {
      layout = "us";
      variant = "altgr-intl";
    };
  };

  services.libinput = {
    enable = true;
    mouse.accelProfile = "flat";
  };

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # BlackShark V2 Pro PS 2.4 (USB1532:1014) has a broken USB HW mixer curve
    # (volume only drops below ~5%). Software mixing fixes 0-100% scaling and
    # caps peak output at -19.1 dB (104.1 dB RTINGS max SPL -> ~85 dB SPL).
    wireplumber.extraConfig."51-blackshark-volume" = {
      "monitor.alsa.rules" = [
        {
          matches = [ { "device.name" = "~alsa_card\\.usb-1532_BlackShark_V2_Pro_PS_2\\.4.*"; } ];
          actions.update-props = {
            "api.alsa.soft-mixer" = true;
            "api.alsa.ignore-dB" = true;
          };
        }
        {
          matches = [ { "node.name" = "~alsa_output\\.usb-1532_BlackShark_V2_Pro_PS_2\\.4.*"; } ];
          actions.update-props = {
            "channelmix.max-volume" = 0.111; # 10^(-19.1/20): 104.1 dB max SPL -> 85 dB SPL
          };
        }
      ];
    };
  };

  hardware.bluetooth = {
    enable = lib.mkDefault true;
    powerOnBoot = true;
  };
  hardware.i2c.enable = true;
  services.upower.enable = lib.mkDefault true;
  services.power-profiles-daemon.enable = lib.mkDefault true;
  # Start upowerd and power-profiles-daemon eagerly during boot (upstream's
  # [Install] WantedBy=graphical.target is ignored by NixOS's systemd.packages)
  # so saved power profiles apply at boot and session clients never stall on
  # lazy D-Bus coldplug right after login.
  systemd.services.upower.wantedBy = [ "graphical.target" ];
  systemd.services.power-profiles-daemon.wantedBy = [ "graphical.target" ];

  # --- Portals & Session Environment ---
  # `programs.umbriel.enable` registers `xdg-desktop-portal-umbriel` automatically.
  xdg.portal = {
    enable = true;
    wlr.enable = false;
    extraPortals = [
      pkgs.xdg-desktop-portal-gtk
      pkgs.kdePackages.xdg-desktop-portal-kde
    ];
    config = {
      common = {
        default = [ "gtk" ];
        "org.freedesktop.impl.portal.FileChooser" = [ "kde" ];
        "org.freedesktop.impl.portal.AppChooser" = [ "kde" ];
      };
      # NOTE: this per-DE section overrides `common` for ALL interfaces when
      # XDG_CURRENT_DESKTOP=Umbriel. The umbriel backend only implements
      # Screenshot/ScreenCast/InputCapture, so "gtk" must stay in the list or
      # org.freedesktop.portal.Settings disappears from the portal broker and
      # libadwaita/GTK4 apps always see light mode. FileChooser and
      # AppChooser are explicitly routed to "kde" for the Dolphin picker.
      umbriel = {
        default = [
          "umbriel"
          "gtk"
        ];
        "org.freedesktop.impl.portal.FileChooser" = [ "kde" ];
        "org.freedesktop.impl.portal.AppChooser" = [ "kde" ];
      };
    };
  };

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    MOZ_ENABLE_WAYLAND = "1";
    XDG_CURRENT_DESKTOP = "Umbriel";
    XDG_SESSION_DESKTOP = "Umbriel";
    XDG_SESSION_TYPE = "wayland";
    QT_QPA_PLATFORM = "wayland;xcb";
    QT_WAYLAND_DISABLE_WINDOWDECORATION = "1";
    GDK_BACKEND = "wayland,x11,*";
    SDL_VIDEODRIVER = "wayland";
    CLUTTER_BACKEND = "wayland";
    _JAVA_AWT_WM_NONREPARENTING = "1";
    DICPATH = "/run/current-system/sw/share/hunspell";
  };

  # --- Fonts ---
  fonts = {
    fontDir.enable = true;
    packages = with pkgs; [
      nerd-fonts.symbols-only
      inconsolata-lgc
      (google-fonts.override { fonts = [ "Arimo" ]; })
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-cjk-serif
      ipafont
      kochi-substitute
      noto-fonts-color-emoji
      liberation_ttf
    ];

    fontconfig.defaultFonts = {
      monospace = [
        "Inconsolata LGC"
        "Symbols Nerd Font"
        "Noto Sans Mono CJK JP"
      ];
      sansSerif = [
        "Arimo"
        "Symbols Nerd Font"
        "Noto Sans CJK JP"
        "Liberation Sans"
      ];
      serif = [
        "Noto Serif CJK JP"
        "Liberation Serif"
      ];
      emoji = [ "Noto Color Emoji" ];
    };
  };

  # --- Flatpak Daemon ---
  services.flatpak.enable = true;

  # --- File Management & KDE Integration (Dolphin / KIO) ---
  qt = {
    enable = true;
    platformTheme = "kde";
  };

  xdg.menus.enable = true;
  xdg.mime.enable = true;

  services.gvfs.enable = true;
  services.udisks2 = {
    enable = true;
    # Route Dolphin/Solid NTFS mounts to Namjae Jeon's in-kernel `ntfs` driver
    # (`udisks2` defaults to `ntfs_drivers=ntfs3,ntfs` and legacy `ntfs-3g` options).
    settings."mount_options.conf".defaults = {
      ntfs_drivers = [ "ntfs" ];
      "ntfs:ntfs_defaults" = [
        "uid=$UID"
        "gid=$GID"
        "windows_names"
      ];
      "ntfs:ntfs_allow" = [
        "uid=$UID"
        "gid=$GID"
        "umask"
        "dmask"
        "fmask"
        "iocharset"
        "nls"
        "windows_names"
        "discard"
        "sparse"
        "disable_sparse"
        "nohidden"
        "sys_immutable"
        "showmeta"
        "show_sys_files"
        "preallocated_size"
        "hide_dot_files"
        "nocase"
        "case_sensitive"
        "errors"
      ];
    };
  };
  services.udev.packages = [ pkgs.media-player-info ];
  hardware.keyboard.uhk.enable = true;

  services.dbus.packages = with pkgs.kdePackages; [
    dolphin
    kio
    kio-extras
    kio-fuse
    kio-admin
  ];

  systemd.packages = with pkgs.kdePackages; [
    dolphin
    kio
    kio-extras
    kio-fuse
    kio-admin
  ];

  # System-level KDE defaults merged underneath ~/.config/{kdeglobals,konsolerc}
  # via KConfig cascading, leaving the user files mutable for Noctalia & GUI edits.
  environment.etc."xdg/kdeglobals".text = ''
    [General]
    TerminalApplication=konsole
  '';

  environment.etc."xdg/konsolerc".text = ''
    [Desktop Entry]
    DefaultProfile=Ultix.profile
  '';

  # Expose Konsole profiles installed in user/system packages (e.g. Ultix.profile)
  # via XDG_DATA_DIRS while keeping ~/.local/share/konsole mutable.
  environment.pathsToLink = [ "/share/konsole" ];

  # Rebuild KDE's KSycoca cache cleanly before graphical session start (Nix store mtimes are 1970-01-01).
  systemd.user.services.nixos-rebuild-sycoca = {
    description = "Rebuild KDE system configuration cache";
    wantedBy = [ "graphical-session-pre.target" ];
    serviceConfig.Type = "oneshot";
    script = ''
      rm -fv "''${XDG_CACHE_HOME:-$HOME/.cache}/ksycoca"*
      XDG_MENU_PREFIX="umbriel-" ${pkgs.kdePackages.kservice}/bin/kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
    '';
  };

  environment.systemPackages = with pkgs; [
    # KDE / Dolphin integration & thumbnailers (system-wide for KF6 plugin discovery)
    kdeXdgMenus
    kdePackages.konsole
    kdePackages.dolphin
    kdePackages.dolphin-plugins
    kdePackages.kio
    kdePackages.kio-extras
    kdePackages.kio-fuse
    kdePackages.kio-admin
    kdePackages.kservice
    kdePackages.solid
    kdePackages.kfilemetadata
    kdePackages.baloo-widgets
    kdePackages.kdegraphics-thumbnailers
    kdePackages.ffmpegthumbs
    kdePackages.kimageformats
    kdePackages.qtimageformats
    kdePackages.qtsvg
    kdePackages.kiconthemes
    kdePackages.qtwayland
    kdePackages.breeze
    kdePackages.breeze-icons
    kdePackages.gwenview
    kdePackages.okular
    kdePackages.ark
    hicolor-icon-theme
    icoutils

    # Spellcheck dictionaries (referenced via system-wide DICPATH)
    hunspell
    hunspellDicts.en_US
    hunspellDicts.es_AR

    # Wayland & session helpers
    wl-clipboard
    wl-mirror
    grim
    slurp
    brightnessctl
    ddcutil
    playerctl
    wireplumber
    libnotify
  ];
}
