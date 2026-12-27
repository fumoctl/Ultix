{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  umbrielBin = lib.getExe config.programs.umbriel.package;

  # Layout-aware Mod+Wheel helper: scrolls across windows/columns when the
  # focused workspace uses `scrolling`, and switches workspaces otherwise.
  umbrielWheelScroll = pkgs.writeShellScriptBin "scroll" ''
    case "$("${umbrielBin}" workspaces)"$'\n' in
      *" [scrolling] (focused)"$'\n'*)
        case "$1" in
          previous) exec "${umbrielBin}" msg window-focus-left ;;
          *) exec "${umbrielBin}" msg window-focus-right ;;
        esac
        ;;
      *)
        case "$1" in
          previous) exec "${umbrielBin}" msg workspace-previous ;;
          *) exec "${umbrielBin}" msg workspace-next ;;
        esac
        ;;
    esac
  '';

  konsoleColorScheme = pkgs.writeText "noctalia.colorscheme" ''
    [Background]
    Color={{colors.terminal_background.default.rgb_csv}}

    [BackgroundFaint]
    Color={{colors.terminal_background.default.rgb_csv}}

    [BackgroundIntense]
    Color={{colors.terminal_background.default.rgb_csv}}

    [Color0]
    Color={{colors.terminal_normal_black.default.rgb_csv}}

    [Color0Faint]
    Color={{colors.terminal_normal_black.default.rgb_csv}}

    [Color0Intense]
    Color={{colors.terminal_bright_black.default.rgb_csv}}

    [Color1]
    Color={{colors.terminal_normal_red.default.rgb_csv}}

    [Color1Faint]
    Color={{colors.terminal_normal_red.default.rgb_csv}}

    [Color1Intense]
    Color={{colors.terminal_bright_red.default.rgb_csv}}

    [Color2]
    Color={{colors.terminal_normal_green.default.rgb_csv}}

    [Color2Faint]
    Color={{colors.terminal_normal_green.default.rgb_csv}}

    [Color2Intense]
    Color={{colors.terminal_bright_green.default.rgb_csv}}

    [Color3]
    Color={{colors.terminal_normal_yellow.default.rgb_csv}}

    [Color3Faint]
    Color={{colors.terminal_normal_yellow.default.rgb_csv}}

    [Color3Intense]
    Color={{colors.terminal_bright_yellow.default.rgb_csv}}

    [Color4]
    Color={{colors.terminal_normal_blue.default.rgb_csv}}

    [Color4Faint]
    Color={{colors.terminal_normal_blue.default.rgb_csv}}

    [Color4Intense]
    Color={{colors.terminal_bright_blue.default.rgb_csv}}

    [Color5]
    Color={{colors.terminal_normal_magenta.default.rgb_csv}}

    [Color5Faint]
    Color={{colors.terminal_normal_magenta.default.rgb_csv}}

    [Color5Intense]
    Color={{colors.terminal_bright_magenta.default.rgb_csv}}

    [Color6]
    Color={{colors.terminal_normal_cyan.default.rgb_csv}}

    [Color6Faint]
    Color={{colors.terminal_normal_cyan.default.rgb_csv}}

    [Color6Intense]
    Color={{colors.terminal_bright_cyan.default.rgb_csv}}

    [Color7]
    Color={{colors.terminal_normal_white.default.rgb_csv}}

    [Color7Faint]
    Color={{colors.terminal_normal_white.default.rgb_csv}}

    [Color7Intense]
    Color={{colors.terminal_bright_white.default.rgb_csv}}

    [Foreground]
    Color={{colors.terminal_foreground.default.rgb_csv}}

    [ForegroundFaint]
    Color={{colors.terminal_foreground.default.rgb_csv}}

    [ForegroundIntense]
    Color={{colors.terminal_foreground.default.rgb_csv}}

    [General]
    Anchor=0.5,0.5
    Blur=false
    ColorRandomization=false
    Description=Noctalia
    FillStyle=Tile
    Opacity=1
    Wallpaper=
    WallpaperFlipType=NoFlip
    WallpaperOpacity=1
  '';

  konsoleThemeHook = pkgs.writeShellScript "noctalia-konsole-hook" ''
    set -euo pipefail
    PATH="''${PATH:+$PATH:}${
      lib.makeBinPath (
        with pkgs;
        [
          coreutils
          diffutils
          gawk
          gnugrep
          gnused
          procps
        ]
      )
    }"
    output="''${XDG_DATA_HOME:-$HOME/.local/share}/konsole/noctalia.colorscheme"
    backup="''${output}.general.bak"
    extract_general() {
      awk '/^\[General\]$/{f=1; print; next} /^\[/{f=0} f' "$1"
    }

    case "''${1:-}" in
      pre)
        rm -f "$backup"
        if [ -f "$output" ] && grep -qxF '[General]' "$output"; then
          if [ "$(extract_general "$output")" != "$(extract_general "${konsoleColorScheme}")" ]; then
            cp -f "$output" "$backup"
          fi
        fi
        ;;
      post)
        [ -f "$output" ] || exit 1
        changed=1
        if [ -f "$backup" ]; then
          general="$(extract_general "$backup")"
          if ! printf '%s\n' "$general" | grep -q '^Description='; then
            general="$general"$'\nDescription=Noctalia'
          fi
          sed -i --follow-symlinks '/^\[General\]$/,$ d' "$output"
          printf '%s\n' "$general" >> "$output"
          if cmp -s "$output" "$backup"; then
            changed=0
          fi
          rm -f "$backup"
        fi

        if [ "$changed" -eq 1 ]; then
          uid="$(id -u)"
          ttys=()
          for kpid in $(pgrep -u "$uid" -x konsole 2>/dev/null || true); do
            for child in $(pgrep -u "$uid" -P "$kpid" 2>/dev/null || true); do
              tty="$(ps -o tty= -p "$child" 2>/dev/null | tr -d ' ' || true)"
              case "$tty" in
                pts/*) ttys+=("/dev/$tty") ;;
              esac
            done
          done
          if [ "''${#ttys[@]}" -gt 0 ]; then
            mapfile -t unique_ttys < <(printf '%s\n' "''${ttys[@]}" | sort -u)
            for tty_path in "''${unique_ttys[@]}"; do
              [ -w "$tty_path" ] && printf '\033]50;ColorScheme=noctalia-transition\a' >> "$tty_path" 2>/dev/null || true
            done
            sleep 0.08
            for tty_path in "''${unique_ttys[@]}"; do
              [ -w "$tty_path" ] && printf '\033]50;ColorScheme=noctalia\a' >> "$tty_path" 2>/dev/null || true
            done
          fi
        fi
        ;;
    esac
  '';
in
{
  imports = [
    inputs.noctalia.homeModules.default
    inputs.portal-screen-mirror.homeManagerModules.default
    inputs.umbriel.homeModules.default
  ];

  programs.portal-screen-mirror.enable = true;

  # Runtime deps for Noctalia's theming hooks:
  # - adw-gtk3: the GTK theme the template's apply.sh looks up and syncs
  #   (adw-gtk3 / adw-gtk3-dark depending on light/dark mode)
  # - glib: provides `gsettings`, used by the GTK apply hook to set
  #   org.gnome.desktop.interface gtk-theme / color-scheme
  home.packages = with pkgs; [
    adw-gtk3
    glib
    kdePackages.qt6ct
  ];

  # GTK theming: use adw-gtk3-dark (matches theme.mode = "dark") so Noctalia's
  # generated CSS applies on top, and give the shell an icon theme (Noctalia
  # resolves app icons through GTK's icon-theme support).
  gtk = {
    enable = true;
    theme.name = "adw-gtk3-dark";
    iconTheme = {
      name = "breeze";
      package = pkgs.kdePackages.breeze-icons;
    };
  };

  qt = {
    enable = true;
    platformTheme.name = "kde"; # Uses native KDE theming/KColorScheme
  };

  # Home Manager's qt module writes systemd.user.sessionVariables.QT_PLUGIN_PATH
  # to ~/.config/environment.d/10-home-manager.conf with only the HM user
  # profile, overriding NixOS's profileRelativeSessionVariables in the systemd
  # user manager. Include /run/current-system/sw so Dolphin discovers
  # system-wide KF6 plugins (Ark's extract/compress/DnD plugins, kio-extras,
  # thumbnailers, Breeze, etc.).
  systemd.user.sessionVariables =
    let
      qtVersions = [
        pkgs.qt5
        pkgs.qt6
      ];
      mkQtPaths =
        attr:
        lib.concatStringsSep ":" (
          lib.concatMap (qt: [
            "${config.home.profileDirectory}/${qt.qtbase.${attr}}"
            "/run/current-system/sw/${qt.qtbase.${attr}}"
          ]) qtVersions
        );
    in
    {
      QT_PLUGIN_PATH = lib.mkForce (mkQtPaths "qtPluginPrefix");
      QML2_IMPORT_PATH = lib.mkForce (mkQtPaths "qtQmlPrefix");
    };

  home.sessionVariables = {
    QT_QPA_PLATFORMTHEME = "kde";
  };

  # Cursor theme: Bibata Modern Ice. HM's pointerCursor module installs the
  # package, links it into ~/.icons & $XDG_DATA_HOME/icons, exports
  # XCURSOR_THEME/XCURSOR_SIZE, and fills gtk.cursorTheme for GTK apps.
  home.pointerCursor = {
    enable = true;
    package = pkgs.bibata-cursors;
    name = "Bibata-Modern-Ice";
    size = 24;
    gtk.enable = true;
  };

  home.file = {
    ".fumoctl.jpg".source = ../dotfiles/.fumoctl.jpg;
    "Pictures/Wallpapers".source = ../dotfiles/Wallpapers;
  };

  # --- Noctalia Shell ---
  programs.noctalia = {
    enable = true;
    systemd.enable = true;
    settings = {
      plugins = {
        auto_update = "all";
        enabled = [ "fumoctl/portal-screen-mirror" ];
        source = [
          {
            name = "official";
            kind = "git";
            location = "https://github.com/noctalia-dev/official-plugins";
          }
          {
            name = "community";
            kind = "git";
            location = "https://github.com/noctalia-dev/community-plugins";
          }
          {
            name = "fumoctl";
            kind = "git";
            location = "https://github.com/fumoctl/noctalia-plugins";
          }
        ];
      };

      shell = {
        avatar_path = "${config.home.homeDirectory}/.fumoctl.jpg";
        polkit_agent = true;
        show_location = false;
        launch_apps_as_systemd_services = true;
        umbriel_overview_type_to_launch_enabled = true;
        umbriel_overview_close_on_launch_enabled = true;
        umbriel_audio_provider_enabled = true;
        greeter_sync.auto_sync = true;

        session = {
          grid = true;
          grid_columns = 3;
          # Route all Noctalia suspend triggers (session menu, lockscreen, IPC,
          # and idle `lock_and_suspend`) through systemd `suspend-then-hibernate`.
          power.suspend = "systemctl suspend-then-hibernate";
          actions = [
            {
              action = "lock";
              shortcut = "1";
            }
            {
              action = "logout";
              shortcut = "2";
            }
            {
              action = "lock_and_suspend";
              shortcut = "3";
            }
            {
              action = "command";
              label = "Hibernate";
              glyph = "hibernate";
              command = "systemctl hibernate";
              shortcut = "4";
            }
            {
              action = "reboot";
              shortcut = "5";
            }
            {
              action = "shutdown";
              shortcut = "6";
              variant = "destructive";
            }
          ];
        };
      };

      location.auto_locate = true;

      brightness.enable_ddcutil = true;

      weather = {
        enabled = true;
        unit = "metric";
      };

      lockscreen = {
        dnd = true;
        blurred_desktop = false;
        blur_intensity = 0.5;
        tint_intensity = 0.3;
        tint_color = "surface";
      };

      lockscreen_widgets = {
        enabled = true;
        schema_version = 2;
        widget_order = [ "clock" ];
        widget.clock = {
          type = "clock";
          cx = 2560.0;
          cy = 720.0;
          placement_width = 5120.0;
          placement_height = 1440.0;
          box_width = 544.0;
          box_height = 304.0;
        };
      };

      theme = {
        builtin = "Tokyo-Night";
        templates = {
          builtin_ids = [
            "gtk3"
            "gtk4"
            "kcolorscheme"
            "umbriel"
          ];
          # Local user template instead of `community_ids = [ "konsole" ]`: Noctalia fetches
          # community templates once at startup and misses fresh autologin boots before Wi-Fi.
          user.konsole = {
            input_path = "${konsoleColorScheme}";
            output_path = "$XDG_DATA_HOME/konsole/noctalia.colorscheme";
            pre_hook = "${konsoleThemeHook} pre";
            post_hook = "${konsoleThemeHook} post";
          };
        };
      };

      hooks.started = [
        "${lib.getExe config.programs.noctalia.package} msg templates-apply"
        "${lib.getExe config.programs.noctalia.package} msg greeter-sync"
      ];

      wallpaper = {
        enabled = true;
        directory = "${config.home.homeDirectory}/Pictures/Wallpapers";
        automation = {
          enabled = true;
          interval_seconds = 300;
          order = "random";
          recursive = true;
          pause_on_fullscreen = true;
        };
      };

      bar.default = {
        capsule_group = [ ];
        start = [
          "media"
          "audio_visualizer"
          "workspaces"
          "spacer_2"
          "active_window"
        ];
        center = [
          "clock"
          "date"
        ];
        end = [
          "tray"
          "notifications"
          "clipboard"
          "network"
          "bluetooth"
          "mirror"
          "volume"
          "brightness"
          "battery"
          "control-center"
        ];
        font_family = "Inconsolata LGC";
        font_weight = 500;
        margin_edge = 5;
        margin_ends = 10;
        padding = 10;
      };

      widget = {
        active_window = {
          capsule = true;
          font_scale = 1.1;
          icon_size = 20;
          max_length = 800;
        };
        audio_visualizer = {
          scale = 1.4;
          width = 60;
        };
        "control-center" = {
          glyph = "brand-zhihu";
          scale = 1.25;
        };
        media = {
          hide_artist = true;
          hide_when_no_media = true;
          max_length = 800;
          min_length = 0;
          scale = 1.1;
        };
        network = {
          scale = 1.1;
          show_label = false;
        };
        spacer_2.type = "spacer";
        volume = {
          glyph = "volume";
          scale = 1.1;
        };
        mirror = {
          type = "fumoctl/portal-screen-mirror:mirror";
          scale = 1.05;
        };
        battery.scale = 1.1;
        brightness.scale = 1.1;
        clipboard.scale = 1.1;
        notifications.scale = 1.1;
        tray.scale = 1.1;
        workspaces = {
          font_scale = 1.1;
          hide_when_empty = true;
          scale = 1.3;
        };
        clock.scale = 1.1;
        date.scale = 1.1;
      };
    };
  };

  # --- Umbriel Compositor ---
  # `umbriel.service` (installed by `programs.umbriel.enable` in system/desktop-env.nix)
  # exports the Wayland session environment and activates `graphical-session.target`,
  # which starts `noctalia.service` automatically. Do NOT add `"noctalia"` to
  # `general.autostart` or a duplicate shell instance will spawn.
  programs.umbriel = {
    enable = true;
    settings = {
      # Noctalia's built-in `umbriel` template renders dynamic theme colors into
      # `~/.config/umbriel/noctalia.toml`; keeping the entry as `"noctalia.toml"`
      # matches `apply.sh` so it leaves the read-only HM symlink untouched.
      include.optional.files = [ "noctalia.toml" ];

      general = {
        mod_key = "Super";
        xwayland = true;
        show_cheatsheet = false;
        autostart = [
          # shortcut: Umbriel focuses initial unnamed ws-1 before inserting named workspaces 1..9 (pushing ws-1 to 10), remove once fixed upstream
          "${umbrielBin} msg workspace-switch 1"
          "discord --start-minimized"
          "steam -silent"
        ];
      };

      environment = {
        QT_QPA_PLATFORMTHEME = "kde";
        XCURSOR_THEME = "Bibata-Modern-Ice";
        XCURSOR_SIZE = "24";
        _JAVA_AWT_WM_NONREPARENTING = "1";
      };

      input = {
        keyboard = {
          layout = "us";
          variant = "altgr-intl";
          options = "lv3:ralt_switch";
          numlock_toggle = true;
        };
        mouse.accel_profile = "flat";
        touchpad = {
          tap = true;
          natural_scroll = true;
        };
        cursor = {
          theme = "Bibata-Modern-Ice";
          size = 24;
        };
        focus = {
          follows_mouse = "sloppy";
          hover_raises = false;
        };
      };

      layout = {
        mode = "dwindle";
        gap = 10;
        extent_presets = [
          0.333
          0.5
          0.667
        ];
        dwindle = {
          preserve_split = true;
          new_toward_cursor = true;
        };
        scrolling.default_extent_fraction = 0.5;
      };

      # Persistent workspaces 1..9 on every output (never pruned or renumbered when empty)
      workspace = map (n: { name = toString n; }) (lib.range 1 9);

      # shortcut: KMS direct scanout of gamescope RADV buffers artifacts on Linux 7.3 / Mesa 26.3, re-enable once fixed upstream
      output."DP-2".direct_scanout = false;

      appearance = {
        prefer_no_csd = true;
        border_width = 2;
        corner_radius = 12;
        blur = {
          enabled = true;
          optimized = true;
          passes = 2;
          radius = 4;
        };
        shadow = {
          enabled = true;
          softness = 10;
        };
      };

      animation = {
        enabled = true;
        layers.enabled = false;
      };

      hot_corners.top_left = {
        enabled = true;
        delay_ms = 500;
        action = "overview-open";
      };

      window_rule = [
        {
          blur = true;
          vrr = "fullscreen";
        }
        {
          match.is_focused = false;
          opacity = 0.88;
        }
        {
          match.is_focused = true;
          opacity = 0.94;
        }
        {
          match.app_id = "^dev\\.noctalia\\.Noctalia$";
          default_floating = true;
          default_floating_size_px = {
            width = 1020;
            height = 900;
          };
        }
        {
          match.app_id = "^dev\\.noctalia\\.UmbrielSharePicker$";
          default_floating = true;
          default_floating_size_px = {
            width = 800;
            height = 600;
          };
        }
        {
          match.title = "^(Picture-in-Picture|Picture in picture)$";
          default_floating = true;
          default_maximize = false;
          default_position = {
            x = 20;
            y = 20;
            anchor = "bottom_right";
          };
        }
        {
          match.title = "^notificationtoasts_.+_desktop";
          default_position = {
            x = 0;
            y = 0;
            anchor = "bottom_right";
          };
          default_focused = false;
          default_pinned = true;
        }
        {
          match.app_id = "^org\\.freedesktop\\.impl\\.portal\\.desktop\\.kde$";
          default_floating = true;
        }
        {
          match.app_id = "^[Ww]indscribe$";
          default_floating = true;
          border_width = 0;
          blur = false;
          shadow = false;
          corner_radius = 0;
          opacity = 1.0;
        }
        {
          match.app_id = "^(mpv|rstream)$";
          blur = false;
          opacity = 1.0;
        }
        # Keep gamescope (whose Wayland backend clears app_id to "") and
        # Steam/Proton/Bottles/Wine apps opaque and unblurred so game frames are
        # not composited through Kawase blur.
        {
          match.app_id = "^(gamescope|steam_app_.*|steam_proton|.*\\.[Ee][Xx][Ee]|)$";
          blur = false;
          shadow = false;
          opacity = 1.0;
        }
        # gs-run opens gamescope tiled/windowed by default, so enable VRR whenever focused
        {
          match.app_id = "^(gamescope|)$";
          vrr = "always";
        }
      ];

      layer_rule = [
        {
          match.namespace = "^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd|desktop-widget-[^\"]*)$";
          blur = true;
          blur_ignore_alpha = 0.5;
          blur_popups = true;
        }
        {
          match.namespace = "^noctalia-(notification|dock|panel|attached-panel|osd)$";
          blur_optimized = false;
        }
        {
          match.namespace = "^gtk-layer-shell$";
          blur = true;
        }
      ];

      keybinds = {
        # Applications & session
        "Mod+Return" = {
          action = "spawn konsole";
          repeat = false;
        };
        "Mod+E" = {
          action = "spawn dolphin";
          repeat = false;
        };
        "Mod+B" = {
          action = "spawn brave --new-window";
          repeat = false;
        };
        "Mod+Q" = {
          action = "window-close";
          repeat = false;
        };
        "Mod+Shift+Ctrl+K" = {
          action = "window-kill";
          repeat = false;
        };
        "Mod+M" = {
          action = "session-quit";
          repeat = false;
        };
        "Mod+Slash" = {
          action = "cheatsheet-toggle";
          repeat = false;
        };
        "Mod+Shift+Escape" = {
          action = "shortcuts-inhibit-toggle";
          allow_when_inhibited = true;
          repeat = false;
        };

        # Window state & layout
        "Mod+F" = {
          action = "window-toggle-fullscreen";
          repeat = false;
        };
        "Mod+T" = {
          action = "window-toggle-floating";
          repeat = false;
        };
        "Mod+Shift+T" = {
          action = "window-focus-switch-floating";
          repeat = false;
        };
        "Mod+P" = {
          action = "window-toggle-pinned";
          repeat = false;
        };
        "Mod+J" = {
          action = "layout-toggle-split";
          repeat = false;
        };
        "Mod+Shift+Tab" = {
          action = "workspace-set-layout toggle dwindle scrolling";
          repeat = false;
        };
        "Mod+Alt+Tab" = {
          action = "overview-toggle";
          repeat = false;
        };

        # Noctalia Shell IPC controls
        "Mod+Space" = "spawn noctalia msg panel-toggle launcher";
        "Mod+V" = "spawn noctalia msg panel-toggle clipboard";
        "Mod+S" = "spawn noctalia msg panel-toggle control-center";
        "Mod+Comma" = "spawn noctalia msg settings-toggle";
        "Alt+Tab" = "spawn noctalia msg window-switcher hold";
        "Alt+Shift+Tab" = "spawn noctalia msg window-switcher hold reverse";

        # Screenshots & display mirroring
        "Mod+Shift+S" = {
          action = "spawn noctalia msg screenshot-fullscreen";
          repeat = false;
        };
        "Mod+Shift+Ctrl+S" = {
          action = "spawn noctalia msg screenshot-region";
          repeat = false;
        };
        "Mod+Shift+P" = {
          action = "spawn noctalia msg plugin fumoctl/portal-screen-mirror:mirror-service all toggle";
          repeat = false;
        };
        "Mod+Shift+Ctrl+P" = {
          action = "spawn noctalia msg plugin fumoctl/portal-screen-mirror:mirror-service all region";
          repeat = false;
        };
        "XF86Display" = {
          action = "spawn noctalia msg plugin fumoctl/portal-screen-mirror:mirror-service all toggle";
          repeat = false;
        };

        # Focus & directional movement
        "Mod+Left" = "window-focus-left";
        "Mod+Right" = "window-focus-right";
        "Mod+Up" = "window-focus-up";
        "Mod+Down" = "window-focus-down";
        "Mod+Shift+Left" = "window-move-left";
        "Mod+Shift+Right" = "window-move-right";
        "Mod+Shift+Up" = "window-move-up";
        "Mod+Shift+Down" = "window-move-down";

        # Layout-aware scroll: windows in `scrolling`, workspaces otherwise
        "Mod+WheelDown" = "spawn ${umbrielWheelScroll}/bin/scroll next window or workspace";
        "Mod+WheelUp" = "spawn ${umbrielWheelScroll}/bin/scroll previous window or workspace";

        # Media, audio & brightness (routed through Noctalia for OSDs)
        "XF86AudioRaiseVolume" = {
          action = "spawn noctalia msg volume-up";
          allow_when_locked = true;
        };
        "XF86AudioLowerVolume" = {
          action = "spawn noctalia msg volume-down";
          allow_when_locked = true;
        };
        "XF86AudioMute" = {
          action = "spawn noctalia msg volume-mute";
          allow_when_locked = true;
          repeat = false;
        };
        "XF86AudioMicMute" = {
          action = "spawn noctalia msg mic-mute";
          allow_when_locked = true;
          repeat = false;
        };
        "XF86AudioPlay" = {
          action = "spawn noctalia msg media toggle";
          allow_when_locked = true;
          repeat = false;
        };
        "XF86AudioNext" = {
          action = "spawn noctalia msg media next";
          allow_when_locked = true;
        };
        "XF86AudioPrev" = {
          action = "spawn noctalia msg media previous";
          allow_when_locked = true;
        };
        "XF86MonBrightnessUp" = {
          action = "spawn noctalia msg brightness-up";
          allow_when_locked = true;
        };
        "XF86MonBrightnessDown" = {
          action = "spawn noctalia msg brightness-down";
          allow_when_locked = true;
        };
      }
      // lib.mergeAttrsList (
        map (
          n:
          let
            ws = toString n;
          in
          {
            "Mod+${ws}" = "workspace-switch ${ws}";
            "Mod+Shift+${ws}" = "window-move-to-workspace ${ws}";
          }
        ) (lib.range 1 9)
      );
    };
  };
}
