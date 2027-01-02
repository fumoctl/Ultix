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

  blacksharkLimiterGraph = pkgs.writeText "blackshark-limiter.json" (
    builtins.toJSON {
      "node.description" = "BlackShark V2 Pro PS 2.4";
      "media.name" = "BlackShark V2 Pro PS 2.4";
      "filter.graph" = {
        nodes = [
          # Stage 1 (0 ms latency): Peak+Hold ceiling leveler (+20.1 dB input gain,
          # -2.0 dBFS knee center with -1.0 dB soft knee -> strict unity below 81 dB SPL,
          # 60 ms hold + 350 ms release) holds gain steady across bass cycles so
          # vocals/treble don't pick up wave-cycle IMD grain.
          {
            type = "lv2";
            name = "leveler";
            plugin = "http://lsp-plug.in/plugins/lv2/compressor_stereo";
            control = {
              enabled = 1;
              g_in = 10.1158; # +20.1 dB: cancels raw sink's -20.1 dB below threshold
              g_out = 1.0;
              cm = 0; # Down
              sct = 0; # Feed-forward
              scm = 0; # Peak
              sla = 0.0;
              scs = 5; # Max (100% stereo-linked to preserve 3D positional cues)
              shpm = 0; # off
              al = 0.79433; # -2.0 dBFS (~82.0 dB SPL knee center)
              at = 1.0;
              hold = 60.0;
              rt = 350.0;
              cr = 20.0;
              kn = 0.89125; # -1.0 dB soft knee (-3.0 to -1.0 dBFS -> 81-83 dB SPL)
              mk = 1.0;
            };
          }
          # Stage 2 (~1.15 ms latency): Hermite Wide 2x-oversampled true-peak brickwall
          # limiter (-0.5 dBFS -> 83.5 dB SPL) catches sudden <1 ms transients/jumpscares.
          # Note: LSP clamps `at <= lk` and `rt <= 2 * lk`.
          {
            type = "lv2";
            name = "limiter";
            plugin = "http://lsp-plug.in/plugins/lv2/limiter_stereo";
            control = {
              enabled = 1;
              boost = 0;
              g_in = 1.0;
              g_out = 1.0;
              th = 0.94406; # -0.5 dBFS (~83.5 dB SPL)
              alr = 0;
              mode = 1; # Herm Wide
              lk = 1.0;
              at = 1.0;
              rt = 2.0;
              ovs = 2; # Half x2/24 bit true-peak oversampling
              slink = 100.0;
            };
          }
        ];
        links = [
          {
            output = "leveler:out_l";
            input = "limiter:in_l";
          }
          {
            output = "leveler:out_r";
            input = "limiter:in_r";
          }
        ];
        inputs = [
          "leveler:in_l"
          "leveler:in_r"
        ];
        outputs = [
          "limiter:out_l"
          "limiter:out_r"
        ];
      };
      "audio.channels" = 2;
      "audio.position" = [
        "FL"
        "FR"
      ];
      "capture.props" = {
        "node.name" = "effect_input.blackshark_v2_pro";
        "node.nick" = "BlackShark V2 Pro PS 2.4";
        "media.class" = "Audio/Sink";
        "device.api" = "dsp";
        "device.icon-name" = "audio-headset-analog-usb";
        "node.virtual" = false;
        "priority.session" = 1109;
        "state.default-volume" = 0.125;
      };
      "playback.props" = {
        "node.name" = "effect_output.blackshark_v2_pro";
        "media.name" = "BlackShark V2 Pro PS 2.4 Knob";
        "target.object" = "alsa_output.blackshark_v2_pro.raw";
        "node.passive" = true;
        "node.dont-fallback" = true;
        "node.dont-move" = true;
        "state.restore-props" = true;
        "state.restore-target" = false;
        "channelmix.min-volume" = 0.0;
        "channelmix.max-volume" = 1.0;
      };
    }
  );

  # When linked to its 2.4 GHz USB dongle, the BlackShark V2 Pro PS 2.4 forwards
  # earcup wheel turns over USB HID instead of attenuating internally. Reading
  # its hidden evdev node directly drives `effect_output` (0-100% of the 90 dB
  # ceiling, post-limiter) independently of OS/Noctalia system volume.
  blacksharkKnob = pkgs.writeScript "blackshark-knob" ''
    #!${lib.getExe pkgs.python3} -u
    import glob, os, re, select, struct, subprocess, time

    DEV_GLOB = os.environ.get(
        "BLACKSHARK_DEV_GLOB",
        "/dev/input/by-id/usb-1532_BlackShark_V2_Pro_PS_2.4_*-event-if03",
    )
    ONCE = os.environ.get("BLACKSHARK_ONCE") == "1"
    EVENT = struct.Struct("llHHi")
    MEDIA = {163: "next", 164: "play-pause", 165: "previous", 166: "stop"}
    node_id, last_lookup = None, 0.0


    def get_node_id(force=False):
        global node_id, last_lookup
        now = time.monotonic()
        if not force and node_id and (now - last_lookup) < 2.0:
            return node_id
        res = subprocess.run(
            ["pw-cli", "info", "effect_output.blackshark_v2_pro"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
        )
        m = re.search(r"^\s*id:\s*(\d+)\b", res.stdout, re.M)
        node_id = m.group(1) if m else None
        last_lookup = now
        return node_id


    def wpctl(subcmd, *args, flags=()):
        nid = get_node_id()
        if not nid:
            return
        if subprocess.run(["wpctl", subcmd, *flags, nid, *args], stderr=subprocess.DEVNULL).returncode != 0:
            nid = get_node_id(force=True)
            if nid:
                subprocess.run(["wpctl", subcmd, *flags, nid, *args], stderr=subprocess.DEVNULL)


    while True:
        paths = sorted(glob.glob(DEV_GLOB))
        if not paths:
            if ONCE:
                break
            time.sleep(2.0)
            continue
        fd = None
        try:
            fd = os.open(paths[0], os.O_RDONLY | os.O_NONBLOCK)
            while True:
                if not select.select([fd], [], [])[0]:
                    continue
                t0 = time.monotonic()
                delta, mute_toggle, media_cmds, eof = 0, False, [], False
                while True:
                    try:
                        buf = os.read(fd, EVENT.size * 64)
                    except BlockingIOError:
                        if (time.monotonic() - t0) < 0.04 and select.select([fd], [], [], 0.015)[0]:
                            continue
                        break
                    if not buf:
                        eof = True
                        break
                    for i in range(0, len(buf) - (len(buf) % EVENT.size), EVENT.size):
                        _, _, etype, code, val = EVENT.unpack_from(buf, i)
                        if etype != 1 or val not in (1, 2):
                            continue
                        if code == 115:
                            delta += 2
                        elif code == 114:
                            delta -= 2
                        elif val == 1 and code == 113:
                            mute_toggle = True
                        elif val == 1 and code in MEDIA:
                            media_cmds.append(MEDIA[code])
                if mute_toggle:
                    wpctl("set-mute", "toggle")
                if delta > 0:
                    wpctl("set-mute", "0")
                    wpctl("set-volume", f"{delta}%+", flags=("-l", "1.0"))
                elif delta < 0:
                    wpctl("set-volume", f"{-delta}%-", flags=("-l", "1.0"))
                for cmd in media_cmds:
                    subprocess.run(["playerctl", cmd], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                if eof:
                    break
        except OSError:
            node_id = None
            if not ONCE:
                time.sleep(1.0)
        finally:
            if fd is not None:
                try:
                    os.close(fd)
                except OSError:
                    pass
        if ONCE:
            break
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
  # it on the login screen (`greeter` cannot traverse `0700` /home/fumoctl), and
  # pre-create a user-writable Brave managed policy file for live theme reloads.
  systemd.tmpfiles.rules = [
    "L+ /var/lib/AccountsService/icons/fumoctl - - - - ${../dotfiles/.fumoctl.jpg}"
    "f /var/lib/AccountsService/users/fumoctl 0600 root root - [User]\\nIcon=/var/lib/AccountsService/icons/fumoctl\\n"
    "f /etc/brave/policies/managed/noctalia-theme.json 0644 fumoctl fumoctl - {}\\n"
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
    # Sub-8ms end-to-end audio budget @ 48 kHz: 128-sample graph quantum (2.67 ms)
    # + ~1.15 ms LSP lookahead + 4.00 ms USB ALSA batch delay (128 headroom + 64 half-period) = ~7.82 ms.
    extraConfig = {
      pipewire."10-low-latency"."context.properties" = {
        "default.clock.rate" = 48000;
        "default.clock.quantum" = 128;
        "default.clock.min-quantum" = 64;
        "default.clock.max-quantum" = 1024;
      };
      pipewire-pulse."10-low-latency"."pulse.properties" = {
        "pulse.min.req" = "128/48000";
        "pulse.min.frag" = "128/48000";
        "pulse.min.quantum" = "128/48000";
      };
    };
    # BlackShark V2 Pro PS 2.4 (USB1532:1014) has a broken USB HW mixer curve
    # (volume only drops below ~5%). Software mixing fixes 0-100% scaling, locks
    # the hidden 16-bit raw sink at -20.1 dB (104.1 dB RTINGS max SPL -> 84 dB SPL
    # fail-safe) with Wannamaker noise-shaped dithering, and fronts it with a
    # 2-stage +20.1 dB LSP leveler + true-peak limiter (~1.4 ms DSP latency).
    wireplumber = {
      # `node.software-dsp` loads `libpipewire-module-filter-chain` inside
      # `wireplumber.service`, which uses its own `LV2_PATH` separate from `pipewire.service`.
      extraLv2Packages = [ pkgs.lsp-plugins ];
      extraConfig."51-blackshark-volume" = {
        "wireplumber.profiles".main = {
          "support.client-context" = "required";
          "node.software-dsp" = "required";
        };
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
              "node.name" = "alsa_output.blackshark_v2_pro.raw";
              "node.description" = "BlackShark V2 Pro PS 2.4 Raw";
              "priority.session" = 0;
              "api.alsa.period-size" = 128; # 2.67 ms @ 48 kHz (default 512 = 10.67 ms)
              "api.alsa.headroom" = 128; # 2.67 ms + 1.33 ms USB batch half-period = 4.00 ms
              "dither.method" = "wannamaker3"; # Shaped dither for 16-bit USB DAC at -20.1 dB
              "channelmix.min-volume" = 0.0989; # 10^(-20.1/20): 104.1 dB max SPL -> 84 dB SPL
              "channelmix.max-volume" = 0.0989;
            };
          }
        ];
        "node.software-dsp.rules" = [
          {
            matches = [ { "node.name" = "alsa_output.blackshark_v2_pro.raw"; } ];
            actions.create-filter = {
              filter-path = "${blacksharkLimiterGraph}";
              hide-parent = true;
            };
          }
        ];
      };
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
  services.udev = {
    packages = [ pkgs.media-player-info ];
    # Hide the BlackShark dongle's HID Consumer Control interface from
    # libinput/Umbriel so the earcup wheel never touches OS system volume, and
    # grant seat read access (`uaccess`) for `blackshark-knob.service`.
    extraRules = ''
      SUBSYSTEM=="input", KERNEL=="event*", ATTRS{idVendor}=="1532", ATTRS{idProduct}=="1014", ENV{LIBINPUT_IGNORE_DEVICE}="1", TAG+="uaccess"
    '';
  };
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

  systemd.user.services.blackshark-knob = {
    description = "Independent post-limiter headset volume daemon for BlackShark V2 Pro";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [
      "graphical-session.target"
      "pipewire.service"
      "wireplumber.service"
    ];
    path = [
      pkgs.pipewire
      pkgs.wireplumber
      pkgs.playerctl
    ];
    serviceConfig = {
      ExecStart = "${blacksharkKnob}";
      Restart = "on-failure";
      RestartSec = 2;
    };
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
